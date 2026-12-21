#ifndef RUNNER_VIDEO_TEXTURE_PLUGIN_H_
#define RUNNER_VIDEO_TEXTURE_PLUGIN_H_

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <flutter/texture_registrar.h>

#include <cstdint>
#include <memory>
#include <mutex>
#include <unordered_map>
#include <vector>

// Thread-safe double-buffered external pixel-buffer texture plugin for Windows.
// Exposes MethodChannel("universal_emu/video_texture") with:
//   - createTexture() -> int64_t textureId
//   - pushFrame({textureId, width, height, rgba: Uint8List}) -> bool
//   - pullFromBridge({textureId, lastFrameId}) -> {updated, frameId?, width?, height?, bottomLeft?}
//   - disposeTexture({textureId} | int64_t) -> bool
class VideoTexturePlugin {
 public:
  VideoTexturePlugin(flutter::BinaryMessenger* messenger,
                     flutter::TextureRegistrar* texture_registrar);
  ~VideoTexturePlugin();

  VideoTexturePlugin(const VideoTexturePlugin&) = delete;
  VideoTexturePlugin& operator=(const VideoTexturePlugin&) = delete;

 private:
  struct TextureEntry {
    int64_t texture_id = -1;
    std::unique_ptr<flutter::TextureVariant> texture_variant;

    // Protects double buffers and pixel_buffer descriptor between platform
    // thread (pushFrame) and Flutter raster thread (CopyPixelBuffer).
    std::mutex mutex;
    std::vector<uint8_t> front_buffer;
    std::vector<uint8_t> back_buffer;
    size_t front_width = 0;
    size_t front_height = 0;
    size_t back_width = 0;
    size_t back_height = 0;
    bool has_new_frame = false;
    FlutterDesktopPixelBuffer pixel_buffer{};
  };

  using EmuCopyFrameFn = uint64_t (*)(uint64_t last_frame_id,
                                      uint8_t* out_buf,
                                      size_t out_cap,
                                      uint32_t* out_width,
                                      uint32_t* out_height);

  void HandleMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  void HandleCreateTexture(
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);
  void HandlePushFrame(
      const flutter::EncodableValue* arguments,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);
  void HandlePullFromBridge(
      const flutter::EncodableValue* arguments,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);
  void HandleDisposeTexture(
      const flutter::EncodableValue* arguments,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  EmuCopyFrameFn ResolveEmuCopyFrame();
  bool DisposeTextureById(int64_t texture_id);

  static const FlutterDesktopPixelBuffer* CopyPixelBufferForEntry(
      TextureEntry* entry);

  flutter::TextureRegistrar* texture_registrar_ = nullptr;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;

  void* bridge_module_ = nullptr;
  bool owns_bridge_module_ = false;
  EmuCopyFrameFn emu_copy_frame_ = nullptr;

  std::mutex entries_mutex_;
  std::unordered_map<int64_t, std::shared_ptr<TextureEntry>> entries_;
};

#endif  // RUNNER_VIDEO_TEXTURE_PLUGIN_H_
