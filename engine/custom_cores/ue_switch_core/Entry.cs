using System.Runtime.InteropServices;
using System.Text;
using System.Text.Json;
using LibHac.Tools.FsSystem;
using Ryujinx.Audio.Backends.Dummy;
using Ryujinx.Common;
using Ryujinx.Common.Configuration;
using Ryujinx.Common.Configuration.Hid.Controller;
using Ryujinx.Common.Configuration.Multiplayer;
using Ryujinx.Common.Logging;
using Ryujinx.Cpu;
using Ryujinx.Graphics.Gpu;
using Ryujinx.Graphics.GAL;
using Ryujinx.Graphics.OpenGL;
using Ryujinx.Graphics.Vulkan;
using Silk.NET.Vulkan;
using Silk.NET.Vulkan.Extensions.KHR;
using Ryujinx.Headless;
using Ryujinx.HLE;
using Ryujinx.HLE.HOS;
using Ryujinx.HLE.HOS.Applets;
using Ryujinx.HLE.HOS.Applets.Controller;
using Ryujinx.HLE.HOS.Applets.SoftwareKeyboard;
using Ryujinx.HLE.UI;
using Ryujinx.Horizon.Common;
using Ryujinx.Horizon.Kernel.Memory;
using Ryujinx.Horizon.Sdk.Account.Impl;
using Ryujinx.Horizon.Sdk.Account.Types;
using Ryujinx.Horizon.Sdk.Am;
using Ryujinx.Horizon.Sdk.Am.Types;
using Ryujinx.Horizon.Sdk.Fssrv.Impl;
using Ryujinx.Horizon.Sdk.Hid.Types;
using Ryujinx.Horizon.Sdk.Hid.Types.Npad;
using Ryujinx.Horizon.Sdk.Settings.Types;
using Ryujinx.Horizon.Services.Account;
using Ryujinx.Horizon.Services.AppletManager;
using Ryujinx.Horizon.Services.Hid;
using Ryujinx.Horizon.Services.Ncm;
using GL = OpenTK.Graphics.OpenGL.GL;
using C = Ryujinx.Common.Configuration.Hid;

[StructLayout(LayoutKind.Sequential)]
public struct SwitchPadInput {
    public ushort Buttons;
    public short Lx;
    public short Ly;
    public short Rx;
    public short Ry;
    public byte Connected;
    public byte HasMotion;
    public byte R0;
    public byte R1;
    public float Ax;
    public float Ay;
    public float Az;
    public float Gx;
    public float Gy;
    public float Gz;
}

[StructLayout(LayoutKind.Sequential)]
public struct VkFrameOut {
    public nint Pixels;
    public int Width;
    public int Height;
}

sealed class SwitchConfig {
    public bool dockedMode { get; set; } = true;
    public string controllerProfile { get; set; } = "pro";
    public int resolutionWidth { get; set; } = 1280;
    public int resolutionHeight { get; set; } = 720;
    public bool enableVsync { get; set; } = true;
    public string graphicsBackend { get; set; } = "vulkan";
    public List<string> autoloadDirs { get; set; } = new();
}

sealed class Ui : IHostUIHandler {
    public IHostUITheme HostUITheme { get; } = new HeadlessHostUiTheme();
    public bool DisplayInputDialog(SoftwareKeyboardUIArgs args, out string text) =>
        Entry.RequestSoftwareKeyboard(args, out text);
    public bool DisplayMessageDialog(string title, string message) => false;
    public bool DisplayMessageDialog(ControllerAppletUIArgs args) => Entry.AutoAdaptControllerForApplet(args);
    public bool DisplayCabinetDialog(out string text) { text = ""; return false; }
    public void DisplayCabinetMessageDialog() {}
    public IDynamicTextInputHandler CreateDynamicTextInputHandler() => new HeadlessDynamicTextInputHandler();
    public void ExecuteProgram(ProgramSpecifyKind kind, ulong value) => Entry.Stop();
    public bool DisplayErrorAppletDialog(string title, string message, string[] buttonsText, (uint Module, uint Description)? errorCode = null) => false;
    public UserProfile ShowPlayerSelectDialog() => AccountSaveDataManager.GetLastUsedUser();
    public void TakeScreenshot() {}
}

