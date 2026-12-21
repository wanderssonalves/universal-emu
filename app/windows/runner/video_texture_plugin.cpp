#include "video_texture_plugin.h"

#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>

#include <flutter/standard_method_codec.h>

#include <cstring>
#include <limits>
#include <optional>
#include <string>
#include <utility>

namespace {

std::optional<int64_t> TryGetInt64(const flutter::EncodableValue& value) {
  if (const auto* v32 = std::get_if<int32_t>(&value)) {
    return static_cast<int64_t>(*v32);
  }
  if (const auto* v64 = std::get_if<int64_t>(&value)) {
    return *v64;
  }
  return std::nullopt;
}

std::optional<int64_t> TryGetMapInt64(const flutter::EncodableMap& map,
                                      const char* key) {
  auto it = map.find(flutter::EncodableValue(key));
  if (it == map.end()) {
    return std::nullopt;
  }
  return TryGetInt64(it->second);
}

}  // namespace

VideoTexturePlugin::VideoTexturePlugin(
    flutter::BinaryMessenger* messenger,
    flutter::TextureRegistrar* texture_registrar)
    : texture_registrar_(texture_registrar) {
  channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      messenger, "universal_emu/video_texture",
      &flutter::StandardMethodCodec::GetInstance());

  channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) { HandleMethodCall(call, std::move(result)); });
}

VideoTexturePlugin::~VideoTexturePlugin() {
  if (channel_) {
    channel_->SetMethodCallHandler(nullptr);
    channel_.reset();
  }

  std::unordered_map<int64_t, std::shared_ptr<TextureEntry>> to_dispose;
  {
    std::lock_guard<std::mutex> lock(entries_mutex_);
    to_dispose.swap(entries_);
  }

  if (texture_registrar_) {
    for (auto& kv : to_dispose) {
      int64_t id = kv.first;
      auto entry = std::move(kv.second);
      texture_registrar_->UnregisterTexture(
          id, [entry = std::move(entry)]() mutable { entry.reset(); });
    }
  }

  if (owns_bridge_module_ && bridge_module_) {
    FreeLibrary(static_cast<HMODULE>(bridge_module_));
    bridge_module_ = nullptr;
    owns_bridge_module_ = false;
  }
  emu_copy_frame_ = nullptr;
}

VideoTexturePlugin::EmuCopyFrameFn VideoTexturePlugin::ResolveEmuCopyFrame() {
  if (emu_copy_frame_) {
    return emu_copy_frame_;
  }

  HMODULE module = GetModuleHandleW(L"bridge.dll");
  bool loaded_here = false;
  if (!module) {
    module = LoadLibraryW(L"bridge.dll");
    loaded_here = (module != nullptr);
  }
  if (!module) {
    return nullptr;
  }

  auto fn = reinterpret_cast<EmuCopyFrameFn>(
      GetProcAddress(module, "emu_copy_frame"));
  if (!fn) {
    if (loaded_here) {
      FreeLibrary(module);
    }
    return nullptr;
  }

  bridge_module_ = module;
  owns_bridge_module_ = loaded_here;
  emu_copy_frame_ = fn;
  return emu_copy_frame_;
}

void VideoTexturePlugin::HandleMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  if (call.method_name() == "createTexture") {
    HandleCreateTexture(std::move(result));
  } else if (call.method_name() == "pushFrame") {
    HandlePushFrame(call.arguments(), std::move(result));
  } else if (call.method_name() == "pullFromBridge") {
    HandlePullFromBridge(call.arguments(), std::move(result));
  } else if (call.method_name() == "disposeTexture") {
    HandleDisposeTexture(call.arguments(), std::move(result));
  } else {
    result->NotImplemented();
  }
}

const FlutterDesktopPixelBuffer* VideoTexturePlugin::CopyPixelBufferForEntry(
    TextureEntry* entry) {
  if (!entry) {
    return nullptr;
  }

  entry->mutex.lock();
  if (entry->has_new_frame) {
    entry->front_buffer.swap(entry->back_buffer);
    entry->front_width = entry->back_width;
    entry->front_height = entry->back_height;
    entry->has_new_frame = false;
  }

  if (entry->front_buffer.empty() || entry->front_width == 0 ||
      entry->front_height == 0) {
    entry->mutex.unlock();
    return nullptr;
  }

  entry->pixel_buffer.buffer = entry->front_buffer.data();
  entry->pixel_buffer.width = entry->front_width;
  entry->pixel_buffer.height = entry->front_height;
  entry->pixel_buffer.release_context = &entry->mutex;
  entry->pixel_buffer.release_callback = [](void* context) {
    if (context) {
      static_cast<std::mutex*>(context)->unlock();
    }
  };
  return &entry->pixel_buffer;
}

