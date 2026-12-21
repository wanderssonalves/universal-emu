package io.github.wanderssonalves.universal_emu

import android.graphics.Bitmap
import android.view.Surface
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.view.TextureRegistry
import java.nio.ByteBuffer
import java.util.concurrent.ConcurrentHashMap

/**
 * Manages Flutter [TextureRegistry.SurfaceTextureEntry] instances and RGBA frame uploads for
 * the `universal_emu/video_texture` channel.
 *
 * Each texture handle retains a reusable direct [ByteBuffer] and an `ARGB_8888` [Bitmap],
 * reallocating only when frame dimensions change. Keeping frame upload in Kotlin with reusable
 * buffers eliminates per-frame GC churn while avoiding tight JNI `ANativeWindow` coupling
 * between the native emulator core and Flutter's Android surface lifecycle.
 */
class VideoTextureHandler : MethodChannel.MethodCallHandler {
    private data class VideoTextureHandle(
        val entry: TextureRegistry.SurfaceTextureEntry,
        val surface: Surface,
        var bitmap: Bitmap? = null,
        var pixelBuffer: ByteBuffer? = null,
        var width: Int = 0,
        var height: Int = 0,
    )

    private var textureRegistry: TextureRegistry? = null
    private val videoTextures = ConcurrentHashMap<Long, VideoTextureHandle>()

    fun attach(flutterEngine: FlutterEngine) {
        textureRegistry = flutterEngine.renderer
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL_NAME)
            .setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "createTexture" -> createTexture(result)
            "pushFrame" -> {
                val textureId = call.argument<Number>("textureId")?.toLong()
                val width = call.argument<Number>("width")?.toInt()
                val height = call.argument<Number>("height")?.toInt()
                val rgba = call.argument<ByteArray>("rgba")
                if (textureId == null || width == null || height == null || rgba == null) {
                    result.error("INVALID_ARG", "Missing pushFrame arguments", null)
                    return
                }
                result.success(pushFrame(textureId, width, height, rgba))
            }
            "disposeTexture" -> {
                val textureId = call.argument<Number>("textureId")?.toLong()
                    ?: (call.arguments as? Number)?.toLong()
                if (textureId != null) {
                    disposeTexture(textureId)
                }
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun createTexture(result: MethodChannel.Result) {
        val registry = textureRegistry
        if (registry == null) {
            result.error("TEXTURE_ERROR", "Texture registry is not attached", null)
            return
        }
        try {
            val entry = registry.createSurfaceTexture()
            val surface = Surface(entry.surfaceTexture())
            val id = entry.id()
            videoTextures[id] = VideoTextureHandle(entry = entry, surface = surface)
            result.success(id)
        } catch (e: Exception) {
            result.error("TEXTURE_ERROR", e.message ?: "Failed to create surface texture", null)
        }
    }

    fun pushFrame(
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
        val requiredBytesInt = requiredBytes.toInt()
        val handle = videoTextures[textureId] ?: return false
        synchronized(handle) {
            if (!handle.surface.isValid) return false
            if (handle.bitmap == null ||
                handle.pixelBuffer == null ||
                handle.width != width ||
                handle.height != height
            ) {
                handle.bitmap?.recycle()
                handle.entry.surfaceTexture().setDefaultBufferSize(width, height)
                handle.bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
                handle.pixelBuffer = ByteBuffer.allocateDirect(requiredBytesInt)
                handle.width = width
                handle.height = height
            }
            val bitmap = handle.bitmap ?: return false
            val pixelBuffer = handle.pixelBuffer ?: return false
            pixelBuffer.clear()
            pixelBuffer.put(rgba, 0, requiredBytesInt)
            pixelBuffer.rewind()
            bitmap.copyPixelsFromBuffer(pixelBuffer)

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

    fun disposeTexture(textureId: Long) {
        val handle = videoTextures.remove(textureId) ?: return
        synchronized(handle) {
            handle.bitmap?.recycle()
            handle.bitmap = null
            handle.pixelBuffer = null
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

    fun disposeAll() {
        val ids = videoTextures.keys.toList()
        for (id in ids) {
            disposeTexture(id)
        }
    }

    companion object {
        const val CHANNEL_NAME = "universal_emu/video_texture"
    }
}