sealed unsafe class Bindings(nint proc) : OpenTK.IBindingsContext {
    public nint GetProcAddress(string name) {
        var ptr = Marshal.StringToCoTaskMemUTF8(name);
        try { return ((delegate* unmanaged[Cdecl]<nint, nint>)proc)(ptr); }
        finally { Marshal.FreeCoTaskMem(ptr); }
    }
}

sealed class SharedGl : IOpenGLContext {
    [DllImport("opengl32")] static extern nint wglGetCurrentDC();
    [DllImport("opengl32")] static extern nint wglGetCurrentContext();
    [DllImport("opengl32")] static extern bool wglMakeCurrent(nint dc, nint rc);
    [DllImport("opengl32")] static extern bool wglDeleteContext(nint rc);
    readonly nint dc = wglGetCurrentDC();
    readonly nint rc;
    readonly nint main = wglGetCurrentContext();
    public unsafe SharedGl(Bindings bindings) {
        var create = (delegate* unmanaged[Stdcall]<nint, nint, int*, nint>)bindings.GetProcAddress("wglCreateContextAttribsARB");
        int* attrs = stackalloc int[] { 0x2091, 4, 0x2092, 5, 0x9126, 1, 0 };
        if (dc == 0 || create == null || (rc = create(dc, main, attrs)) == 0)
            throw new InvalidOperationException("WGL shared context unavailable");
        if (!wglMakeCurrent(dc, rc)) { wglDeleteContext(rc); throw new InvalidOperationException(); }
        if (!wglMakeCurrent(dc, main)) throw new InvalidOperationException();
    }
    public bool HasContext() => wglGetCurrentContext() != 0;
    public void MakeCurrent() => wglMakeCurrent(dc, rc);
    public void Dispose() { if (wglGetCurrentContext() == rc) wglMakeCurrent(0, 0); wglDeleteContext(rc); }
}