void VideoTexturePlugin::HandleCreateTexture(
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  if (!texture_registrar_) {
    result->Error("UNAVAILABLE", "TextureRegistrar is not available");
    return;
  }

  auto entry = std::make_shared<TextureEntry>();
  TextureEntry* raw_entry = entry.get();
  entry->texture_variant = std::make_unique<flutter::TextureVariant>(
      flutter::PixelBufferTexture(
          [raw_entry](size_t /*width*/,
                      size_t /*height*/) -> const FlutterDesktopPixelBuffer* {
            return CopyPixelBufferForEntry(raw_entry);
          }));

  int64_t texture_id =
      texture_registrar_->RegisterTexture(entry->texture_variant.get());
  if (texture_id < 0) {
    result->Error("REGISTER_FAILED", "Failed to register external texture");
    return;
  }

  entry->texture_id = texture_id;
  {
    std::lock_guard<std::mutex> lock(entries_mutex_);
    entries_.emplace(texture_id, std::move(entry));
  }

  result->Success(flutter::EncodableValue(texture_id));
}

void VideoTexturePlugin::HandlePushFrame(
    const flutter::EncodableValue* arguments,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  if (!arguments) {
    result->Error("INVALID_ARGS", "Missing pushFrame arguments");
    return;
  }

  const auto* map = std::get_if<flutter::EncodableMap>(arguments);
  if (!map) {
    result->Error("INVALID_ARGS", "pushFrame expects a map");
    return;
  }

  auto texture_id = TryGetMapInt64(*map, "textureId");
  auto width = TryGetMapInt64(*map, "width");
  auto height = TryGetMapInt64(*map, "height");
  auto rgba_it = map->find(flutter::EncodableValue("rgba"));

  if (!texture_id || !width || !height || rgba_it == map->end()) {
    result->Error("INVALID_ARGS",
                  "pushFrame requires textureId, width, height, and rgba");
    return;
  }

  if (*width <= 0 || *height <= 0) {
    result->Error("INVALID_ARGS", "width and height must be positive");
    return;
  }

  const auto* rgba = std::get_if<std::vector<uint8_t>>(&rgba_it->second);
  if (!rgba) {
    result->Error("INVALID_ARGS", "rgba must be a Uint8List");
    return;
  }

  const size_t w = static_cast<size_t>(*width);
  const size_t h = static_cast<size_t>(*height);
  if (w > (std::numeric_limits<size_t>::max() / 4) / h) {
    result->Error("INVALID_ARGS", "Frame dimensions overflow");
    return;
  }
  const size_t expected_bytes = w * h * 4;
  if (rgba->size() < expected_bytes) {
    result->Error("INVALID_ARGS", "rgba buffer smaller than width*height*4");
    return;
  }

  std::shared_ptr<TextureEntry> entry;
  {
    std::lock_guard<std::mutex> lock(entries_mutex_);
    auto it = entries_.find(*texture_id);
    if (it != entries_.end()) {
      entry = it->second;
    }
  }

  if (!entry) {
    result->Success(flutter::EncodableValue(false));
    return;
  }

  {
    std::lock_guard<std::mutex> lock(entry->mutex);
    if (entry->back_buffer.size() != expected_bytes) {
      entry->back_buffer.resize(expected_bytes);
    }
    std::memcpy(entry->back_buffer.data(), rgba->data(), expected_bytes);
    entry->back_width = w;
    entry->back_height = h;
    entry->has_new_frame = true;
  }

  bool marked = texture_registrar_ &&
                texture_registrar_->MarkTextureFrameAvailable(*texture_id);
  result->Success(flutter::EncodableValue(marked));
}

