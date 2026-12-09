using System.Runtime.InteropServices;
using LibHac.Tools.FsSystem;
using Ryujinx.Audio.Backends.Dummy;
using Ryujinx.Common;
using Ryujinx.Common.Logging;
using Ryujinx.Common.Configuration;
using Ryujinx.Common.Configuration.Multiplayer;
using Ryujinx.Common.Configuration.Hid.Controller;
using Ryujinx.Cpu;
using Ryujinx.Graphics.OpenGL;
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
using Ryujinx.Horizon.Sdk.Ncm.Impl;
using Ryujinx.Horizon.Sdk.Hid.Types;
using Ryujinx.Horizon.Sdk.Hid.Types.Npad;
using Ryujinx.Horizon.Sdk.Settings.Types;
using Ryujinx.Horizon.Services.Account;
using Ryujinx.Horizon.Services.AppletManager;
using Ryujinx.Horizon.Services.Ncm;
using Ryujinx.Horizon.Services.Hid;
using GL = OpenTK.Graphics.OpenGL.GL;
using C = Ryujinx.Common.Configuration.Hid;

sealed class Ui : IHostUIHandler {
    public IHostUITheme HostUITheme { get; } = new HeadlessHostUiTheme();
    public bool DisplayInputDialog(SoftwareKeyboardUIArgs args, out string text) { text = ""; return false; }
    public bool DisplayMessageDialog(string title, string message) => false;
    public bool DisplayMessageDialog(ControllerAppletUIArgs args) => false;
    public bool DisplayCabinetDialog(out string text) { text = ""; return false; }
    public void DisplayCabinetMessageDialog() {}
    public IDynamicTextInputHandler CreateDynamicTextInputHandler() => new HeadlessDynamicTextInputHandler();
    public void ExecuteProgram(ProgramSpecifyKind kind, ulong value) => Entry.Stop();
    public bool DisplayErrorAppletDialog(string title,string message,string[] buttonsText,(uint Module,uint Description)? errorCode=null) => false;
    public UserProfile ShowPlayerSelectDialog() => AccountSaveDataManager.GetLastUsedUser();
    public void TakeScreenshot() {}
}

sealed unsafe class Bindings(nint proc) : OpenTK.IBindingsContext {
    public nint GetProcAddress(string name) {
        var ptr = Marshal.StringToCoTaskMemUTF8(name);
        try { return ((delegate* unmanaged[Cdecl]<nint,nint>)proc)(ptr); }
        finally { Marshal.FreeCoTaskMem(ptr); }
    }
}

sealed class SharedGl : IOpenGLContext {
    [DllImport("opengl32")] static extern nint wglGetCurrentDC();
    [DllImport("opengl32")] static extern nint wglGetCurrentContext();
    [DllImport("opengl32")] static extern bool wglMakeCurrent(nint dc,nint rc);
    [DllImport("opengl32")] static extern bool wglDeleteContext(nint rc);
    readonly nint dc = wglGetCurrentDC();
    readonly nint rc;
    public unsafe SharedGl(Bindings bindings) {
        var create = (delegate* unmanaged[Stdcall]<nint,nint,int*,nint>)bindings.GetProcAddress("wglCreateContextAttribsARB");
        int* attrs = stackalloc int[]{0x2091,4,0x2092,5,0x9126,1,0};
        if (dc == 0 || create == null || (rc = create(dc,wglGetCurrentContext(),attrs)) == 0)
            throw new InvalidOperationException("WGL shared context unavailable");
        if (!wglMakeCurrent(dc,rc)) { wglDeleteContext(rc); throw new InvalidOperationException(); }
        if (!wglMakeCurrent(dc,main)) throw new InvalidOperationException();
    }
    readonly nint main = wglGetCurrentContext();
    public bool HasContext() => wglGetCurrentContext() != 0;
    public void MakeCurrent() => wglMakeCurrent(dc,rc);
    public void Dispose() { if(wglGetCurrentContext()==rc) wglMakeCurrent(0,0); wglDeleteContext(rc); }
}

