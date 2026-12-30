package io.github.wanderssonalves.universal_emu

import android.app.ActivityManager
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.os.BatteryManager
import android.os.Build
import android.os.Debug
import android.os.Environment
import android.os.PowerManager
import android.os.StatFs
import android.system.Os
import android.system.OsConstants
import android.util.DisplayMetrics
import android.view.WindowManager
import io.flutter.plugin.common.EventChannel
import java.io.File
import java.util.concurrent.atomic.AtomicInteger

/**
 * Collects real, public-API Android hardware capabilities, thermal state, and
 * memory pressure telemetry to drive universal adaptive emulation policies.
 */
class DeviceHardwareDetector(private val context: Context) {
    companion object {
        const val MEMORY_PRESSURE_CHANNEL = "universal_emu/memory_pressure"
    }

    private val lastTrimLevel = AtomicInteger(0)

    @Volatile
    private var memorySink: EventChannel.EventSink? = null

    val memoryPressureStreamHandler = object : EventChannel.StreamHandler {
        override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
            memorySink = events
        }

        override fun onCancel(arguments: Any?) {
            memorySink = null
        }
    }

    fun onTrimMemory(level: Int) {
        lastTrimLevel.set(level)
        val sink = memorySink ?: return
        try {
            sink.success(
                mapOf(
                    "trimLevel" to level,
                    "timestampMs" to System.currentTimeMillis(),
                ),
            )
        } catch (_: Throwable) {
        }
    }

    fun collectCapabilities(): Map<String, Any?> {
        val am = context.getSystemService(Context.ACTIVITY_SERVICE) as? ActivityManager
        val pm = context.getSystemService(Context.POWER_SERVICE) as? PowerManager
        val pkgMgr = context.packageManager

        val memInfo = ActivityManager.MemoryInfo()
        am?.getMemoryInfo(memInfo)
        val totalRamMb = (memInfo.totalMem / (1024L * 1024L)).toInt()
        val availRamMb = (memInfo.availMem / (1024L * 1024L)).toInt()
        val isLowRam = am?.isLowRamDevice ?: (totalRamMb in 1..3072)
        val memClassMb = am?.memoryClass ?: 256
        val largeMemClassMb = am?.largeMemoryClass ?: 512

        val cpuInfo = readCpuTopology()
        val pageSize = try {
            Os.sysconf(OsConstants._SC_PAGESIZE).toInt()
        } catch (_: Throwable) {
            4096
        }

        val reqGlEsVersion = am?.deviceConfigurationInfo?.reqGlEsVersion ?: 0x00030000
        val glEsMajor = (reqGlEsVersion and 0xFFFF0000.toInt()) ushr 16
        val glEsMinor = reqGlEsVersion and 0x0000FFFF

        val vulkanVersion = queryFeatureVersion(pkgMgr, PackageManager.FEATURE_VULKAN_HARDWARE_VERSION)
        val vulkanLevel = queryFeatureVersion(pkgMgr, PackageManager.FEATURE_VULKAN_HARDWARE_LEVEL)

        val displayInfo = readDisplayInfo()
        val availStorageMb = readAvailableStorageMb()
        val battery = readBatteryInfo()

        val thermalStatus = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            pm?.currentThermalStatus ?: 0
        } else {
            0
        }
        val thermalHeadroom = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            try {
                val h = pm?.getThermalHeadroom(10) ?: Float.NaN
                if (h.isFinite() && h > 0f) h.toDouble() else null
            } catch (_: Throwable) {
                null
            }
        } else {
            null
        }
        val isPowerSave = pm?.isPowerSaveMode ?: false

        val socModel = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            Build.SOC_MODEL.ifBlank { Build.HARDWARE }
        } else {
            Build.HARDWARE
        }
        val socManufacturer = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            Build.SOC_MANUFACTURER
        } else {
            Build.MANUFACTURER
        }

        val abis = Build.SUPPORTED_ABIS.toList()
        val hasNeon = abis.any { it.contains("arm64") } || cpuInfo.hasNeonFlag

        return mapOf(
            "platform" to "android",
            "sdkInt" to Build.VERSION.SDK_INT,
            "androidRelease" to Build.VERSION.RELEASE,
            "deviceModel" to Build.MODEL,
            "manufacturer" to Build.MANUFACTURER,
            "socModel" to socModel,
            "socManufacturer" to socManufacturer,
            "supportedAbis" to abis,
            "cpuCores" to cpuInfo.totalCores,
            "perfCores" to cpuInfo.perfCores,
            "effCores" to cpuInfo.effCores,
            "maxFreqKhz" to cpuInfo.maxFreqKhz,
            "minFreqKhz" to cpuInfo.minFreqKhz,
            "hasNeon" to hasNeon,
            "glEsMajor" to glEsMajor,
            "glEsMinor" to glEsMinor,
            "vulkanVersion" to vulkanVersion,
            "vulkanLevel" to vulkanLevel,
            "supportsHardwareBuffer" to (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O),
            "totalRamMb" to totalRamMb,
            "availRamMb" to availRamMb,
            "isLowRamDevice" to isLowRam,
            "memoryClassMb" to memClassMb,
            "largeMemoryClassMb" to largeMemClassMb,
            "pageSizeBytes" to pageSize,
            "screenWidth" to displayInfo.width,
            "screenHeight" to displayInfo.height,
            "refreshRateHz" to displayInfo.refreshRateHz,
            "availStorageMb" to availStorageMb,
            "thermalStatus" to thermalStatus,
            "thermalHeadroom" to thermalHeadroom,
            "isPowerSaveMode" to isPowerSave,
            "batteryLevel" to battery.level,
            "batteryTempC" to battery.tempC,
            "lastTrimLevel" to lastTrimLevel.get(),
        )
    }

    fun collectRuntimeTelemetry(): Map<String, Any?> {
        val am = context.getSystemService(Context.ACTIVITY_SERVICE) as? ActivityManager
        val pm = context.getSystemService(Context.POWER_SERVICE) as? PowerManager
        val memInfo = ActivityManager.MemoryInfo()
        am?.getMemoryInfo(memInfo)

        val pssKb = Debug.getPss()
        val nativeHeapKb = Debug.getNativeHeapAllocatedSize() / 1024L
        val thermalStatus = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            pm?.currentThermalStatus ?: 0
        } else {
            0
        }
        val thermalHeadroom = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            try {
                val h = pm?.getThermalHeadroom(10) ?: Float.NaN
                if (h.isFinite() && h > 0f) h.toDouble() else null
            } catch (_: Throwable) {
                null
            }
        } else {
            null
        }
        val battery = readBatteryInfo()

        return mapOf(
            "pssMb" to (pssKb / 1024.0),
            "nativeHeapMb" to (nativeHeapKb / 1024.0),
            "availRamMb" to (memInfo.availMem / (1024L * 1024L)).toInt(),
            "lowMemory" to memInfo.lowMemory,
            "thermalStatus" to thermalStatus,
            "thermalHeadroom" to thermalHeadroom,
            "isPowerSaveMode" to (pm?.isPowerSaveMode ?: false),
            "batteryLevel" to battery.level,
            "batteryTempC" to battery.tempC,
            "lastTrimLevel" to lastTrimLevel.get(),
        )
    }

    private data class CpuTopology(
        val totalCores: Int,
        val perfCores: Int,
        val effCores: Int,
        val maxFreqKhz: Int,
        val minFreqKhz: Int,
        val hasNeonFlag: Boolean,
    )

    private fun readCpuTopology(): CpuTopology {
        val total = Runtime.getRuntime().availableProcessors().coerceAtLeast(1)
        val freqs = mutableListOf<Int>()
        for (i in 0 until total) {
            val f = File("/sys/devices/system/cpu/cpu$i/cpufreq/cpuinfo_max_freq")
            val khz = try {
                if (f.exists() && f.canRead()) f.readText().trim().toIntOrNull() else null
            } catch (_: Throwable) {
                null
            }
            if (khz != null && khz > 0) {
                freqs.add(khz)
            }
        }
        val maxFreq = freqs.maxOrNull() ?: 0
        val minFreq = freqs.minOrNull() ?: 0
        val perfCount: Int
        val effCount: Int
        if (freqs.size >= 2 && maxFreq > minFreq) {
            val threshold = minFreq + ((maxFreq - minFreq) / 4)
            perfCount = freqs.count { it > threshold }.coerceAtLeast(1)
            effCount = (total - perfCount).coerceAtLeast(0)
        } else {
            perfCount = total
            effCount = 0
        }
        val hasNeonFlag = try {
            val cpuinfo = File("/proc/cpuinfo")
            if (cpuinfo.exists() && cpuinfo.canRead()) {
                val txt = cpuinfo.readText().lowercase()
                txt.contains("asimd") || txt.contains("neon")
            } else {
                false
            }
        } catch (_: Throwable) {
            false
        }
        return CpuTopology(
            totalCores = total,
            perfCores = perfCount,
            effCores = effCount,
            maxFreqKhz = maxFreq,
            minFreqKhz = minFreq,
            hasNeonFlag = hasNeonFlag,
        )
    }

    private fun queryFeatureVersion(pkgMgr: PackageManager, featureName: String): Int {
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                pkgMgr.systemAvailableFeatures
                    .firstOrNull { it.name == featureName }
                    ?.version ?: 0
            } else {
                0
            }
        } catch (_: Throwable) {
            0
        }
    }

    private data class DisplayData(val width: Int, val height: Int, val refreshRateHz: Double)

    private fun readDisplayInfo(): DisplayData {
        return try {
            val wm = context.getSystemService(Context.WINDOW_SERVICE) as? WindowManager
            val dm = DisplayMetrics()
            @Suppress("DEPRECATION")
            val display = wm?.defaultDisplay
            @Suppress("DEPRECATION")
            display?.getRealMetrics(dm)
            val hz = display?.refreshRate?.toDouble() ?: 60.0
            DisplayData(dm.widthPixels, dm.heightPixels, hz)
        } catch (_: Throwable) {
            DisplayData(0, 0, 60.0)
        }
    }

    private fun readAvailableStorageMb(): Long {
        return try {
            val path = context.filesDir ?: Environment.getDataDirectory()
            val stat = StatFs(path.absolutePath)
            stat.availableBytes / (1024L * 1024L)
        } catch (_: Throwable) {
            0L
        }
    }

    private data class BatteryData(val level: Int, val tempC: Double)

    private fun readBatteryInfo(): BatteryData {
        return try {
            val intent = context.registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
            val level = intent?.getIntExtra(BatteryManager.EXTRA_LEVEL, -1) ?: -1
            val scale = intent?.getIntExtra(BatteryManager.EXTRA_SCALE, 100) ?: 100
            val pct = if (level >= 0 && scale > 0) (level * 100) / scale else -1
            val tempTenths = intent?.getIntExtra(BatteryManager.EXTRA_TEMPERATURE, 0) ?: 0
            BatteryData(pct, tempTenths / 10.0)
        } catch (_: Throwable) {
            BatteryData(-1, 0.0)
        }
    }
}