public static unsafe class Entry {
    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    static extern nint CreateWindowExW(uint exStyle, string className, string windowName, uint style, int x, int y, int w, int h, nint parent, nint menu, nint instance, nint param);
    [DllImport("user32.dll")]
    static extern bool DestroyWindow(nint hwnd);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)]
    static extern nint GetModuleHandleW(string moduleName);

    static VirtualFileSystem fs;
    static Switch device;
    static OpenGLRenderer renderer;
    static VulkanRenderer vkRenderer;
    static IRenderer activeRenderer;
    static Thread vkRenderThread;
    static TaskCompletionSource gpuLoopDone;
    static CancellationTokenSource gpuCts;
    static readonly object vkFrameLock = new();
    static readonly AutoResetEvent vkFrameEvent = new(false);
    static bool useVulkan;
    static nint vkHwnd;
    static nint vkBackBuf;
    static int vkBackCap;
    static nint vkFrontBuf;
    static int vkFrontCap;
    static int vkFrameW;
    static int vkFrameH;
    static volatile bool vkFrameReady;
    static string root;
    static volatile bool stopped;
    static int width = 1280;
    static int height = 720;
    static bool dockedMode = true;
    static int controllerProfile = 1; // 0=Handheld, 1=Pro, 2=DualJoyCon, 3=JoyConRight, 4=JoyConLeft
    static int activePadMask = -1;
    static readonly Queue<byte[]> queue = new();
    static readonly ControllerKeys[] keys = [
        ControllerKeys.B, ControllerKeys.Y, ControllerKeys.Minus, ControllerKeys.Plus,
        ControllerKeys.DpadUp, ControllerKeys.DpadDown, ControllerKeys.DpadLeft, ControllerKeys.DpadRight,
        ControllerKeys.A, ControllerKeys.X, ControllerKeys.L, ControllerKeys.R,
        ControllerKeys.Zl, ControllerKeys.Zr, ControllerKeys.LStick, ControllerKeys.RStick
    ];
    static readonly List<GamepadInput> pads = new(4);
    static readonly List<SixAxisInput> motionPads = new(4);
    static readonly float[] identityOrientation = [1f, 0f, 0f, 0f, 1f, 0f, 0f, 0f, 1f];
    static delegate* unmanaged[Cdecl]<uint, int, ushort, byte> rumbleCb;

    public static void Stop() => stopped = true;

    /// Solicita ao frontend Flutter um diálogo de Software Keyboard (nome do jogador/Pokémon).
    public static bool RequestSoftwareKeyboard(SoftwareKeyboardUIArgs args, out string text) {
        text = args.InitialText ?? "";
        if (string.IsNullOrEmpty(root) || stopped) return false;
        try {
            var reqPath = Path.Combine(root, "swkbd_req.json");
            var resPath = Path.Combine(root, "swkbd_res.json");
            try { if (File.Exists(resPath)) File.Delete(resPath); } catch {}
            var payload = JsonSerializer.Serialize(new {
                header = args.HeaderText ?? "Digite o texto",
                sub = args.SubtitleText ?? "",
                initial = args.InitialText ?? "",
                minLen = args.StringLengthMin,
                maxLen = args.StringLengthMax > 0 ? args.StringLengthMax : 32,
            });
            File.WriteAllText(reqPath, payload);
            while (!stopped) {
                if (File.Exists(resPath)) {
                    Thread.Sleep(30);
                    var raw = File.ReadAllText(resPath);
                    try { File.Delete(reqPath); } catch {}
                    try { File.Delete(resPath); } catch {}
                    using var doc = JsonDocument.Parse(raw);
                    bool ok = doc.RootElement.TryGetProperty("ok", out var okEl) && okEl.GetBoolean();
                    if (ok && doc.RootElement.TryGetProperty("text", out var txtEl)) {
                        text = txtEl.GetString() ?? "";
                        return true;
                    }
                    return false;
                }
                Thread.Sleep(50);
            }
            try { if (File.Exists(reqPath)) File.Delete(reqPath); } catch {}
        } catch {}
        return false;
    }

    /// Adapta automaticamente o controle quando um jogo (ex.: Pokémon Let's Go,
    /// Super Mario Party, 1-2-Switch) abre o ControllerApplet por não aceitar Pro Controller.
    public static bool AutoAdaptControllerForApplet(ControllerAppletUIArgs args) {
        if (device == null) return false;
        try {
            var styles = args.SupportedStyles;
            if ((styles & NpadStyleTag.Handheld) != 0) {
                dockedMode = false;
                controllerProfile = 0;
                device.System.State.DockedMode = false;
                activePadMask = -1;
                RefreshConnectedControllers(1);
                return true;
            }
            if ((styles & NpadStyleTag.JoyRight) != 0) {
                controllerProfile = 3;
                activePadMask = -1;
                RefreshConnectedControllers(1);
                return true;
            }
            if ((styles & NpadStyleTag.JoyLeft) != 0) {
                controllerProfile = 4;
                activePadMask = -1;
                RefreshConnectedControllers(1);
                return true;
            }
            if ((styles & NpadStyleTag.JoyDual) != 0) {
                controllerProfile = 2;
                activePadMask = -1;
                RefreshConnectedControllers(1);
                return true;
            }
        } catch {}
        return false;
    }

    static bool EnsureFs(string system) {
        if (!Path.IsPathFullyQualified(system)) return false;
        string dir = Path.GetFullPath(Path.Combine(system, "switch"));
        if (fs == null) {
            Logger.SetEnable(LogLevel.Trace, false);
            Logger.SetEnable(LogLevel.Debug, false);
            Directory.CreateDirectory(dir);
            AppDataManager.Initialize(dir);
            if (!string.Equals(AppDataManager.BaseDirPath, dir, StringComparison.OrdinalIgnoreCase)) return false;
            fs = VirtualFileSystem.CreateInstance(new ModLoader());
            LibHacHorizonManager.Initialize(fs);
            NcmService.InitContentManager(fs);
            AccountService.AccountManager = new AccountManager(LibHacHorizonManager.RyujinxClient, null);
            AmService.UserChannelPersistence = new UserChannelPersistence();
            root = dir;
        }
        return string.Equals(root, dir, StringComparison.OrdinalIgnoreCase);
    }

    static SwitchConfig LoadConfig(string switchDir) {
        try {
            var cfgPath = Path.Combine(switchDir, "ue_switch_config.json");
            if (File.Exists(cfgPath)) {
                var cfg = JsonSerializer.Deserialize<SwitchConfig>(File.ReadAllText(cfgPath));
                if (cfg != null) return cfg;
            }
        } catch {}
        return new SwitchConfig();
    }

    static void Audio(byte[] data, int count) {
        if (count < 4 || stopped) return;
        lock (queue) {
            if (queue.Count >= 256) queue.Dequeue();
            queue.Enqueue(data.AsSpan(0, count & ~3).ToArray());
        }
    }

    static void DrainAudio(delegate* unmanaged[Cdecl]<byte*, nuint, nuint> audio) {
        for (int i = 0; i < 64; i++) {
            byte[] data;
            lock (queue) {
                if (!queue.TryDequeue(out data)) break;
            }
            fixed (byte* ptr = data) {
                audio(ptr, (nuint)data.Length / 4);
            }
        }
    }

    static void Close() {
        stopped = true;
        activePadMask = -1;
        var old = device;
        var oldHwnd = vkHwnd;
        var oldRenderThread = vkRenderThread;
        var oldLoopDone = gpuLoopDone;
        var oldCts = gpuCts;
        device = null;
        renderer = null;
        if (vkRenderer != null) vkRenderer.OffscreenPresent = null;
        vkRenderer = null;
        activeRenderer = null;
        vkRenderThread = null;
        gpuLoopDone = null;
        gpuCts = null;
        vkHwnd = 0;
        useVulkan = false;
        vkFrameReady = false;
        vkFrameEvent.Set();
        try {
            try { oldCts?.Cancel(); } catch {}
            if (old != null) {
                try { old.Gpu.GPFifo.Interrupt(); } catch {}
            }
            // Aguarda a thread de renderização sair do loop antes de destruir a GPU/Vulkan
            if (oldRenderThread is { IsAlive: true }) {
                try { oldRenderThread.Join(3000); } catch {}
            }
            if (old != null) {
                try {
                    var disposeTask = Task.Run(() => {
                        try { old.Dispose(); } catch {}
                        try { old.DisposeGpu(); } catch {}
                    });
                    disposeTask.Wait(TimeSpan.FromSeconds(5));
                } catch {}
            }
            if (oldRenderThread is { IsAlive: true }) {
                try { oldRenderThread.Join(2000); } catch {}
            }
            try { oldLoopDone?.Task.Wait(1000); } catch {}
            try { oldCts?.Dispose(); } catch {}
        } catch {}
        finally {
            if (oldHwnd != 0) { try { DestroyWindow(oldHwnd); } catch {} }
            lock (queue) queue.Clear();
            lock (vkFrameLock) {
                if (vkBackBuf != 0) Marshal.FreeHGlobal(vkBackBuf);
                if (vkFrontBuf != 0) Marshal.FreeHGlobal(vkFrontBuf);
                vkBackBuf = vkFrontBuf = 0;
                vkBackCap = vkFrontCap = 0;
                vkFrameW = vkFrameH = 0;
            }
            try {
                GC.Collect();
                GC.WaitForPendingFinalizers();
            } catch {}
        }
    }

    static bool Open(string path, string system) {
        if (device != null || !File.Exists(path) || !EnsureFs(system)) return false;
        var ext = Path.GetExtension(path).ToLowerInvariant();
        if (ext is not (".nro" or ".nsp" or ".xci" or ".nca")) return false;
        using (var f = File.Open(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite)) {
            if (f.Length < 0x80) return false;
            if (ext == ".nro" || ext == ".nsp") {
                f.Position = ext == ".nro" ? 16 : 0;
                using var reader = new BinaryReader(f);
                if (reader.ReadUInt32() != (ext == ".nro" ? 0x304f524e : 0x30534650)) return false;
            }
        }

        var cfg = LoadConfig(root);
        Ryujinx.HLE.Loaders.Processes.Extensions.PartitionFileSystemExtensions.AutoloadDirs = cfg.autoloadDirs ?? [];
        dockedMode = cfg.dockedMode;
        controllerProfile = cfg.controllerProfile?.ToLowerInvariant() switch {
            "handheld" => 0,
            "dual_joycon" => 2,
            "joycon_right" => 3,
            "joycon_left" => 4,
            _ => dockedMode ? 1 : 0,
        };
        // Jogos que exigem Handheld ou Joy-Con destacado (ex.: Pokémon Let's Go Pikachu/Eevee)
        var lowerName = Path.GetFileName(path).ToLowerInvariant();
        if (lowerName.Contains("let's go") || lowerName.Contains("lets go") || lowerName.Contains("lets_go")) {
            dockedMode = false;
            controllerProfile = 0;
        }
        width = Math.Clamp(cfg.resolutionWidth, 640, 3840);
        height = Math.Clamp(cfg.resolutionHeight, 360, 2160);
        stopped = false;
        activePadMask = -1;

        GraphicsConfig.EnableShaderCache = true;
        GraphicsConfig.EnableMacroHLE = true;
        GraphicsConfig.FastGpuTime = true;
        GraphicsConfig.Fast2DCopy = true;
        GraphicsConfig.ResScale = 1f;

        useVulkan = !string.Equals(cfg.graphicsBackend, "opengl", StringComparison.OrdinalIgnoreCase);
        if (useVulkan) {
            vkHwnd = CreateWindowExW(0, "STATIC", "UE_VK", 0, 0, 0, width, height, 0, 0, GetModuleHandleW(null), 0);
            vkRenderer = VulkanRenderer.Create(
                "",
                (instance, vk) => {
                    if (vk.TryGetInstanceExtension<KhrWin32Surface>(instance, out var win32)) {
                        var ci = new Win32SurfaceCreateInfoKHR {
                            SType = StructureType.Win32SurfaceCreateInfoKhr,
                            Hwnd = vkHwnd,
                            Hinstance = GetModuleHandleW(null)
                        };
                        win32.CreateWin32Surface(instance, &ci, null, out var surf);
                        return surf;
                    }
                    return default;
                },
                () => ["VK_KHR_surface", "VK_KHR_win32_surface"]);
            vkRenderer.OffscreenPresent = OnVkFrame;
            activeRenderer = ((IRenderer)vkRenderer).TryMakeThreaded(BackendThreading.On);
        } else {
            renderer = new OpenGLRenderer();
            activeRenderer = renderer;
        }
        device = new Switch(
            new DeviceConfig(
                MemoryConfiguration.MemoryConfiguration4GiB,
                MemoryManagerMode.HostMappedUnsafe,
                true, false, 0, false,
                IntegrityCheckLevel.None,
                false, MultiplayerMode.Disabled, "", "UTC", 0,
                Language.AmericanEnglish, RegionCode.USA,
                dockedMode, 0, new DirtyHacks(Array.Empty<ulong>())),
            new HorizonConfig(
                true, false, "", "",
                dockedMode,
                AspectRatio.Fixed16x9,
                cfg.enableVsync ? VSyncMode.Switch : VSyncMode.Unbounded,
                60, TickSource.RealityTickScalar, 1f),
            fs, activeRenderer, new Ui(),
            new DummyHardwareDeviceDriver { Output = Audio },
            _ => Stop());

        bool ok = ext switch {
            ".nro" => device.LoadProgram(path),
            ".nsp" => device.LoadNsp(path),
            ".xci" => device.LoadXci(path),
            _ => device.LoadNca(path)
        };
        if (!ok) Close();
        return ok;
    }

    static void RefreshConnectedControllers(int mask) {
        if (mask == activePadMask) return;
        activePadMask = mask;
        var configs = new List<C.InputConfig>(4);
        var p1Type = controllerProfile switch {
            0 => C.ControllerType.Handheld,
            2 => C.ControllerType.JoyconPair,
            3 => C.ControllerType.JoyconRight,
            4 => C.ControllerType.JoyconLeft,
            _ => C.ControllerType.ProController,
        };
        for (int i = 0; i < 4; i++) {
            if (i == 0 && (p1Type == C.ControllerType.Handheld || !dockedMode && controllerProfile == 0)) {
                configs.Add(new StandardControllerInputConfig {
                    PlayerIndex = C.PlayerIndex.Handheld,
                    ControllerType = C.ControllerType.Handheld,
                    Id = "0"
                });
            } else if (i == 0) {
                configs.Add(new StandardControllerInputConfig {
                    PlayerIndex = C.PlayerIndex.Player1,
                    ControllerType = p1Type,
                    Id = "0"
                });
            } else if ((mask & (1 << i)) != 0) {
                var multiType = p1Type == C.ControllerType.Handheld
                    ? C.ControllerType.ProController
                    : p1Type;
                configs.Add(new StandardControllerInputConfig {
                    PlayerIndex = (C.PlayerIndex)i,
                    ControllerType = multiType,
                    Id = i.ToString()
                });
            }
        }
        HidService.HidImpl.RefreshInputConfig(configs);
    }

    static void OnVkFrame(byte[] data, int w, int h) {
        if (data == null || data.Length == 0) return;
        lock (vkFrameLock) {
            if (vkBackBuf == 0 || vkBackCap < data.Length) {
                if (vkBackBuf != 0) Marshal.FreeHGlobal(vkBackBuf);
                vkBackBuf = Marshal.AllocHGlobal(data.Length);
                vkBackCap = data.Length;
            }
            Marshal.Copy(data, 0, vkBackBuf, data.Length);
            vkFrameW = w;
            vkFrameH = h;
            vkFrameReady = true;
        }
        vkFrameEvent.Set();
    }

    static void Attach(nint proc) {
        if (useVulkan) {
            gpuCts = new CancellationTokenSource();
            vkFrameReady = false;
            vkFrameEvent.Reset();
            RefreshConnectedControllers(1);
            var dev = device;
            var ren = activeRenderer;
            var cts = gpuCts;
            var done = new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);
            gpuLoopDone = done;
            vkRenderThread = new Thread(() => {
                try {
                    ren.Initialize(default);
                    ren.Window.SetSize(width, height);
                    ren.RunLoop(() => {
                        try {
                            dev.Gpu.SetGpuThread();
                            dev.Gpu.InitializeShaderCache(cts.Token);
                            while (!stopped && !cts.IsCancellationRequested) {
                                if (dev.WaitFifo() && !stopped) dev.ProcessFrame();
                                while (!stopped && dev.ConsumeFrameAvailable()) {
                                    dev.PresentFrame(() => {});
                                }
                            }
                            if (ren is Ryujinx.Graphics.GAL.Multithreading.ThreadedRenderer threaded) {
                                threaded.FlushThreadedCommands();
                            }
                        } catch (OperationCanceledException) when (cts.IsCancellationRequested) {
                            // Normal shutdown during shader compilation.
                        } catch (Exception ex) {
                            if (!stopped) try { Console.Error.WriteLine(ex); } catch {}
                            stopped = true;
                        } finally {
                            done.TrySetResult();
                        }
                    });
                } catch (Exception ex) {
                    if (!stopped) try { Console.Error.WriteLine(ex); } catch {}
                    stopped = true;
                } finally {
                    // Also release Close when initialization failed before RunLoop.
                    done.TrySetResult();
                }
            }) {
                Name = "UE.VkRenderThread",
                IsBackground = true
            };
            vkRenderThread.Start();
            return;
        }
        var bindings = new Bindings(proc);
        GL.LoadBindings(bindings);
        renderer.InitializeBackgroundContext(new SharedGl(bindings));
        renderer.Initialize(default);
        renderer.Window.SetSize(width, height);
        device.Gpu.SetGpuThread();
        device.Gpu.InitializeShaderCache(CancellationToken.None);
        RefreshConnectedControllers(1);
    }

    static int Frame(nint target, SwitchPadInput* rawPads, delegate* unmanaged[Cdecl]<byte*, nuint, nuint> audio) {
        if (stopped || device == null) return -1;
        DrainAudio(audio);
        if (!useVulkan) {
            renderer.OutputFramebuffer = checked((int)target);
        }

        // Hot-swap em tempo real de modo Handheld/Docked e perfil de controle
        if ((rawPads[0].R0 & 0x80) != 0) {
            bool nextDocked = (rawPads[0].R0 & 0x01) != 0;
            int nextProfile = (rawPads[0].R0 >> 1) & 0x07;
            if (nextDocked != dockedMode || nextProfile != controllerProfile) {
                dockedMode = nextDocked;
                controllerProfile = nextProfile;
                try { device.System.State.DockedMode = dockedMode; } catch {}
                activePadMask = -1;
            }
        }

        int connectedMask = 1;
        pads.Clear();
        motionPads.Clear();
        bool p1IsHandheld = controllerProfile == 0;
        for (int p = 0; p < 4; p++) {
            if (p != 0 && rawPads[p].Connected == 0) continue;
            if (p != 0) connectedMask |= 1 << p;
            ControllerKeys mask = 0;
            ushort b = rawPads[p].Buttons;
            for (int i = 0; i < 16; i++) {
                if ((b & (1 << i)) != 0) mask |= keys[i];
            }
            var pid = (p == 0 && p1IsHandheld) ? PlayerIndex.Handheld : (PlayerIndex)p;
            pads.Add(new GamepadInput {
                PlayerId = pid,
                Buttons = mask,
                LStick = new AnalogStickState {
                    X = Math.Clamp((int)rawPads[p].Lx, -32767, 32767),
                    Y = Math.Clamp(-(int)rawPads[p].Ly, -32767, 32767),
                },
                RStick = new AnalogStickState {
                    X = Math.Clamp((int)rawPads[p].Rx, -32767, 32767),
                    Y = Math.Clamp(-(int)rawPads[p].Ry, -32767, 32767),
                },
            });
            if (rawPads[p].HasMotion != 0) {
                motionPads.Add(new SixAxisInput {
                    PlayerId = pid,
                    Accelerometer = new System.Numerics.Vector3(rawPads[p].Ax, rawPads[p].Ay, rawPads[p].Az),
                    Gyroscope = new System.Numerics.Vector3(rawPads[p].Gx, rawPads[p].Gy, rawPads[p].Gz),
                    Rotation = System.Numerics.Vector3.Zero,
                    Orientation = identityOrientation,
                });
            }
        }

        RefreshConnectedControllers(connectedMask);
        Ryujinx.Horizon.Horizon.CurrentProcessBackup = HidService.HidProcess;
        HidService.HidImpl.Npads.Update(pads);
        if (motionPads.Count > 0) {
            HidService.HidImpl.Npads.UpdateSixAxis(motionPads);
        }
        if (rumbleCb != null) {
            for (int p = 0; p < 4; p++) {
                if (p != 0 && rawPads[p].Connected == 0) continue;
                var pid = (p == 0 && !dockedMode) ? PlayerIndex.Handheld : (PlayerIndex)p;
                var rq = HidService.HidImpl.Npads.GetRumbleQueue(pid);
                bool hasVib = false;
                (Ryujinx.Horizon.Sdk.Hid.Types.Vibration.VibrationValue, Ryujinx.Horizon.Sdk.Hid.Types.Vibration.VibrationValue) latest = default;
                while (rq.TryDequeue(out var vib)) {
                    latest = vib;
                    hasVib = true;
                }
                if (hasVib) {
                    ushort strong = (ushort)Math.Clamp((int)(Math.Max(latest.Item1.AmplitudeLow, latest.Item2.AmplitudeLow) * 65535f), 0, 65535);
                    ushort weak = (ushort)Math.Clamp((int)(Math.Max(latest.Item1.AmplitudeHigh, latest.Item2.AmplitudeHigh) * 65535f), 0, 65535);
                    rumbleCb((uint)p, 0, strong);
                    rumbleCb((uint)p, 1, weak);
                }
            }
        }

        int ready = 0;
        if (useVulkan) {
            if (!vkFrameReady) vkFrameEvent.WaitOne(16);
            lock (vkFrameLock) {
                if (vkFrameReady && vkBackBuf != 0) {
                    (vkFrontBuf, vkBackBuf) = (vkBackBuf, vkFrontBuf);
                    (vkFrontCap, vkBackCap) = (vkBackCap, vkFrontCap);
                    vkFrameReady = false;
                    ready = 1;
                    if (target != 0) {
                        VkFrameOut* vkOut = (VkFrameOut*)target;
                        vkOut->Pixels = vkFrontBuf;
                        vkOut->Width = vkFrameW;
                        vkOut->Height = vkFrameH;
                    }
                }
            }
        } else {
            long end = Environment.TickCount64 + 16;
            do {
                if (device.WaitFifo()) device.ProcessFrame();
                if (device.ConsumeFrameAvailable()) {
                    device.PresentFrame(() => {});
                    ready = 1;
                    break;
                }
            } while (!stopped && Environment.TickCount64 < end);
        }

        DrainAudio(audio);
        return ready;
    }

    static void WriteUtf8(string value, nint outPtr, int outCap) {
        if (outPtr == 0 || outCap <= 0) return;
        var bytes = Encoding.UTF8.GetBytes(value ?? "");
        int n = Math.Min(bytes.Length, outCap - 1);
        if (n > 0) Marshal.Copy(bytes, 0, outPtr, n);
        Marshal.WriteByte(outPtr, n, 0);
    }

    [UnmanagedCallersOnly]
    public static int Dispatch(int op, nint a, nint b, nint c) {
        try {
            switch (op) {
                case 0: return Open(Marshal.PtrToStringUTF8(a), Marshal.PtrToStringUTF8(b)) ? 1 : 0;
                case 1: Attach(a); return 1;
                case 2: return Frame(a, (SwitchPadInput*)b, (delegate* unmanaged[Cdecl]<byte*, nuint, nuint>)c);
                case 3: Close(); return 1;
                case 4: {
                    int* dims = (int*)a;
                    if (dims != null) { dims[0] = width; dims[1] = height; }
                    return 1;
                }
                case 5: return useVulkan ? 1 : 0;
                case 6: rumbleCb = (delegate* unmanaged[Cdecl]<uint, int, ushort, byte>)a; return 1;
                default: return -1;
            }
        } catch (Exception ex) {
            try { Console.Error.WriteLine(ex); } catch {}
            try { Close(); } catch {}
            return -1;
        }
    }

    [UnmanagedCallersOnly]
    public static int FirmwareOp(int op, nint sysDirPtr, nint srcPtr, nint outPtr, int outCap) {
        try {
            var sysDir = Marshal.PtrToStringUTF8(sysDirPtr);
            if (!EnsureFs(sysDir)) return -1;
            if (op == 1) {
                var src = Marshal.PtrToStringUTF8(srcPtr);
                if (string.IsNullOrEmpty(src)) return -2;
                NcmService.ContentManager.InstallFirmware(src);
                NcmService.ContentManager.LoadEntries();
            }
            var ver = NcmService.ContentManager.GetCurrentFirmwareVersion()?.VersionString ?? "";
            WriteUtf8(ver, outPtr, outCap);
            return ver.Length > 0 ? 1 : 0;
        } catch (Exception ex) {
            try { Console.Error.WriteLine(ex); } catch {}
            return -1;
        }
    }
}
