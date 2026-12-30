part of 'native_bridge_io.dart';

const int _kInitialFrameBufCap = 1024 * 1024 * 4;
const int _kMaxFrameBufCap = 4096 * 4096 * 4;
const int _kStartErrorBufCap = 4096;
const int _kInputDevicesBufCap = 4096;
const int _kPlayerAssignmentsBufCap = 4096;
const int _kStateExMsgCap = 512;
const int _kCoverPathBufCap = 2048;
const int _kRaLargeBufCap = 512 * 1024;
const int _kRaEventsBufCap = 64 * 1024;
const int _kRaUserInfoBufCap = 32 * 1024;
const int _kSwitchFwVersionBufCap = 256;
const int _kSwitchFwInstallBufCap = 512;
const int _kSecretBufCap = 16 * 1024;
const int _kCoreOptionsBufCap = 256 * 1024;
const int _kRecentLogsBufCap = 256 * 1024;

typedef _EmuSetSwitchModeNative = Void Function(Int32, Uint32);
typedef _EmuSetSwitchModeDart = void Function(int, int);
typedef _EmuTriggerShakeNative = Void Function(Int32, Int32);
typedef _EmuTriggerShakeDart = void Function(int, int);
typedef _EmuSetPointerNative = Void Function(Int32, Int16, Int16);
typedef _EmuSetPointerDart = void Function(int, int, int);
typedef _EmuSetHwAccelNative = Void Function(Int32);
typedef _EmuSetHwAccelDart = void Function(int);
typedef _EmuListInputDevicesNative = Int32 Function(Pointer<Uint8>, Size);
typedef _EmuListInputDevicesDart = int Function(Pointer<Uint8>, int);
typedef _EmuPollPortGamepadNative = Uint32 Function(Uint32);
typedef _EmuPollPortGamepadDart = int Function(int);
typedef _EmuPollPortSticksNative = Int32 Function(Uint32, Pointer<Float>);
typedef _EmuPollPortSticksDart = int Function(int, Pointer<Float>);
typedef _EmuPollStandaloneSessionNative = Int32 Function(Pointer<Uint32>);
typedef _EmuPollStandaloneSessionDart = int Function(Pointer<Uint32>);
typedef _EmuGetPlayerAssignmentsNative = Int32 Function(Pointer<Uint8>, Size);
typedef _EmuGetPlayerAssignmentsDart = int Function(Pointer<Uint8>, int);
typedef _EmuSetPlayerAssignmentNative = Int32 Function(Uint32, Pointer<Utf8>);
typedef _EmuSetPlayerAssignmentDart = int Function(int, Pointer<Utf8>);
typedef _EmuSetCoreResolutionNative = Int32 Function(Pointer<Utf8>, Uint32);
typedef _EmuSetCoreResolutionDart = int Function(Pointer<Utf8>, int);
typedef _EmuSetU32IntNative = Int32 Function(Uint32);
typedef _EmuSetU32IntDart = int Function(int);
typedef _EmuGetPerfCountersNative = Int32 Function(
  Pointer<Uint64>,
  Pointer<Uint64>,
  Pointer<Uint64>,
  Pointer<Uint32>,
);
typedef _EmuGetPerfCountersDart = int Function(
  Pointer<Uint64>,
  Pointer<Uint64>,
  Pointer<Uint64>,
  Pointer<Uint32>,
);

typedef _EmuStartNative = Int32 Function(
  Pointer<Utf8> corePath,
  Pointer<Utf8> romPath,
  Pointer<Utf8> systemDir,
  Pointer<Utf8> saveDir,
);
typedef _EmuStartDart = int Function(
  Pointer<Utf8> corePath,
  Pointer<Utf8> romPath,
  Pointer<Utf8> systemDir,
  Pointer<Utf8> saveDir,
);
typedef _EmuStartWithErrorNative = Int32 Function(
  Pointer<Utf8>,
  Pointer<Utf8>,
  Pointer<Utf8>,
  Pointer<Utf8>,
  Pointer<Uint8>,
  Size,
);
typedef _EmuStartWithErrorDart = int Function(
  Pointer<Utf8>,
  Pointer<Utf8>,
  Pointer<Utf8>,
  Pointer<Utf8>,
  Pointer<Uint8>,
  int,
);

