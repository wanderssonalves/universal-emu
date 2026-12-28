package io.github.wanderssonalves.universal_emu

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import androidx.core.content.FileProvider
import io.flutter.plugin.common.MethodChannel
import java.io.File

class AndroidExternalLauncher(private val activity: Activity) {

    private data class KnownEmulator(
        val coreId: String,
        val packageName: String,
        val displayName: String,
        val officialUrl: String,
    )

    private val knownEmulators: List<KnownEmulator> = listOf(
        // Switch
        KnownEmulator(
            coreId = "ue_switch",
            packageName = "dev.eden.eden_emulator",
            displayName = "Eden",
            officialUrl = "https://eden-emu.dev",
        ),
        KnownEmulator(
            coreId = "ue_switch",
            packageName = "org.eden.eden_emulator",
            displayName = "Eden (Legacy)",
            officialUrl = "https://eden-emu.dev",
        ),
        KnownEmulator(
            coreId = "ue_switch",
            packageName = "org.citron.citron_emu",
            displayName = "Citron",
            officialUrl = "https://citron-emu.org",
        ),
        KnownEmulator(
            coreId = "ue_switch",
            packageName = "org.kenjinx.android",
            displayName = "Kenji-NX",
            officialUrl = "https://github.com/Kenji-NX/Android-Releases",
        ),
        KnownEmulator(
            coreId = "ue_switch",
            packageName = "io.github.kenjinx.android",
            displayName = "Kenji-NX (GitHub)",
            officialUrl = "https://github.com/Kenji-NX/Android-Releases",
        ),
        KnownEmulator(
            coreId = "ue_switch",
            packageName = "org.sudachi.sudachi_emu",
            displayName = "Sudachi",
            officialUrl = "https://sudachi.emuplace.app",
        ),
        KnownEmulator(
            coreId = "ue_switch",
            packageName = "org.yuzu.yuzu_emu",
            displayName = "Yuzu",
            officialUrl = "https://github.com/yuzu-emu/yuzu-android",
        ),
        // 3DS optional external (Vulkan + Async Shaders)
        KnownEmulator(
            coreId = "citra",
            packageName = "org.azahar_emu.azahar",
            displayName = "Azahar",
            officialUrl = "https://github.com/azahar-emu/azahar",
        ),
        KnownEmulator(
            coreId = "citra",
            packageName = "io.github.azahar_emu.azahar",
            displayName = "Azahar (GitHub)",
            officialUrl = "https://github.com/azahar-emu/azahar",
        ),
        KnownEmulator(
            coreId = "citra",
            packageName = "io.github.lime3ds.android",
            displayName = "Lime3DS",
            officialUrl = "https://github.com/Lime3DS/lime3ds-archive",
        ),
        KnownEmulator(
            coreId = "citra",
            packageName = "io.github.mandarine3ds.mandarine",
            displayName = "Mandarine",
            officialUrl = "https://github.com/mandarine3ds/mandarine",
        ),
        // PS Vita
        KnownEmulator(
            coreId = "ue_vita",
            packageName = "org.vita3k.emulator",
            displayName = "Vita3K",
            officialUrl = "https://vita3k.org",
        ),
        // Wii U
        KnownEmulator(
            coreId = "ue_wiiu",
            packageName = "info.cemu.cemu",
            displayName = "Cemu",
            officialUrl = "https://cemu.info",
        ),
        KnownEmulator(
            coreId = "ue_wiiu",
            packageName = "info.cemu.Cemu",
            displayName = "Cemu (Android)",
            officialUrl = "https://cemu.info",
        ),
        // PS3
        KnownEmulator(
            coreId = "ue_ps3",
            packageName = "net.rpcsx.android",
            displayName = "RPCSX",
            officialUrl = "https://github.com/RPCSX/rpcsx-ui-android",
        ),
        KnownEmulator(
            coreId = "ue_ps3",
            packageName = "org.rpcsx.rpcsx",
            displayName = "RPCSX (Legacy)",
            officialUrl = "https://github.com/RPCSX/rpcsx-ui-android",
        ),
        KnownEmulator(
            coreId = "ue_ps3",
            packageName = "aenu.aps3e",
            displayName = "aPS3e",
            officialUrl = "https://github.com/aenu1/aps3e",
        ),
        // PS2 optional external
        KnownEmulator(
            coreId = "pcsx2",
            packageName = "xyz.aethersx2.android",
            displayName = "NetherSX2 / AetherSX2",
            officialUrl = "https://github.com/Trixarian/NetherSX2-patch",
        ),
    )

