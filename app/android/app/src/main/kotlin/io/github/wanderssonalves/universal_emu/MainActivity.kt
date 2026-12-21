package io.github.wanderssonalves.universal_emu

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.StatFs
import android.provider.DocumentsContract
import android.provider.OpenableColumns
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import java.util.concurrent.atomic.AtomicBoolean

class MainActivity : FlutterActivity() {
    private val channelName = "universal_emu/android"
    private val importProgressChannelName = "universal_emu/android_import_progress"
    private val reqPickRoms = 41021
    private val reqPickRomFolder = 41022
    private val copyBufferSize = 256 * 1024
    private val minFreeStorageMarginBytes = 200L * 1024L * 1024L

    private var pendingPickResult: MethodChannel.Result? = null
    private var pendingFolderResult: MethodChannel.Result? = null
    private var pendingFolderExtensions: Set<String> = defaultRomExtensions

    private val importCancelled = AtomicBoolean(false)

    @Volatile
    private var importProgressSink: EventChannel.EventSink? = null

    private data class TreeRomEntry(
        val uri: Uri,
        val relativeSubdir: String,
        val displayName: String,
        val size: Long,
    )

    private class ImportCancelledException : Exception("Import cancelled by user")

    private class InsufficientStorageException(message: String) : Exception(message)

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, importProgressChannelName)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    importProgressSink = events
                }

                override fun onCancel(arguments: Any?) {
                    importProgressSink = null
                }
            })

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getAppFilesDir" -> result.success(applicationContext.filesDir.absolutePath)
                    "getNativeLibDir" -> result.success(applicationContext.applicationInfo.nativeLibraryDir)
                    "cancelImport" -> {
                        importCancelled.set(true)
                        result.success(null)
                    }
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
                        @Suppress("DEPRECATION")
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
                        @Suppress("DEPRECATION")
                        startActivityForResult(intent, reqPickRomFolder)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onDestroy() {
        importCancelled.set(true)
        importProgressSink = null
        super.onDestroy()
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        @Suppress("DEPRECATION")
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

        importCancelled.set(false)

        Thread {
            val outPaths = mutableListOf<String>()
            val romsDir = File(applicationContext.filesDir, "UniversalEmu/roms")
            if (!romsDir.exists()) romsDir.mkdirs()

            val total = uris.size
            try {
                for ((index, uri) in uris.withIndex()) {
                    if (importCancelled.get()) {
                        throw ImportCancelledException()
                    }
                    val meta = queryFileMeta(uri)
                    val name = meta.first ?: "rom_${System.currentTimeMillis()}.bin"
                    val expectedSize = meta.second

                    val startPercent = if (total > 0) ((index * 100) / total).coerceIn(0, 100) else 0
                    emitImportProgress(
                        current = index,
                        total = total,
                        fileName = name,
                        percent = startPercent,
                        done = false,
                        cancelled = false,
                        error = null,
                    )

                    val path = copyUriToRomsDir(
                        uri = uri,
                        romsDir = romsDir,
                        relativeSubdir = "",
                        displayName = name,
                        expectedSize = expectedSize,
                        fileIndex = index,
                        totalFiles = total,
                    ) { overallPercent ->
                        emitImportProgress(
                            current = index,
                            total = total,
                            fileName = name,
                            percent = overallPercent,
                            done = false,
                            cancelled = false,
                            error = null,
                        )
                    }
                    if (path != null) {
                        outPaths.add(path)
                    }

                    val completed = index + 1
                    val donePercent = if (total > 0) ((completed * 100) / total).coerceIn(0, 100) else 100
                    emitImportProgress(
                        current = completed,
                        total = total,
                        fileName = name,
                        percent = donePercent,
                        done = false,
                        cancelled = false,
                        error = null,
                    )
                }

                emitImportProgress(
                    current = total,
                    total = total,
                    fileName = "",
                    percent = 100,
                    done = true,
                    cancelled = false,
                    error = null,
                )
                runOnUiThread { callback.success(outPaths) }
            } catch (_: ImportCancelledException) {
                emitImportProgress(
                    current = outPaths.size,
                    total = total,
                    fileName = "",
                    percent = if (total > 0) ((outPaths.size * 100) / total).coerceIn(0, 100) else 0,
                    done = true,
                    cancelled = true,
                    error = null,
                )
                runOnUiThread { callback.success(outPaths) }
            } catch (e: InsufficientStorageException) {
                val msg = e.message ?: "Insufficient storage space to import ROMs."
                emitImportProgress(
                    current = outPaths.size,
                    total = total,
                    fileName = "",
                    percent = if (total > 0) ((outPaths.size * 100) / total).coerceIn(0, 100) else 0,
                    done = true,
                    cancelled = false,
                    error = msg,
                )
                runOnUiThread { callback.error("INSUFFICIENT_STORAGE", msg, null) }
            } catch (e: Exception) {
                val msg = e.message ?: "Failed to import ROM files."
                emitImportProgress(
                    current = outPaths.size,
                    total = total,
                    fileName = "",
                    percent = if (total > 0) ((outPaths.size * 100) / total).coerceIn(0, 100) else 0,
                    done = true,
                    cancelled = false,
                    error = msg,
                )
                runOnUiThread { callback.success(outPaths) }
            }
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

        importCancelled.set(false)

        Thread {
            val outPaths = mutableListOf<String>()
            val romsDir = File(applicationContext.filesDir, "UniversalEmu/roms")
            if (!romsDir.exists()) romsDir.mkdirs()

            var total = 0
            try {
                val rootDocId = DocumentsContract.getTreeDocumentId(treeUri)
                val entries = mutableListOf<TreeRomEntry>()
                collectDocumentTreeEntries(treeUri, rootDocId, "", allowedExts, entries)
                if (importCancelled.get()) {
                    throw ImportCancelledException()
                }

                total = entries.size
                for ((index, entry) in entries.withIndex()) {
                    if (importCancelled.get()) {
                        throw ImportCancelledException()
                    }
                    val displayLabel = if (entry.relativeSubdir.isEmpty()) {
                        entry.displayName
                    } else {
                        "${entry.relativeSubdir}/${entry.displayName}"
                    }
                    val startPercent = if (total > 0) ((index * 100) / total).coerceIn(0, 100) else 0
                    emitImportProgress(
                        current = index,
                        total = total,
                        fileName = displayLabel,
                        percent = startPercent,
                        done = false,
                        cancelled = false,
                        error = null,
                    )

                    val path = copyUriToRomsDir(
                        uri = entry.uri,
                        romsDir = romsDir,
                        relativeSubdir = entry.relativeSubdir,
                        displayName = entry.displayName,
                        expectedSize = entry.size,
                        fileIndex = index,
                        totalFiles = total,
                    ) { overallPercent ->
                        emitImportProgress(
                            current = index,
                            total = total,
                            fileName = displayLabel,
                            percent = overallPercent,
                            done = false,
                            cancelled = false,
                            error = null,
                        )
                    }
                    if (path != null) {
                        outPaths.add(path)
                    }

                    val completed = index + 1
                    val donePercent = if (total > 0) ((completed * 100) / total).coerceIn(0, 100) else 100
                    emitImportProgress(
                        current = completed,
                        total = total,
                        fileName = displayLabel,
                        percent = donePercent,
                        done = false,
                        cancelled = false,
                        error = null,
                    )
                }

                emitImportProgress(
                    current = total,
                    total = total,
                    fileName = "",
                    percent = 100,
                    done = true,
                    cancelled = false,
                    error = null,
                )
                runOnUiThread { callback.success(outPaths) }
            } catch (_: ImportCancelledException) {
                emitImportProgress(
                    current = outPaths.size,
                    total = total,
                    fileName = "",
                    percent = if (total > 0) ((outPaths.size * 100) / total).coerceIn(0, 100) else 0,
                    done = true,
                    cancelled = true,
                    error = null,
                )
                runOnUiThread { callback.success(outPaths) }
            } catch (e: InsufficientStorageException) {
                val msg = e.message ?: "Insufficient storage space to import ROMs."
                emitImportProgress(
                    current = outPaths.size,
                    total = total,
                    fileName = "",
                    percent = if (total > 0) ((outPaths.size * 100) / total).coerceIn(0, 100) else 0,
                    done = true,
                    cancelled = false,
                    error = msg,
                )
                runOnUiThread { callback.error("INSUFFICIENT_STORAGE", msg, null) }
            } catch (e: Exception) {
                val msg = e.message ?: "Failed to import ROM folder."
                emitImportProgress(
                    current = outPaths.size,
                    total = total,
                    fileName = "",
                    percent = if (total > 0) ((outPaths.size * 100) / total).coerceIn(0, 100) else 0,
                    done = true,
                    cancelled = false,
                    error = msg,
                )
                runOnUiThread { callback.success(outPaths) }
            }
        }.start()
    }

    private fun collectDocumentTreeEntries(
        treeUri: Uri,
        parentDocId: String,
        relativeSubdir: String,
        allowedExts: Set<String>,
        outEntries: MutableList<TreeRomEntry>,
    ) {
        if (importCancelled.get()) return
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
                if (importCancelled.get()) return
                val docId = if (idIdx >= 0) cursor.getString(idIdx) else null
                val name = if (nameIdx >= 0) cursor.getString(nameIdx) else null
                val mime = if (mimeIdx >= 0) cursor.getString(mimeIdx) else null
                val size = if (sizeIdx >= 0 && !cursor.isNull(sizeIdx)) cursor.getLong(sizeIdx) else -1L

                if (docId.isNullOrEmpty() || name.isNullOrEmpty()) continue

                if (mime == DocumentsContract.Document.MIME_TYPE_DIR) {
                    val safeDir = sanitizePathSegment(name)
                    val nextSubdir = if (relativeSubdir.isEmpty()) safeDir else "$relativeSubdir/$safeDir"
                    collectDocumentTreeEntries(treeUri, docId, nextSubdir, allowedExts, outEntries)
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

                val docUri = DocumentsContract.buildDocumentUriUsingTree(treeUri, docId)
                outEntries.add(
                    TreeRomEntry(
                        uri = docUri,
                        relativeSubdir = relativeSubdir,
                        displayName = name,
                        size = size,
                    )
                )
            }
        }
    }

    private fun copyUriToRomsDir(
        uri: Uri,
        romsDir: File,
        relativeSubdir: String,
        displayName: String,
        expectedSize: Long,
        fileIndex: Int,
        totalFiles: Int,
        onPercentUpdate: ((Int) -> Unit)? = null,
    ): String? {
        val safeName = sanitizePathSegment(displayName)
        val targetDir = if (relativeSubdir.isEmpty()) {
            romsDir
        } else {
            File(romsDir, relativeSubdir)
        }
        if (!targetDir.exists()) targetDir.mkdirs()

        val dest = File(targetDir, safeName)
        // Skip redundant recopying when destination already exists with identical relative path & size.
        if (dest.exists() && expectedSize > 0L && dest.length() == expectedSize) {
            return dest.absolutePath
        }

        // Verify free disk space (require at least fileSize + 200MB free) before copying.
        if (!hasEnoughStorageFor(expectedSize)) {
            throw InsufficientStorageException(buildInsufficientStorageMessage(expectedSize, displayName))
        }

        val tempDest = File(targetDir, "$safeName.part")
        if (tempDest.exists()) tempDest.delete()

        try {
            val inputStream = contentResolver.openInputStream(uri) ?: return null
            inputStream.use { input ->
                FileOutputStream(tempDest).use { output ->
                    val buffer = ByteArray(copyBufferSize)
                    var bytesCopied = 0L
                    var lastReportedPercent = -1
                    var nextUnknownSizeCheck = 8L * 1024L * 1024L

                    while (true) {
                        if (importCancelled.get()) {
                            throw ImportCancelledException()
                        }
                        val read = input.read(buffer)
                        if (read <= 0) break
                        output.write(buffer, 0, read)
                        bytesCopied += read

                        if (expectedSize <= 0L && bytesCopied >= nextUnknownSizeCheck) {
                            nextUnknownSizeCheck += 8L * 1024L * 1024L
                            if (!hasEnoughStorageFor(0L)) {
                                throw InsufficientStorageException(
                                    buildInsufficientStorageMessage(0L, displayName)
                                )
                            }
                        }

                        if (onPercentUpdate != null && expectedSize > 0L && totalFiles > 0) {
                            val fileFrac = (bytesCopied.toDouble() / expectedSize.toDouble())
                                .coerceIn(0.0, 1.0)
                            val overallPercent =
                                (((fileIndex.toDouble() + fileFrac) / totalFiles.toDouble()) * 100.0)
                                    .toInt()
                                    .coerceIn(0, 100)
                            if (overallPercent != lastReportedPercent) {
                                lastReportedPercent = overallPercent
                                onPercentUpdate(overallPercent)
                            }
                        }
                    }
                    output.flush()
                }
            }

            if (importCancelled.get()) {
                throw ImportCancelledException()
            }

            if (dest.exists()) dest.delete()
            if (!tempDest.renameTo(dest)) {
                tempDest.copyTo(dest, overwrite = true)
                tempDest.delete()
            }
            return if (dest.exists() && dest.length() > 0L) dest.absolutePath else null
        } catch (e: ImportCancelledException) {
            if (tempDest.exists()) tempDest.delete()
            throw e
        } catch (e: InsufficientStorageException) {
            if (tempDest.exists()) tempDest.delete()
            throw e
        } catch (e: IOException) {
            if (tempDest.exists()) tempDest.delete()
            if (!hasEnoughStorageFor(0L)) {
                throw InsufficientStorageException(buildInsufficientStorageMessage(expectedSize, displayName))
            }
            return null
        } catch (_: Exception) {
            if (tempDest.exists()) tempDest.delete()
            return null
        }
    }

    private fun getAvailableStorageBytes(): Long {
        val stat = StatFs(applicationContext.filesDir.absolutePath)
        return stat.availableBytes
    }

    private fun hasEnoughStorageFor(fileSizeBytes: Long): Boolean {
        val safeFileSize = if (fileSizeBytes > 0L) fileSizeBytes else 0L
        val requiredBytes = safeFileSize + minFreeStorageMarginBytes
        return getAvailableStorageBytes() >= requiredBytes
    }

    private fun buildInsufficientStorageMessage(fileSizeBytes: Long, displayName: String): String {
        val availableMb = getAvailableStorageBytes() / (1024L * 1024L)
        val requiredMb = ((if (fileSizeBytes > 0L) fileSizeBytes else 0L) + minFreeStorageMarginBytes) /
            (1024L * 1024L)
        return "Insufficient storage space to import '$displayName': " +
            "${availableMb}MB available, at least ${requiredMb}MB required."
    }

    private fun sanitizePathSegment(segment: String): String {
        val cleaned = segment
            .replace(Regex("[\\\\/:*?\"<>|]"), "_")
            .trim()
        return when {
            cleaned.isEmpty() || cleaned == "." || cleaned == ".." -> "_"
            else -> cleaned
        }
    }

    private fun emitImportProgress(
        current: Int,
        total: Int,
        fileName: String,
        percent: Int,
        done: Boolean,
        cancelled: Boolean,
        error: String?,
    ) {
        if (importProgressSink == null) return
        val payload = hashMapOf<String, Any?>(
            "current" to current,
            "total" to total,
            "fileName" to fileName,
            "percent" to percent.coerceIn(0, 100),
            "done" to done,
            "cancelled" to cancelled,
            "error" to error,
        )
        runOnUiThread {
            importProgressSink?.success(payload)
        }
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
            "cue", "m3u", "iso", "cso", "pbp", "bin", "a26", "a78", "ngp", "ngc",
            "pce", "nsp", "xci", "nca", "nro", "wua", "wux", "wud", "rpx", "pkg",
            "sfo", "sfb", "self", "elf", "vpk", "zip", "7z"
        )
    }
}