typedef _EmuVoidNative = Void Function();
typedef _EmuVoidDart = void Function();

typedef _EmuSendInputNative = Void Function(Uint32 port, Uint16 bitmask);
typedef _EmuSendInputDart = void Function(int port, int bitmask);

typedef _EmuSendAnalogNative = Int32 Function(
  Uint32 port,
  Float lx,
  Float ly,
  Float rx,
  Float ry,
);
typedef _EmuSendAnalogDart = int Function(
  int port,
  double lx,
  double ly,
  double rx,
  double ry,
);

typedef _EmuPollRumbleNative = Int32 Function(
  Uint32 port,
  Pointer<Uint16> outStrong,
  Pointer<Uint16> outWeak,
);
typedef _EmuPollRumbleDart = int Function(
  int port,
  Pointer<Uint16> outStrong,
  Pointer<Uint16> outWeak,
);

typedef _EmuSetFloatNative = Void Function(Float value);
typedef _EmuSetFloatDart = void Function(double value);

typedef _EmuSwapDiscNative = Void Function(Uint32 discIndex);
typedef _EmuSwapDiscDart = void Function(int discIndex);

typedef _EmuPathVoidNative = Void Function(Pointer<Utf8> path);
typedef _EmuPathVoidDart = void Function(Pointer<Utf8> path);

typedef _EmuIntVoidNative = Int32 Function();
typedef _EmuIntVoidDart = int Function();

typedef _EmuU64VoidNative = Uint64 Function();
typedef _EmuU64VoidDart = int Function();

typedef _EmuStateExNative = Int32 Function(
  Pointer<Utf8> path,
  Uint64 expectedSessionId,
  Uint32 timeoutMs,
  Pointer<Uint64> outOpId,
  Pointer<Uint8> outMsg,
  Size outMsgCap,
);
typedef _EmuStateExDart = int Function(
  Pointer<Utf8> path,
  int expectedSessionId,
  int timeoutMs,
  Pointer<Uint64> outOpId,
  Pointer<Uint8> outMsg,
  int outMsgCap,
);

typedef _EmuCopyFrameNative = Uint64 Function(
  Uint64 lastFrameId,
  Pointer<Uint8> outBuf,
  Size outCap,
  Pointer<Uint32> outWidth,
  Pointer<Uint32> outHeight,
);
typedef _EmuCopyFrameDart = int Function(
  int lastFrameId,
  Pointer<Uint8> outBuf,
  int outCap,
  Pointer<Uint32> outWidth,
  Pointer<Uint32> outHeight,
);

typedef _EmuTwoStrIntNative = Int32 Function(Pointer<Utf8> a, Pointer<Utf8> b);
typedef _EmuTwoStrIntDart = int Function(Pointer<Utf8> a, Pointer<Utf8> b);

typedef _EmuPollGamepadNative = Uint32 Function();
typedef _EmuPollGamepadDart = int Function();

typedef _EmuInstallCoreNative = Int32 Function(
  Pointer<Utf8> coresDir,
  Pointer<Utf8> catalogJson,
  Pointer<Utf8> coreId,
);
typedef _EmuInstallCoreDart = int Function(
  Pointer<Utf8> coresDir,
  Pointer<Utf8> catalogJson,
  Pointer<Utf8> coreId,
);

typedef _EmuFetchCoverNative = Size Function(
  Pointer<Utf8> cacheRoot,
  Pointer<Utf8> system,
  Pointer<Utf8> title,
  Pointer<Utf8> crc32,
  Pointer<Uint8> outBuf,
  Size outCap,
);
typedef _EmuFetchCoverDart = int Function(
  Pointer<Utf8> cacheRoot,
  Pointer<Utf8> system,
  Pointer<Utf8> title,
  Pointer<Utf8> crc32,
  Pointer<Uint8> outBuf,
  int outCap,
);