    fun handleDetectExternalEmulators(
        customPackages: Map<String, String>?,
        result: MethodChannel.Result,
    ) {
        try {
            val detected = mutableListOf<Map<String, Any?>>()
            val seenPairs = mutableSetOf<Pair<String, String>>()

            for (emu in knownEmulators) {
                seenPairs.add(emu.coreId to emu.packageName)
                val info = queryPackageInfo(emu.packageName)
                detected.add(
                    mapOf(
                        "coreId" to emu.coreId,
                        "packageName" to emu.packageName,
                        "displayName" to emu.displayName,
                        "installed" to (info != null),
                        "versionName" to info?.versionName,
                        "officialUrl" to emu.officialUrl,
                        "isCustom" to false,
                    ),
                )
            }

            if (customPackages != null) {
                for ((rawCoreId, rawPackage) in customPackages) {
                    val coreId = rawCoreId.trim()
                    val packageName = rawPackage.trim()
                    if (coreId.isEmpty() || packageName.isEmpty()) continue
                    if (!seenPairs.add(coreId to packageName)) continue

                    val info = queryPackageInfo(packageName)
                    val appLabel = resolveAppLabel(info) ?: packageName
                    detected.add(
                        mapOf(
                            "coreId" to coreId,
                            "packageName" to packageName,
                            "displayName" to appLabel,
                            "installed" to (info != null),
                            "versionName" to info?.versionName,
                            "officialUrl" to "",
                            "isCustom" to true,
                        ),
                    )
                }
            }

            result.success(detected)
        } catch (e: Exception) {
            result.error("DETECT_ERROR", e.message ?: "Failed to detect external emulators", null)
        }
    }

    fun handleLaunchExternalEmulator(
        args: Map<String, Any?>?,
        result: MethodChannel.Result,
    ) {
        val packageName = (args?.get("packageName") as? String)?.trim().orEmpty()
        val romPath = (args?.get("romPath") as? String)?.trim()?.takeIf { it.isNotEmpty() }
        val safUri = (args?.get("safUri") as? String)?.trim()?.takeIf { it.isNotEmpty() }
        val coreId = (args?.get("coreId") as? String)?.trim().orEmpty()
        val titleId = (args?.get("titleId") as? String)?.trim()?.takeIf { it.isNotEmpty() }

        if (packageName.isEmpty()) {
            result.success(
                mapOf(
                    "launched" to false,
                    "mode" to "none",
                    "error" to "Missing packageName",
                ),
            )
            return
        }

        val uri = buildReadableUri(safUri, romPath)
        if (uri != null) {
            try {
                activity.grantUriPermission(
                    packageName,
                    uri,
                    Intent.FLAG_GRANT_READ_URI_PERMISSION,
                )
            } catch (_: Exception) {
                // Best effort; FLAG_GRANT_READ_URI_PERMISSION is also set on the Intent.
            }
        }

        val hasDirectPayload = uri != null || romPath != null || titleId != null
        if (hasDirectPayload) {
            val directIntent = buildDirectIntent(
                packageName = packageName,
                coreId = coreId,
                uri = uri,
                romPath = romPath,
                titleId = titleId,
            )
            try {
                activity.startActivity(directIntent)
                result.success(
                    mapOf(
                        "launched" to true,
                        "mode" to "direct",
                    ),
                )
                return
            } catch (_: ActivityNotFoundException) {
                // Fall through to app_home fallback.
            } catch (_: SecurityException) {
                // Fall through to app_home fallback.
            } catch (e: Exception) {
                // Fall through to app_home fallback; if fallback also fails, report error.
                val fallback = tryLaunchAppHome(packageName)
                if (fallback != null) {
                    result.success(fallback)
                    return
                }
                result.success(
                    mapOf(
                        "launched" to false,
                        "mode" to "none",
                        "error" to (e.message ?: "Failed to launch external emulator"),
                    ),
                )
                return
            }
        }

        val fallback = tryLaunchAppHome(packageName)
        if (fallback != null) {
            result.success(fallback)
            return
        }

        result.success(
            mapOf(
                "launched" to false,
                "mode" to "none",
                "error" to "App not installed or unable to launch: $packageName",
            ),
        )
    }

    fun handleOpenExternalUrl(url: String?, result: MethodChannel.Result) {
        val trimmed = url?.trim().orEmpty()
        if (trimmed.isEmpty()) {
            result.success(false)
            return
        }
        try {
            val parsed = Uri.parse(trimmed)
            val scheme = parsed.scheme?.lowercase()
            if (scheme != "http" && scheme != "https") {
                result.success(false)
                return
            }
            val intent = Intent(Intent.ACTION_VIEW, parsed).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            activity.startActivity(intent)
            result.success(true)
        } catch (_: Exception) {
            result.success(false)
        }
    }