public static unsafe class Entry {
    static VirtualFileSystem fs;
    static Switch device;
    static OpenGLRenderer renderer;
    static string root;
    static volatile bool stopped;
    static readonly Queue<byte[]> queue = new();
    static readonly ControllerKeys[] keys = [
        ControllerKeys.B,ControllerKeys.Y,ControllerKeys.Minus,ControllerKeys.Plus,
        ControllerKeys.DpadUp,ControllerKeys.DpadDown,ControllerKeys.DpadLeft,ControllerKeys.DpadRight,
        ControllerKeys.A,ControllerKeys.X,ControllerKeys.L,ControllerKeys.R,
        ControllerKeys.Zl,ControllerKeys.Zr,ControllerKeys.LStick,ControllerKeys.RStick];
    static readonly List<GamepadInput> pads = new(4);
    public static void Stop() => stopped=true;
    static void Audio(byte[] data,int count) {
        if(count<4 || stopped) return;
        lock(queue) {
            if(queue.Count>=16) queue.Dequeue();
            queue.Enqueue(data.AsSpan(0,count & ~3).ToArray());
        }
    }
    static void Close() {
        stopped=true;
        var old=device;
        device=null;
        try { old?.Dispose(); }
        finally { old?.DisposeGpu(); lock(queue) queue.Clear(); }
    }
    static bool Open(string path,string system) {
        if(device!=null || !File.Exists(path) || !Path.IsPathFullyQualified(system)) return false;
        var ext=Path.GetExtension(path).ToLowerInvariant();
        if(ext is not (".nro" or ".nsp" or ".xci" or ".nca")) return false;
        using(var f=File.OpenRead(path)) {
            if(f.Length<0x80) return false;
            if(ext==".nro" || ext==".nsp") {
                f.Position=ext==".nro"?16:0;
                using var reader=new BinaryReader(f);
                if(reader.ReadUInt32()!=(ext==".nro"?0x304f524e:0x30534650)) return false;
            }
        }
        string dir=Path.GetFullPath(Path.Combine(system,"switch"));
        if(fs==null) {
            Logger.SetEnable(LogLevel.Trace,false);
            Logger.SetEnable(LogLevel.Debug,false);
            Directory.CreateDirectory(dir);
            AppDataManager.Initialize(dir);
            if(!string.Equals(AppDataManager.BaseDirPath,dir,StringComparison.OrdinalIgnoreCase)) return false;
            fs=VirtualFileSystem.CreateInstance(new ModLoader());
            LibHacHorizonManager.Initialize(fs);
            NcmService.InitContentManager(fs);
            AccountService.AccountManager=new AccountManager(LibHacHorizonManager.RyujinxClient,null);
            AmService.UserChannelPersistence=new UserChannelPersistence();
            root=dir;
        }
        if(root!=dir) return false;
        stopped=false;

        renderer=new OpenGLRenderer();
        device=new Switch(new DeviceConfig(MemoryConfiguration.MemoryConfiguration4GiB,
            MemoryManagerMode.SoftwarePageTable,false,false,0,false,IntegrityCheckLevel.ErrorOnInvalid,
            false,MultiplayerMode.Disabled,"","UTC",0,Language.AmericanEnglish,RegionCode.USA,
            false,0,new DirtyHacks(Array.Empty<ulong>())),
            new HorizonConfig(false,false,"","",true,AspectRatio.Fixed16x9,VSyncMode.Switch,
                60,TickSource.RealityTickScalar,1f),fs,renderer,new Ui(),
            new DummyHardwareDeviceDriver { Output=Audio }, _=>Stop());
        bool ok=ext switch {
            ".nro"=>device.LoadProgram(path), ".nsp"=>device.LoadNsp(path),
            ".xci"=>device.LoadXci(path), _=>device.LoadNca(path)
        };
        if(!ok) Close();
        return ok;
    }
    static void Attach(nint proc) {
        var bindings=new Bindings(proc);
        GL.LoadBindings(bindings);
        renderer.InitializeBackgroundContext(new SharedGl(bindings));
        renderer.Initialize(default);
        renderer.Window.SetSize(1280,720);
        device.Gpu.SetGpuThread();
        device.Gpu.InitializeShaderCache(CancellationToken.None);
        HidService.HidImpl.RefreshInputConfig(Enumerable.Range(0,4).Select(i=>
            (C.InputConfig)new StandardControllerInputConfig { PlayerIndex=(C.PlayerIndex)i,
                ControllerType=C.ControllerType.ProController, Id=i.ToString() }).ToList());
    }
    static int Frame(nint target,ushort* buttons,delegate* unmanaged[Cdecl]<byte*,nuint,nuint> audio) {
        if(stopped || device==null) return -1;
        renderer.OutputFramebuffer=checked((int)target);
        pads.Clear();
        for(int p=0;p<4;p++) {
            ControllerKeys mask=0;
            for(int i=0;i<16;i++) if((buttons[p]&(1<<i))!=0) mask|=keys[i];
            pads.Add(new GamepadInput { PlayerId=(PlayerIndex)p, Buttons=mask });
        }
        Ryujinx.Horizon.Horizon.CurrentProcessBackup=HidService.HidProcess;
        HidService.HidImpl.Npads.Update(pads);
        int ready=0;
        long end=Environment.TickCount64+16;
        do {
            if(device.WaitFifo()) device.ProcessFrame();
            if(device.ConsumeFrameAvailable()) { device.PresentFrame(()=>{}); ready=1; break; }
        } while(!stopped && Environment.TickCount64<end);
        for(int i=0;i<16;i++) {
            byte[] data;
            lock(queue) if(!queue.TryDequeue(out data)) break;
            fixed(byte* ptr=data) audio(ptr,(nuint)data.Length/4);
        }
        return ready;
    }
    [UnmanagedCallersOnly]
    public static int Dispatch(int op,nint a,nint b,nint c) {
        try {
            switch(op) {
                case 0: return Open(Marshal.PtrToStringUTF8(a),Marshal.PtrToStringUTF8(b))?1:0;
                case 1: Attach(a); return 1;
                case 2: return Frame(a,(ushort*)b,(delegate* unmanaged[Cdecl]<byte*,nuint,nuint>)c);
                case 3: Close(); return 1;
                default: return -1;
            }
        } catch(Exception ex) {
            try { Console.Error.WriteLine(ex); } catch {}
            try { Close(); } catch {}
            return -1;
        }
    }
}
