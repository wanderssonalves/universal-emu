package io.github.wanderssonalves.universal_emu

import android.net.Uri
import android.view.KeyEvent
import android.view.MotionEvent
import androidx.activity.result.ActivityResultLauncher
import androidx.activity.result.contract.ActivityResultContracts
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    private val channelName = "universal_emu/android"

    private val openMultipleDocumentsLauncher: ActivityResultLauncher<Array<String>> =
        registerForActivityResult(ActivityResultContracts.OpenMultipleDocuments()) { uris ->
            safRomImporter.handlePickRomFilesResult(uris)
        }

    private val openDocumentTreeLauncher: ActivityResultLauncher<Uri?> =
        registerForActivityResult(ActivityResultContracts.OpenDocumentTree()) { treeUri ->
            safRomImporter.handlePickRomFolderResult(treeUri)
        }

    private val safRomImporter: SafRomImporter by lazy {
        SafRomImporter(
            activity = this,
            openMultipleDocumentsLauncher = openMultipleDocumentsLauncher,
            openDocumentTreeLauncher = openDocumentTreeLauncher,
        )
    }

    private val raKeystoreHelper = RaKeystoreHelper()
    private val videoTextureHandler = VideoTextureHandler()
    private val gamepadHandler: AndroidGamepadHandler by lazy {
        AndroidGamepadHandler(applicationContext)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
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
                "pickRomFolder" -> safRomImporter.pickRomFolder(
                    call.argument<List<String>>("extensions"),
                    result,
                )
                "protectSecret" -> raKeystoreHelper.handleProtectSecret(call.arguments, result)
                "unprotectSecret" -> raKeystoreHelper.handleUnprotectSecret(call.arguments, result)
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

    override fun onDestroy() {
        gamepadHandler.dispose()
        safRomImporter.dispose()
        videoTextureHandler.disposeAll()
        super.onDestroy()
    }
}