    private fun queryPackageInfo(packageName: String): PackageInfo? {
        return try {
            val pm = activity.packageManager
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                pm.getPackageInfo(packageName, PackageManager.PackageInfoFlags.of(0))
            } else {
                @Suppress("DEPRECATION")
                pm.getPackageInfo(packageName, 0)
            }
        } catch (_: PackageManager.NameNotFoundException) {
            null
        } catch (_: Exception) {
            null
        }
    }

    private fun resolveAppLabel(info: PackageInfo?): String? {
        val appInfo = info?.applicationInfo ?: return null
        return try {
            activity.packageManager.getApplicationLabel(appInfo).toString().takeIf { it.isNotBlank() }
        } catch (_: Exception) {
            null
        }
    }

    private fun buildReadableUri(safUri: String?, romPath: String?): Uri? {
        if (!safUri.isNullOrBlank()) {
            return try {
                Uri.parse(safUri)
            } catch (_: Exception) {
                null
            }
        }
        if (!romPath.isNullOrBlank()) {
            val file = File(romPath)
            if (file.exists()) {
                return try {
                    FileProvider.getUriForFile(
                        activity,
                        "${activity.packageName}.fileprovider",
                        file,
                    )
                } catch (_: IllegalArgumentException) {
                    null
                } catch (_: Exception) {
                    null
                }
            }
        }
        return null
    }

    private fun buildDirectIntent(
        packageName: String,
        coreId: String,
        uri: Uri?,
        romPath: String?,
        titleId: String?,
    ): Intent {
        val intent = Intent(Intent.ACTION_VIEW).apply {
            setPackage(packageName)
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }

        val pkgLower = packageName.lowercase()
        when {
            pkgLower == "org.vita3k.emulator" || coreId == "ue_vita" -> {
                if (!titleId.isNullOrBlank()) {
                    intent.putExtra("AppStartParameters", arrayOf("-r", titleId))
                } else if (uri != null) {
                    intent.setDataAndType(uri, "*/*")
                }
            }
            pkgLower.startsWith("info.cemu.") || coreId == "ue_wiiu" -> {
                if (uri != null) {
                    intent.setDataAndType(uri, "*/*")
                }
                if (!romPath.isNullOrBlank()) {
                    intent.putExtra("romPath", romPath)
                }
            }
            pkgLower == "xyz.aethersx2.android" || coreId == "pcsx2" -> {
                val bootPath = romPath ?: uri?.toString()
                if (!bootPath.isNullOrBlank()) {
                    intent.putExtra("bootPath", bootPath)
                }
                if (uri != null) {
                    intent.setDataAndType(uri, "*/*")
                }
            }
            coreId == "ue_ps3" ||
                pkgLower == "net.rpcsx.android" ||
                pkgLower == "org.rpcsx.rpcsx" ||
                pkgLower == "aenu.aps3e" -> {
                if (uri != null) {
                    intent.setDataAndType(uri, "*/*")
                }
            }
            coreId == "citra" ||
                pkgLower.contains("azahar") ||
                pkgLower.contains("lime3ds") ||
                pkgLower.contains("mandarine") -> {
                if (uri != null) {
                    intent.setDataAndType(uri, "*/*")
                }
                if (!romPath.isNullOrBlank()) {
                    intent.putExtra("romPath", romPath)
                }
            }
            coreId == "ue_switch" ||
                pkgLower.contains("eden") ||
                pkgLower.contains("citron") ||
                pkgLower.contains("kenjinx") ||
                pkgLower.contains("sudachi") ||
                pkgLower.contains("yuzu") -> {
                if (uri != null) {
                    intent.setDataAndType(uri, "*/*")
                }
                if (!romPath.isNullOrBlank()) {
                    intent.putExtra("romPath", romPath)
                }
            }
            else -> {
                if (uri != null) {
                    intent.setDataAndType(uri, "*/*")
                }
                if (!romPath.isNullOrBlank()) {
                    intent.putExtra("romPath", romPath)
                }
            }
        }

        return intent
    }

    private fun tryLaunchAppHome(packageName: String): Map<String, Any?>? {
        return try {
            val homeIntent = activity.packageManager.getLaunchIntentForPackage(packageName)
                ?: return null
            homeIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            activity.startActivity(homeIntent)
            mapOf(
                "launched" to true,
                "mode" to "app_home",
            )
        } catch (_: Exception) {
            null
        }
    }
}
