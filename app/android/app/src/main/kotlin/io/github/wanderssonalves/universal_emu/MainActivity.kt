package io.github.wanderssonalves.universal_emu

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Debug
import android.os.PowerManager
import android.util.Log
import android.view.KeyEvent
import android.view.MotionEvent
import androidx.activity.result.ActivityResultLauncher
import androidx.activity.result.IntentSenderRequest
import androidx.activity.result.contract.ActivityResultContracts
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    private val channelName = "universal_emu/android"
    private var pendingOAuthResult: MethodChannel.Result? = null

    private val openMultipleDocumentsLauncher: ActivityResultLauncher<Array<String>> =
        registerForActivityResult(ActivityResultContracts.OpenMultipleDocuments()) { uris ->
            safRomImporter.handlePickRomFilesResult(uris)
        }

    private val openDocumentTreeLauncher: ActivityResultLauncher<Uri?> =
        registerForActivityResult(ActivityResultContracts.OpenDocumentTree()) { treeUri ->
            safRomImporter.handlePickRomFolderResult(treeUri)
        }

    private val createDocumentLauncher: ActivityResultLauncher<String> =
        registerForActivityResult(ActivityResultContracts.CreateDocument("*/*")) { destUri ->
            safRomImporter.handleCreateDocumentResult(destUri)
        }

    private val safRomImporter: SafRomImporter by lazy {
        SafRomImporter(
            activity = this,
            openMultipleDocumentsLauncher = openMultipleDocumentsLauncher,
            openDocumentTreeLauncher = openDocumentTreeLauncher,
            createDocumentLauncher = createDocumentLauncher,
        )
    }

    private val driveAuthIntentSenderLauncher: ActivityResultLauncher<IntentSenderRequest> =
        registerForActivityResult(ActivityResultContracts.StartIntentSenderForResult()) { activityResult ->
            googleDriveAuth.handleIntentSenderResult(activityResult)
        }

    private val googleDriveAuth: GoogleDriveAndroidAuth by lazy {
        GoogleDriveAndroidAuth(
            activity = this,
            intentSenderLauncher = driveAuthIntentSenderLauncher,
        )
    }

    private val externalLauncher: AndroidExternalLauncher by lazy {
        AndroidExternalLauncher(activity = this)
    }

    private val raKeystoreHelper = RaKeystoreHelper()
    private val videoTextureHandler = VideoTextureHandler()
    private val gamepadHandler: AndroidGamepadHandler by lazy {
        AndroidGamepadHandler(applicationContext)
    }

    private external fun nativeInitAndroidContext(context: Context)

    private fun ensureNativeAndroidContext() {
        if (!nativeLibraryLoaded) return
        try {
            nativeInitAndroidContext(applicationContext)
        } catch (e: Throwable) {
            Log.e(TAG, "Failed to initialize native Android ndk_context", e)
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        ensureNativeAndroidContext()
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        ensureNativeAndroidContext()
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        EventChannel(messenger, SafRomImporter.IMPORT_PROGRESS_CHANNEL)
            .setStreamHandler(safRomImporter.progressStreamHandler)

        MethodChannel(messenger, channelName).setMethodCallHandler { call, result ->
            when (call.method) {
                "getAppFilesDir" -> result.success(applicationContext.filesDir.absolutePath)
                "getNativeLibDir" -> result.success(applicationContext.applicationInfo.nativeLibraryDir)
                "cancelImport" -> {
                    safRomImporter.cancelImport()
                    result.success(null)
                }
                "pickRomFiles" -> safRomImporter.pickRomFiles(result)
                "pickBiosFiles" -> safRomImporter.pickBiosFiles(result)
                "pickSingleFile" -> safRomImporter.pickSingleFile(result)
                "exportFile" -> safRomImporter.exportFileToUser(
                    call.argument<String>("sourcePath"),
                    call.argument<String>("suggestedName"),
                    result,
                )
                "pickRomFolder" -> safRomImporter.pickRomFolder(
                    call.argument<List<String>>("extensions"),
                    result,
                )
                "protectSecret" -> raKeystoreHelper.handleProtectSecret(call.arguments, result)
                "unprotectSecret" -> raKeystoreHelper.handleUnprotectSecret(call.arguments, result)
                "authorizeDrive" -> googleDriveAuth.authorize(
                    call.argument<Boolean>("interactive") ?: true,
                    result,
                )
                "launchOAuthUrl" -> handleLaunchOAuthUrl(call.argument<String>("url"), result)
                "detectExternalEmulators" -> externalLauncher.handleDetectExternalEmulators(
                    call.argument<Map<String, String>>("customPackages"),
                    result,
                )
                "launchExternalEmulator" -> {
                    @Suppress("UNCHECKED_CAST")
                    externalLauncher.handleLaunchExternalEmulator(
                        call.arguments as? Map<String, Any?>,
                        result,
                    )
                }
                "openExternalUrl" -> externalLauncher.handleOpenExternalUrl(
                    call.argument<String>("url"),
                    result,
                )
                "setKeepScreenOn" -> {
                    val enabled = call.argument<Boolean>("enabled") ?: (call.arguments as? Boolean) ?: false
                    runOnUiThread {
                        if (enabled) {
                            window.addFlags(android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        } else {
                            window.clearFlags(android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        }
                    }
                    result.success(true)
                }
                "getRuntimeTelemetry" -> {
                    val pssKb = Debug.getPss()
                    val thermalStatus = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                        val pm = getSystemService(Context.POWER_SERVICE) as? PowerManager
                        pm?.currentThermalStatus ?: 0
                    } else {
                        0
                    }
                    result.success(
                        mapOf(
                            "pssMb" to (pssKb / 1024.0),
                            "thermalStatus" to thermalStatus,
                        ),
                    )
                }
                else -> result.notImplemented()
            }
        }

        videoTextureHandler.attach(flutterEngine)
        gamepadHandler.attach(flutterEngine)
    }

    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        if (gamepadHandler.handleKeyEvent(event)) {
            return true
        }
        return super.dispatchKeyEvent(event)
    }

    override fun onGenericMotionEvent(event: MotionEvent): Boolean {
        if (gamepadHandler.handleGenericMotionEvent(event)) {
            return true
        }
        return super.onGenericMotionEvent(event)
    }

    private fun handleLaunchOAuthUrl(url: String?, result: MethodChannel.Result) {
        if (url.isNullOrBlank()) {
            result.error("INVALID_ARG", "Missing OAuth URL.", null)
            return
        }
        pendingOAuthResult?.error("CANCELLED", "Superseded by a new OAuth request.", null)
        pendingOAuthResult = result
        try {
            startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)))
        } catch (e: Exception) {
            pendingOAuthResult = null
            result.error("LAUNCH_FAILED", e.message ?: "Unable to open OAuth URL.", null)
        }
    }

    private fun isOAuthRedirectUri(data: Uri?): Boolean {
        val scheme = data?.scheme ?: return false
        val validScheme = scheme.startsWith("com.googleusercontent.apps.") ||
            scheme == "universal-emu-oauth"
        if (!validScheme) return false
        return data.path == "/oauth2redirect" ||
            data.getQueryParameter("code") != null ||
            data.getQueryParameter("error") != null
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val data = intent.data
        if (isOAuthRedirectUri(data)) {
            pendingOAuthResult?.success(data.toString())
            pendingOAuthResult = null
        }
    }

    override fun onDestroy() {
        pendingOAuthResult?.error("CANCELLED", "Activity destroyed before OAuth completed.", null)
        pendingOAuthResult = null
        googleDriveAuth.dispose()
        gamepadHandler.dispose()
        safRomImporter.dispose()
        videoTextureHandler.disposeAll()
        super.onDestroy()
    }

    companion object {
        private const val TAG = "UniversalEmu"

        private val nativeLibraryLoaded: Boolean = try {
            System.loadLibrary("bridge")
            true
        } catch (e: Throwable) {
            Log.e(TAG, "Failed to load native libbridge.so", e)
            false
        }
    }
}
