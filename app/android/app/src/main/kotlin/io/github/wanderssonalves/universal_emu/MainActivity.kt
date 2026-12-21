package io.github.wanderssonalves.universal_emu

import android.content.Intent
import android.graphics.Bitmap
import android.net.Uri
import android.os.StatFs
import android.provider.DocumentsContract
import android.provider.OpenableColumns
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import android.view.Surface
import androidx.activity.result.contract.ActivityResultContracts
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import io.flutter.view.TextureRegistry
import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import java.nio.ByteBuffer
import java.security.KeyStore
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.atomic.AtomicBoolean
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

class MainActivity : FlutterFragmentActivity() {
    private val channelName = "universal_emu/android"
    private val importProgressChannelName = "universal_emu/android_import_progress"
    private val videoTextureChannelName = "universal_emu/video_texture"
    private val raKeystoreAlias = "universal_emu_ra_key"
    private val gcmIvLengthBytes = 12
    private val gcmTagLengthBits = 128
    private val copyBufferSize = 256 * 1024
    private val minFreeStorageMarginBytes = 200L * 1024L * 1024L

    private var pendingPickResult: MethodChannel.Result? = null
    private var pendingFolderResult: MethodChannel.Result? = null
    private var pendingFolderExtensions: Set<String> = defaultRomExtensions

    private val importCancelled = AtomicBoolean(false)

    @Volatile
    private var importProgressSink: EventChannel.EventSink? = null

    private data class VideoTextureHandle(
        val entry: TextureRegistry.SurfaceTextureEntry,
        val surface: Surface,
        var bitmap: Bitmap? = null,
        var width: Int = 0,
        var height: Int = 0,
    )

    private val videoTextures = ConcurrentHashMap<Long, VideoTextureHandle>()

    private val openMultipleDocumentsLauncher =
        registerForActivityResult(ActivityResultContracts.OpenMultipleDocuments()) { uris ->
            handlePickRomFilesResult(uris)
        }