void VideoTexturePlugin::HandlePullFromBridge(
    const flutter::EncodableValue* arguments,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  if (!arguments) {
    result->Error("INVALID_ARGS", "Missing pullFromBridge arguments");
    return;
  }

  const auto* map = std::get_if<flutter::EncodableMap>(arguments);
  if (!map) {
    result->Error("INVALID_ARGS", "pullFromBridge expects a map");
    return;
  }

  auto texture_id = TryGetMapInt64(*map, "textureId");
  auto last_frame_id = TryGetMapInt64(*map, "lastFrameId");
  if (!texture_id || !last_frame_id || *last_frame_id < 0) {
    result->Error("INVALID_ARGS",
                  "pullFromBridge requires textureId and non-negative lastFrameId");
    return;
  }

  std::shared_ptr<TextureEntry> entry;
  {
    std::lock_guard<std::mutex> lock(entries_mutex_);
    auto it = entries_.find(*texture_id);
    if (it != entries_.end()) {
      entry = it->second;
    }
  }

  if (!entry) {
    flutter::EncodableMap response;
    response[flutter::EncodableValue("updated")] = flutter::EncodableValue(false);
    result->Success(flutter::EncodableValue(response));
    return;
  }

  EmuCopyFrameFn copy_frame = ResolveEmuCopyFrame();
  if (!copy_frame) {
    result->Error("BRIDGE_UNAVAILABLE",
                  "emu_copy_frame is not available in bridge.dll");
    return;
  }

  constexpr size_t kInitialBackBufferBytes = 640 * 480 * 4;
  constexpr size_t kMaxBackBufferBytes = 4096 * 4096 * 4;

  uint64_t new_frame_id = 0;
  uint32_t out_width = 0;
  uint32_t out_height = 0;
  {
    std::lock_guard<std::mutex> lock(entry->mutex);
    if (entry->back_buffer.empty()) {
      entry->back_buffer.resize(kInitialBackBufferBytes);
    }

    new_frame_id = copy_frame(
        static_cast<uint64_t>(*last_frame_id),
        entry->back_buffer.data(),
        entry->back_buffer.size(),
        &out_width,
        &out_height);

    if (new_frame_id == 0 && out_width > 0 && out_height > 0) {
      const size_t w = static_cast<size_t>(out_width);
      const size_t h = static_cast<size_t>(out_height);
      if (w <= ((std::numeric_limits<size_t>::max)() / 4) / h) {
        const size_t required_bytes = w * h * 4;
        if (required_bytes > entry->back_buffer.size() &&
            required_bytes <= kMaxBackBufferBytes) {
          entry->back_buffer.resize(required_bytes);
          out_width = 0;
          out_height = 0;
          new_frame_id = copy_frame(
              static_cast<uint64_t>(*last_frame_id),
              entry->back_buffer.data(),
              entry->back_buffer.size(),
              &out_width,
              &out_height);
        }
      }
    }

    if (new_frame_id != 0 && out_width > 0 && out_height > 0) {
      entry->back_width = static_cast<size_t>(out_width);
      entry->back_height = static_cast<size_t>(out_height);
      entry->has_new_frame = true;
    }
  }

  if (new_frame_id == 0 || out_width == 0 || out_height == 0) {
    flutter::EncodableMap response;
    response[flutter::EncodableValue("updated")] = flutter::EncodableValue(false);
    result->Success(flutter::EncodableValue(response));
    return;
  }

  if (texture_registrar_) {
    texture_registrar_->MarkTextureFrameAvailable(*texture_id);
  }

  flutter::EncodableMap response;
  response[flutter::EncodableValue("updated")] = flutter::EncodableValue(true);
  response[flutter::EncodableValue("frameId")] =
      flutter::EncodableValue(static_cast<int64_t>(new_frame_id));
  response[flutter::EncodableValue("width")] =
      flutter::EncodableValue(static_cast<int32_t>(out_width));
  response[flutter::EncodableValue("height")] =
      flutter::EncodableValue(static_cast<int32_t>(out_height));
  response[flutter::EncodableValue("bottomLeft")] =
      flutter::EncodableValue(false);
  result->Success(flutter::EncodableValue(response));
}

void VideoTexturePlugin::HandleDisposeTexture(
    const flutter::EncodableValue* arguments,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  if (!arguments) {
    result->Error("INVALID_ARGS", "Missing disposeTexture arguments");
    return;
  }

  std::optional<int64_t> texture_id = TryGetInt64(*arguments);
  if (!texture_id) {
    if (const auto* map = std::get_if<flutter::EncodableMap>(arguments)) {
      texture_id = TryGetMapInt64(*map, "textureId");
    }
  }

  if (!texture_id) {
    result->Error("INVALID_ARGS", "disposeTexture requires textureId");
    return;
  }

  bool disposed = DisposeTextureById(*texture_id);
  result->Success(flutter::EncodableValue(disposed));
}

bool VideoTexturePlugin::DisposeTextureById(int64_t texture_id) {
  std::shared_ptr<TextureEntry> entry;
  {
    std::lock_guard<std::mutex> lock(entries_mutex_);
    auto it = entries_.find(texture_id);
    if (it == entries_.end()) {
      return false;
    }
    entry = std::move(it->second);
    entries_.erase(it);
  }

  if (texture_registrar_ && entry) {
    // Keep |entry| alive until the raster thread finishes unregistering.
    texture_registrar_->UnregisterTexture(
        texture_id, [entry = std::move(entry)]() mutable { entry.reset(); });
  }
  return true;
}