typedef _EmuPollUiSticksNative = Int32 Function(
  Pointer<Float> lx,
  Pointer<Float> ly,
  Pointer<Float> rx,
  Pointer<Float> ry,
);
typedef _EmuPollUiSticksDart = int Function(
  Pointer<Float> lx,
  Pointer<Float> ly,
  Pointer<Float> rx,
  Pointer<Float> ry,
);

typedef _EmuRaLoginNative = Int32 Function(
  Pointer<Utf8> a,
  Pointer<Utf8> b,
  Pointer<Uint8> outBuf,
  Size outCap,
);
typedef _EmuRaLoginDart = int Function(
  Pointer<Utf8> a,
  Pointer<Utf8> b,
  Pointer<Uint8> outBuf,
  int outCap,
);

typedef _EmuRaReadNative = Int32 Function(Pointer<Uint8> outBuf, Size outCap);
typedef _EmuRaReadDart = int Function(Pointer<Uint8> outBuf, int outCap);

typedef _EmuSetIntNative = Void Function(Int32 val);
typedef _EmuSetIntDart = void Function(int val);

typedef _EmuIntFromIntNative = Int32 Function(Int32 val);
typedef _EmuIntFromIntDart = int Function(int val);

typedef _EmuSecretOpNative = Int32 Function(
  Pointer<Utf8> input,
  Pointer<Uint8> outBuf,
  Size outCap,
);
typedef _EmuSecretOpDart = int Function(
  Pointer<Utf8> input,
  Pointer<Uint8> outBuf,
  int outCap,
);

typedef _EmuSwitchFwGetNative = Int32 Function(
  Pointer<Utf8> coresDir,
  Pointer<Utf8> sysDir,
  Pointer<Uint8> outBuf,
  Size outCap,
);
typedef _EmuSwitchFwGetDart = int Function(
  Pointer<Utf8> coresDir,
  Pointer<Utf8> sysDir,
  Pointer<Uint8> outBuf,
  int outCap,
);

typedef _EmuSwitchFwInstallNative = Int32 Function(
  Pointer<Utf8> coresDir,
  Pointer<Utf8> sysDir,
  Pointer<Utf8> srcPath,
  Pointer<Uint8> outBuf,
  Size outCap,
);
typedef _EmuSwitchFwInstallDart = int Function(
  Pointer<Utf8> coresDir,
  Pointer<Utf8> sysDir,
  Pointer<Utf8> srcPath,
  Pointer<Uint8> outBuf,
  int outCap,
);

typedef _EmuCheatSetNative = Int32 Function(
  Uint32 index,
  Int32 enabled,
  Pointer<Utf8> code,
);
typedef _EmuCheatSetDart = int Function(
  int index,
  int enabled,
  Pointer<Utf8> code,
);

typedef _EmuLogMessageNative = Int32 Function(
  Int32 level,
  Pointer<Utf8> message,
);
typedef _EmuLogMessageDart = int Function(
  int level,
  Pointer<Utf8> message,
);

class FrameData {
  final Uint8List rgba;
  final int width;
  final int height;
  final int frameId;

  const FrameData({
    required this.rgba,
    required this.width,
    required this.height,
    required this.frameId,
  });
}

enum SaveStateStatus {
  ok,
  pending,
  unsupported,
  diskError,
  incompatibleState,
  sessionClosed,
  coreFailed,
  timeout;

  static SaveStateStatus fromCode(int code) {
    switch (code) {
      case 0:
        return SaveStateStatus.ok;
      case 1:
        return SaveStateStatus.pending;
      case 2:
        return SaveStateStatus.unsupported;
      case 3:
        return SaveStateStatus.diskError;
      case 4:
        return SaveStateStatus.incompatibleState;
      case 5:
        return SaveStateStatus.sessionClosed;
      case 6:
        return SaveStateStatus.coreFailed;
      case 7:
        return SaveStateStatus.timeout;
      default:
        return SaveStateStatus.coreFailed;
    }
  }
}

class SaveStateResult {
  final SaveStateStatus status;
  final int sessionId;
  final int opId;
  final String message;

  const SaveStateResult({
    required this.status,
    required this.sessionId,
    required this.opId,
    required this.message,
  });

  bool get isOk => status == SaveStateStatus.ok;
}