    private val openDocumentTreeLauncher =
        registerForActivityResult(ActivityResultContracts.OpenDocumentTree()) { treeUri ->
            handlePickRomFolderResult(treeUri)
        }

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
                        try {
                            openMultipleDocumentsLauncher.launch(arrayOf("*/*"))
                        } catch (e: Exception) {
                            pendingPickResult = null
                            result.error("PICK_ERROR", e.message ?: "Failed to open file picker", null)
                        }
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
                        try {
                            openDocumentTreeLauncher.launch(null)
                        } catch (e: Exception) {
                            pendingFolderResult = null
                            result.error("PICK_ERROR", e.message ?: "Failed to open folder picker", null)
                        }
                    }
                    "protectSecret" -> {
                        val plain = extractStringArg(call.arguments, "plain", "value", "secret", "text", "data")
                        if (plain == null) {
                            result.error("INVALID_ARG", "Missing plaintext argument", null)
                            return@setMethodCallHandler
                        }
                        try {
                            result.success(protectSecretWithKeystore(plain))
                        } catch (e: Exception) {
                            result.error("KEYSTORE_ERROR", e.message ?: "Failed to encrypt secret", null)
                        }
                    }
                    "unprotectSecret" -> {
                        val cipherB64 = extractStringArg(
                            call.arguments,
                            "cipher",
                            "cipherB64",
                            "ciphertext",
                            "value",
                            "secret",
                            "data",
                        )
                        if (cipherB64 == null) {
                            result.error("INVALID_ARG", "Missing ciphertext argument", null)
                            return@setMethodCallHandler
                        }
                        try {
                            result.success(unprotectSecretWithKeystore(cipherB64))
                        } catch (e: Exception) {
                            result.error("KEYSTORE_ERROR", e.message ?: "Failed to decrypt secret", null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, videoTextureChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "createTexture" -> {
                        try {
                            val entry = flutterEngine.renderer.createSurfaceTexture()
                            val surface = Surface(entry.surfaceTexture())
                            val id = entry.id()
                            videoTextures[id] = VideoTextureHandle(entry = entry, surface = surface)
                            result.success(id)
                        } catch (e: Exception) {
                            result.error("TEXTURE_ERROR", e.message ?: "Failed to create surface texture", null)
                        }
                    }
                    "pushFrame" -> {
                        val textureId = call.argument<Number>("textureId")?.toLong()
                        val width = call.argument<Number>("width")?.toInt()
                        val height = call.argument<Number>("height")?.toInt()
                        val rgba = call.argument<ByteArray>("rgba")
                        if (textureId == null || width == null || height == null || rgba == null) {
                            result.error("INVALID_ARG", "Missing pushFrame arguments", null)
                            return@setMethodCallHandler
                        }
                        val ok = pushFrameToTexture(textureId, width, height, rgba)
                        result.success(ok)
                    }
                    "disposeTexture" -> {
                        val textureId = call.argument<Number>("textureId")?.toLong()
                            ?: (call.arguments as? Number)?.toLong()
                        if (textureId != null) {
                            disposeVideoTexture(textureId)
                        }
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onDestroy() {
        importCancelled.set(true)
        importProgressSink = null
        disposeAllVideoTextures()
        super.onDestroy()
    }

    private fun extractStringArg(arguments: Any?, vararg keys: String): String? {
        if (arguments is String) return arguments
        if (arguments is Map<*, *>) {
            for (key in keys) {
                val value = arguments[key]
                if (value is String) return value
            }
        }
        return null
    }

    private fun getOrCreateRaSecretKey(): SecretKey {
        val keyStore = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        if (keyStore.containsAlias(raKeystoreAlias)) {
            val existing = (keyStore.getEntry(raKeystoreAlias, null) as? KeyStore.SecretKeyEntry)?.secretKey
            if (existing != null) return existing
        }
        val keyGenerator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
        val spec = KeyGenParameterSpec.Builder(
            raKeystoreAlias,
            KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT,
        )
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .setKeySize(256)
            .setRandomizedEncryptionRequired(true)
            .build()
        keyGenerator.init(spec)
        return keyGenerator.generateKey()
    }

    private fun protectSecretWithKeystore(plain: String): String {
        val secretKey = getOrCreateRaSecretKey()
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, secretKey)
        val iv = cipher.iv
        if (iv == null || iv.size != gcmIvLengthBytes) {
            throw IllegalStateException("Unexpected GCM IV length: ${iv?.size ?: 0}")
        }
        val encrypted = cipher.doFinal(plain.toByteArray(Charsets.UTF_8))
        val combined = ByteArray(iv.size + encrypted.size)
        System.arraycopy(iv, 0, combined, 0, iv.size)
        System.arraycopy(encrypted, 0, combined, iv.size, encrypted.size)
        return Base64.encodeToString(combined, Base64.NO_WRAP)
    }

    private fun unprotectSecretWithKeystore(cipherB64: String): String {
        val combined = Base64.decode(cipherB64, Base64.DEFAULT)
        if (combined.size <= gcmIvLengthBytes) {
            throw IllegalArgumentException("Ciphertext payload is too short")
        }
        val iv = combined.copyOfRange(0, gcmIvLengthBytes)
        val encrypted = combined.copyOfRange(gcmIvLengthBytes, combined.size)
        val secretKey = getOrCreateRaSecretKey()
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.DECRYPT_MODE, secretKey, GCMParameterSpec(gcmTagLengthBits, iv))
        val plainBytes = cipher.doFinal(encrypted)
        return String(plainBytes, Charsets.UTF_8)
    }

    private fun pushFrameToTexture(
        textureId: Long,
        width: Int,
        height: Int,
        rgba: ByteArray,
    ): Boolean {
        if (width <= 0 || height <= 0) return false
        val requiredBytes = width.toLong() * height.toLong() * 4L
        if (rgba.size.toLong() < requiredBytes || requiredBytes > Int.MAX_VALUE.toLong()) {
            return false
        }
        val handle = videoTextures[textureId] ?: return false
        synchronized(handle) {
            if (!handle.surface.isValid) return false
            if (handle.bitmap == null || handle.width != width || handle.height != height) {
                handle.bitmap?.recycle()
                handle.entry.surfaceTexture().setDefaultBufferSize(width, height)
                handle.bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
                handle.width = width
                handle.height = height
            }
            val bitmap = handle.bitmap ?: return false
            bitmap.copyPixelsFromBuffer(ByteBuffer.wrap(rgba, 0, requiredBytes.toInt()))
            val canvas = try {
                handle.surface.lockCanvas(null)
            } catch (_: Exception) {
                return false
            }
            try {
                canvas.drawBitmap(bitmap, 0f, 0f, null)
            } finally {
                try {
                    handle.surface.unlockCanvasAndPost(canvas)
                } catch (_: Exception) {
                }
            }
            return true
        }
    }

    private fun disposeVideoTexture(textureId: Long) {
        val handle = videoTextures.remove(textureId) ?: return
        synchronized(handle) {
            handle.bitmap?.recycle()
            handle.bitmap = null
            try {
                handle.surface.release()
            } catch (_: Exception) {
            }
            try {
                handle.entry.release()
            } catch (_: Exception) {
            }
        }
    }

    private fun disposeAllVideoTextures() {
        val ids = videoTextures.keys.toList()
        for (id in ids) {
            disposeVideoTexture(id)
        }
    }

    private fun handlePickRomFilesResult(uris: List<Uri>) {
        val callback = pendingPickResult ?: return
        pendingPickResult = null

        if (uris.isEmpty()) {
            callback.success(emptyList<String>())
            return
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

    private fun handlePickRomFolderResult(treeUri: Uri?) {
        val callback = pendingFolderResult ?: return
        val allowedExts = pendingFolderExtensions
        pendingFolderResult = null

        if (treeUri == null) {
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
