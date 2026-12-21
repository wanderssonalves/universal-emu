package io.github.wanderssonalves.universal_emu

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.provider.DocumentsContract
import android.provider.OpenableColumns
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream

class MainActivity : FlutterActivity() {
    private val channelName = "universal_emu/android"
    private val reqPickRoms = 41021
    private val reqPickRomFolder = 41022
    private val copyBufferSize = 256 * 1024

    private var pendingPickResult: MethodChannel.Result? = null
    private var pendingFolderResult: MethodChannel.Result? = null
    private var pendingFolderExtensions: Set<String> = defaultRomExtensions

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getAppFilesDir" -> result.success(applicationContext.filesDir.absolutePath)
                    "getNativeLibDir" -> result.success(applicationContext.applicationInfo.nativeLibraryDir)
                    "pickRomFiles" -> {
                        if (pendingPickResult != null) {
                            result.success(emptyList<String>())
                            return@setMethodCallHandler
                        }
                        pendingPickResult = result
                        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = "*/*"
                            putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
                        }
                        startActivityForResult(intent, reqPickRoms)
                    }
                    "pickRomFolder" -> {
                        if (pendingFolderResult != null) {
                            result.success(emptyList<String>())
                            return@setMethodCallHandler
                        }
                        val rawExts = call.argument<List<String>>("extensions")
                        pendingFolderExtensions = if (!rawExts.isNullOrEmpty()) {
                            rawExts.map { it.trim().lowercase().removePrefix(".") }
                                .filter { it.isNotEmpty() }
                                .toSet()
                        } else {
                            defaultRomExtensions
                        }
                        pendingFolderResult = result
                        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).apply {
                            addFlags(
                                Intent.FLAG_GRANT_READ_URI_PERMISSION or
                                    Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION
                            )
                        }
                        startActivityForResult(intent, reqPickRomFolder)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        when (requestCode) {
            reqPickRoms -> handlePickRomFilesResult(resultCode, data)
            reqPickRomFolder -> handlePickRomFolderResult(resultCode, data)
        }
    }

    private fun handlePickRomFilesResult(resultCode: Int, data: Intent?) {
        val callback = pendingPickResult ?: return
        pendingPickResult = null

        if (resultCode != Activity.RESULT_OK || data == null) {
            callback.success(emptyList<String>())
            return
        }

        val uris = mutableListOf<Uri>()
        val clip = data.clipData
        if (clip != null) {
            for (i in 0 until clip.itemCount) {
                clip.getItemAt(i)?.uri?.let { uris.add(it) }
            }
        } else {
            data.data?.let { uris.add(it) }
        }

        Thread {
            val outPaths = mutableListOf<String>()
            val romsDir = File(applicationContext.filesDir, "UniversalEmu/roms")
            if (!romsDir.exists()) romsDir.mkdirs()

            for (uri in uris) {
                try {
                    val meta = queryFileMeta(uri)
                    val name = meta.first ?: "rom_${System.currentTimeMillis()}.bin"
                    val expectedSize = meta.second
                    val path = copyUriToRomsDir(uri, romsDir, name, expectedSize)
                    if (path != null) {
                        outPaths.add(path)
                    }
                } catch (_: Exception) {
                }
            }
            runOnUiThread { callback.success(outPaths) }
        }.start()
    }

    private fun handlePickRomFolderResult(resultCode: Int, data: Intent?) {
        val callback = pendingFolderResult ?: return
        val allowedExts = pendingFolderExtensions
        pendingFolderResult = null

        val treeUri = data?.data
        if (resultCode != Activity.RESULT_OK || treeUri == null) {
            callback.success(emptyList<String>())
            return
        }

        try {
            contentResolver.takePersistableUriPermission(
                treeUri,
                Intent.FLAG_GRANT_READ_URI_PERMISSION
            )
        } catch (_: Exception) {
        }

        Thread {
            val outPaths = mutableListOf<String>()
            val romsDir = File(applicationContext.filesDir, "UniversalEmu/roms")
            if (!romsDir.exists()) romsDir.mkdirs()

            try {
                val rootDocId = DocumentsContract.getTreeDocumentId(treeUri)
                scanDocumentTree(treeUri, rootDocId, allowedExts, romsDir, outPaths)
            } catch (_: Exception) {
            }
            runOnUiThread { callback.success(outPaths) }
        }.start()
    }

    private fun scanDocumentTree(
        treeUri: Uri,
        parentDocId: String,
        allowedExts: Set<String>,
        romsDir: File,
        outPaths: MutableList<String>,
    ) {
        val childrenUri = DocumentsContract.buildChildDocumentsUriUsingTree(treeUri, parentDocId)
        val projection = arrayOf(
            DocumentsContract.Document.COLUMN_DOCUMENT_ID,
            DocumentsContract.Document.COLUMN_DISPLAY_NAME,
            DocumentsContract.Document.COLUMN_MIME_TYPE,
            DocumentsContract.Document.COLUMN_SIZE
        )
        contentResolver.query(childrenUri, projection, null, null, null)?.use { cursor ->
            val idIdx = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_DOCUMENT_ID)
            val nameIdx = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_DISPLAY_NAME)
            val mimeIdx = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_MIME_TYPE)
            val sizeIdx = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_SIZE)

            while (cursor.moveToNext()) {
                val docId = if (idIdx >= 0) cursor.getString(idIdx) else null
                val name = if (nameIdx >= 0) cursor.getString(nameIdx) else null
                val mime = if (mimeIdx >= 0) cursor.getString(mimeIdx) else null
                val size = if (sizeIdx >= 0 && !cursor.isNull(sizeIdx)) cursor.getLong(sizeIdx) else -1L

                if (docId.isNullOrEmpty() || name.isNullOrEmpty()) continue

                if (mime == DocumentsContract.Document.MIME_TYPE_DIR) {
                    scanDocumentTree(treeUri, docId, allowedExts, romsDir, outPaths)
                    continue
                }

                val lower = name.lowercase()
                if (lower.contains("bios") ||
                    lower.contains("scph") ||
                    lower.endsWith(".srm") ||
                    lower.endsWith(".sav") ||
                    lower.endsWith(".state")
                ) {
                    continue
                }

                val dot = lower.lastIndexOf('.')
                if (dot < 0 || dot == lower.length - 1) continue
                val ext = lower.substring(dot + 1)
                if (!allowedExts.contains(ext)) continue

                try {
                    val docUri = DocumentsContract.buildDocumentUriUsingTree(treeUri, docId)
                    val path = copyUriToRomsDir(docUri, romsDir, name, size)
                    if (path != null) {
                        outPaths.add(path)
                    }
                } catch (_: Exception) {
                }
            }
        }
    }

    private fun copyUriToRomsDir(
        uri: Uri,
        romsDir: File,
        displayName: String,
        expectedSize: Long,
    ): String? {
        val safeName = displayName.replace(Regex("[\\\\/:*?\"<>|]"), "_")
        val dest = File(romsDir, safeName)
        if (dest.exists() && expectedSize > 0L && dest.length() == expectedSize) {
            return dest.absolutePath
        }
        contentResolver.openInputStream(uri)?.use { input ->
            FileOutputStream(dest).use { output ->
                input.copyTo(output, bufferSize = copyBufferSize)
            }
        }
        return if (dest.exists() && dest.length() > 0L) dest.absolutePath else null
    }

    private fun queryFileMeta(uri: Uri): Pair<String?, Long> {
        var name: String? = null
        var size = -1L
        contentResolver.query(
            uri,
            arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE),
            null,
            null,
            null
        )?.use { cursor ->
            if (cursor.moveToFirst()) {
                val nameIdx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                if (nameIdx >= 0) name = cursor.getString(nameIdx)
                val sizeIdx = cursor.getColumnIndex(OpenableColumns.SIZE)
                if (sizeIdx >= 0 && !cursor.isNull(sizeIdx)) size = cursor.getLong(sizeIdx)
            }
        }
        if (name == null) {
            name = uri.lastPathSegment?.substringAfterLast('/')
        }
        return Pair(name, size)
    }

    companion object {
        private val defaultRomExtensions = setOf(
            "gba", "gb", "gbc", "nes", "fds", "sfc", "smc", "n64", "z64", "v64",
            "nds", "3ds", "cci", "cia", "md", "gen", "smd", "sms", "gg", "chd",
            "cue", "iso", "cso", "pbp", "bin", "a26", "a78", "ngp", "ngc", "pce",
            "nsp", "xci", "nca", "nro", "wua", "wux", "wud", "rpx", "pkg", "sfo",
            "sfb", "self", "elf", "vpk", "zip", "7z"
        )
    }
}
