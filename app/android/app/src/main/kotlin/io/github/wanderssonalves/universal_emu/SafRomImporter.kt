package io.github.wanderssonalves.universal_emu

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.StatFs
import android.provider.DocumentsContract
import android.provider.OpenableColumns
import androidx.activity.result.ActivityResultLauncher
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import java.util.concurrent.atomic.AtomicBoolean

class SafRomImporter(
    private val activity: Activity,
    private val openMultipleDocumentsLauncher: ActivityResultLauncher<Array<String>>,
    private val openDocumentTreeLauncher: ActivityResultLauncher<Uri?>,
    private val createDocumentLauncher: ActivityResultLauncher<String>,
) {
    private val copyBufferSize = 256 * 1024
    private val minFreeStorageMarginBytes = 200L * 1024L * 1024L

    private enum class PickMode { ROMS, BIOS, SINGLE_FILE }

    private var pendingPickResult: MethodChannel.Result? = null
    private var pendingPickMode: PickMode = PickMode.ROMS
    private var pendingFolderResult: MethodChannel.Result? = null
    private var pendingFolderExtensions: Set<String> = defaultRomExtensions
    private var pendingExportResult: MethodChannel.Result? = null
    private var pendingExportSourcePath: String? = null

    private val importCancelled = AtomicBoolean(false)

    @Volatile
    private var importProgressSink: EventChannel.EventSink? = null

    val progressStreamHandler: EventChannel.StreamHandler = object : EventChannel.StreamHandler {
        override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
            importProgressSink = events
        }

        override fun onCancel(arguments: Any?) {
            importProgressSink = null
        }
    }

    private data class TreeRomEntry(
        val uri: Uri,
        val relativeSubdir: String,
        val displayName: String,
        val size: Long,
    )

    private class ImportCancelledException : Exception("Import cancelled by user")

    private class InsufficientStorageException(message: String) : Exception(message)

    fun cancelImport() {
        importCancelled.set(true)
    }

    fun dispose() {
        importCancelled.set(true)
        importProgressSink = null
    }

    fun pickRomFiles(result: MethodChannel.Result) {
        if (pendingPickResult != null) {
            result.success(emptyList<String>())
            return
        }
        pendingPickMode = PickMode.ROMS
        pendingPickResult = result
        try {
            openMultipleDocumentsLauncher.launch(arrayOf("*/*"))
        } catch (e: Exception) {
            pendingPickResult = null
            result.error("PICK_ERROR", e.message ?: "Failed to open file picker", null)
        }
    }

    fun pickBiosFiles(result: MethodChannel.Result) {
        if (pendingPickResult != null) {
            result.success(emptyList<String>())
            return
        }
        pendingPickMode = PickMode.BIOS
        pendingPickResult = result
        try {
            openMultipleDocumentsLauncher.launch(arrayOf("*/*"))
        } catch (e: Exception) {
            pendingPickResult = null
            result.error("PICK_ERROR", e.message ?: "Failed to open BIOS picker", null)
        }
    }

    fun pickSingleFile(result: MethodChannel.Result) {
        if (pendingPickResult != null) {
            result.success(null)
            return
        }
        pendingPickMode = PickMode.SINGLE_FILE
        pendingPickResult = result
        try {
            openMultipleDocumentsLauncher.launch(arrayOf("*/*"))
        } catch (e: Exception) {
            pendingPickResult = null
            result.error("PICK_ERROR", e.message ?: "Failed to open file picker", null)
        }
    }

    fun exportFileToUser(sourcePath: String?, suggestedName: String?, result: MethodChannel.Result) {
        if (sourcePath.isNullOrBlank()) {
            result.error("INVALID_ARG", "Missing sourcePath", null)
            return
        }
        val srcFile = File(sourcePath)
        if (!srcFile.exists() || !srcFile.isFile) {
            result.error("NOT_FOUND", "Source file does not exist: $sourcePath", null)
            return
        }
        if (pendingExportResult != null) {
            result.success(null)
            return
        }
        pendingExportSourcePath = sourcePath
        pendingExportResult = result
        val safeSuggested = sanitizePathSegment(
            if (!suggestedName.isNullOrBlank()) suggestedName else srcFile.name,
        )
        try {
            createDocumentLauncher.launch(safeSuggested)
        } catch (e: Exception) {
            pendingExportSourcePath = null
            pendingExportResult = null
            result.error("EXPORT_ERROR", e.message ?: "Failed to open save dialog", null)
        }
    }

    fun handleCreateDocumentResult(destUri: Uri?) {
        val callback = pendingExportResult ?: return
        val srcPath = pendingExportSourcePath
        pendingExportResult = null
        pendingExportSourcePath = null

        if (destUri == null || srcPath.isNullOrBlank()) {
            callback.success(null)
            return
        }

        Thread {
            try {
                val srcFile = File(srcPath)
                srcFile.inputStream().use { input ->
                    val outStream = activity.contentResolver.openOutputStream(destUri, "wt")
                        ?: activity.contentResolver.openOutputStream(destUri)
                        ?: throw IOException("Unable to open destination URI for writing")
                    outStream.use { output ->
                        val buffer = ByteArray(copyBufferSize)
                        while (true) {
                            val read = input.read(buffer)
                            if (read <= 0) break
                            output.write(buffer, 0, read)
                        }
                        output.flush()
                    }
                }
                val label = queryFileMeta(destUri).first ?: srcFile.name
                activity.runOnUiThread { callback.success(label) }
            } catch (e: Exception) {
                activity.runOnUiThread {
                    callback.error("EXPORT_WRITE_ERROR", e.message ?: "Failed to export file", null)
                }
            }
        }.start()
    }

    fun pickRomFolder(rawExts: List<String>?, result: MethodChannel.Result) {
        if (pendingFolderResult != null) {
            result.success(emptyList<String>())
            return
        }
        pendingFolderExtensions = if (!rawExts.isNullOrEmpty()) {
            rawExts.map { it.trim().lowercase().removePrefix(".") }
                .filter { it.isNotEmpty() }
                .toSet()
        } else {
            defaultRomExtensions
        }
        pendingFolderResult = result
        try {
            openDocumentTreeLauncher.launch(null)
        } catch (e: Exception) {
            pendingFolderResult = null
            result.error("PICK_ERROR", e.message ?: "Failed to open folder picker", null)
        }
    }

    fun handlePickRomFilesResult(uris: List<Uri>) {
        val callback = pendingPickResult ?: return
        val mode = pendingPickMode
        pendingPickResult = null
        pendingPickMode = PickMode.ROMS

        if (uris.isEmpty()) {
            if (mode == PickMode.SINGLE_FILE) {
                callback.success(null)
            } else {
                callback.success(emptyList<String>())
            }
            return
        }

        if (mode == PickMode.BIOS) {
            handlePickBiosFilesResult(uris, callback)
            return
        }

        if (mode == PickMode.SINGLE_FILE) {
            handlePickSingleFileResult(uris.first(), callback)
            return
        }

        importCancelled.set(false)

        Thread {
            val outPaths = mutableListOf<String>()
            val romsDir = File(activity.applicationContext.filesDir, "UniversalEmu/roms")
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
                activity.runOnUiThread { callback.success(outPaths) }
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
                activity.runOnUiThread { callback.success(outPaths) }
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
                activity.runOnUiThread { callback.error("INSUFFICIENT_STORAGE", msg, null) }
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
                activity.runOnUiThread { callback.success(outPaths) }
            }
        }.start()
    }

    fun handlePickRomFolderResult(treeUri: Uri?) {
        val callback = pendingFolderResult ?: return
        val allowedExts = pendingFolderExtensions
        pendingFolderResult = null

        if (treeUri == null) {
            callback.success(emptyList<String>())
            return
        }

        try {
            activity.contentResolver.takePersistableUriPermission(
                treeUri,
                Intent.FLAG_GRANT_READ_URI_PERMISSION,
            )
        } catch (_: Exception) {
        }

        importCancelled.set(false)

        Thread {
            val outPaths = mutableListOf<String>()
            val romsDir = File(activity.applicationContext.filesDir, "UniversalEmu/roms")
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
                activity.runOnUiThread { callback.success(outPaths) }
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
                activity.runOnUiThread { callback.success(outPaths) }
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
                activity.runOnUiThread { callback.error("INSUFFICIENT_STORAGE", msg, null) }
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
                activity.runOnUiThread { callback.success(outPaths) }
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
            DocumentsContract.Document.COLUMN_SIZE,
        )
        activity.contentResolver.query(childrenUri, projection, null, null, null)?.use { cursor ->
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
            val inputStream = activity.contentResolver.openInputStream(uri) ?: return null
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
        } catch (_: IOException) {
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
        val stat = StatFs(activity.applicationContext.filesDir.absolutePath)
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

    private fun handlePickBiosFilesResult(
        uris: List<Uri>,
        callback: MethodChannel.Result,
    ) {
        Thread {
            val outPaths = mutableListOf<String>()
            val stagingDir = File(activity.applicationContext.filesDir, "UniversalEmu/bios_staging")
            if (!stagingDir.exists()) stagingDir.mkdirs()

            try {
                for (uri in uris) {
                    val meta = queryFileMeta(uri)
                    val rawName = meta.first ?: "bios_${System.currentTimeMillis()}.bin"
                    val safeName = sanitizePathSegment(rawName)
                    val destFile = File(stagingDir, safeName)
                    activity.contentResolver.openInputStream(uri)?.use { input ->
                        FileOutputStream(destFile).use { output ->
                            val buffer = ByteArray(copyBufferSize)
                            while (true) {
                                val read = input.read(buffer)
                                if (read <= 0) break
                                output.write(buffer, 0, read)
                            }
                            output.flush()
                        }
                    }
                    if (destFile.exists() && destFile.length() > 0L) {
                        outPaths.add(destFile.absolutePath)
                    }
                }
                activity.runOnUiThread { callback.success(outPaths) }
            } catch (e: Exception) {
                activity.runOnUiThread {
                    callback.error("BIOS_PICK_ERROR", e.message ?: "Failed to import BIOS files", null)
                }
            }
        }.start()
    }

    private fun handlePickSingleFileResult(
        uri: Uri,
        callback: MethodChannel.Result,
    ) {
        Thread {
            val stagingDir = File(activity.applicationContext.cacheDir, "UniversalEmu/import_staging")
            if (!stagingDir.exists()) stagingDir.mkdirs()

            try {
                val meta = queryFileMeta(uri)
                val rawName = meta.first ?: "import_${System.currentTimeMillis()}.bin"
                val safeName = sanitizePathSegment(rawName)
                val destFile = File(stagingDir, safeName)
                activity.contentResolver.openInputStream(uri)?.use { input ->
                    FileOutputStream(destFile).use { output ->
                        val buffer = ByteArray(copyBufferSize)
                        while (true) {
                            val read = input.read(buffer)
                            if (read <= 0) break
                            output.write(buffer, 0, read)
                        }
                        output.flush()
                    }
                }
                val path = if (destFile.exists() && destFile.length() > 0L) destFile.absolutePath else null
                activity.runOnUiThread { callback.success(path) }
            } catch (e: Exception) {
                activity.runOnUiThread {
                    callback.error("SINGLE_PICK_ERROR", e.message ?: "Failed to import selected file", null)
                }
            }
        }.start()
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
        activity.runOnUiThread {
            importProgressSink?.success(payload)
        }
    }

    private fun queryFileMeta(uri: Uri): Pair<String?, Long> {
        var name: String? = null
        var size = -1L
        activity.contentResolver.query(
            uri,
            arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE),
            null,
            null,
            null,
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
        const val IMPORT_PROGRESS_CHANNEL = "universal_emu/android_import_progress"

        private val defaultRomExtensions = setOf(
            "gba", "gb", "gbc", "nes", "fds", "sfc", "smc", "n64", "z64", "v64",
            "nds", "3ds", "cci", "cia", "md", "gen", "smd", "sms", "gg", "chd",
            "cue", "m3u", "iso", "cso", "pbp", "bin", "a26", "a78", "ngp", "ngc",
            "pce", "nsp", "xci", "nca", "nro", "wua", "wux", "wud", "rpx", "pkg",
            "sfo", "sfb", "self", "elf", "vpk", "zip", "7z",
        )
    }
}
