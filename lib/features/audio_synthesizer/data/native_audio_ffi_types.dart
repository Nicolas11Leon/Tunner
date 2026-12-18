part of 'native_audio_engine_ffi.dart';

typedef _CreateC = Pointer<Void> Function(Uint32, Uint32);
typedef _CreateDart = Pointer<Void> Function(int, int);
typedef _DestroyC = Void Function(Pointer<Void>);
typedef _DestroyDart = void Function(Pointer<Void>);
typedef _HasMiniaudioC = Int32 Function();
typedef _HasMiniaudioDart = int Function();
typedef _StartDuplexC = Int32 Function(Pointer<Void>);
typedef _StartDuplexDart = int Function(Pointer<Void>);
typedef _StopDuplexC = Void Function(Pointer<Void>);
typedef _StopDuplexDart = void Function(Pointer<Void>);
typedef _IsRunningC = Int32 Function(Pointer<Void>);
typedef _IsRunningDart = int Function(Pointer<Void>);
typedef _DecodeMemoryC =
    Int32 Function(
      Pointer<Uint8>,
      IntPtr,
      Pointer<Pointer<Float>>,
      Pointer<Pointer<Float>>,
      Pointer<Uint32>,
      Pointer<Uint32>,
    );
typedef _DecodeMemoryDart =
    int Function(
      Pointer<Uint8>,
      int,
      Pointer<Pointer<Float>>,
      Pointer<Pointer<Float>>,
      Pointer<Uint32>,
      Pointer<Uint32>,
    );
typedef _DecodeFileC =
    Int32 Function(
      Pointer<Utf8>,
      Pointer<Pointer<Float>>,
      Pointer<Pointer<Float>>,
      Pointer<Uint32>,
      Pointer<Uint32>,
    );
typedef _DecodeFileDart =
    int Function(
      Pointer<Utf8>,
      Pointer<Pointer<Float>>,
      Pointer<Pointer<Float>>,
      Pointer<Uint32>,
      Pointer<Uint32>,
    );
typedef _AnalyzeFileTempoC =
    Int32 Function(
      Pointer<Utf8>,
      Pointer<Double>,
      Pointer<Uint64>,
      Pointer<Uint32>,
      Pointer<Float>,
      Uint32,
    );
typedef _AnalyzeFileTempoDart =
    int Function(
      Pointer<Utf8>,
      Pointer<Double>,
      Pointer<Uint64>,
      Pointer<Uint32>,
      Pointer<Float>,
      int,
    );
typedef _StartFileStreamC =
    Int32 Function(Pointer<Void>, Uint32, Pointer<Utf8>);
typedef _StartFileStreamDart = int Function(Pointer<Void>, int, Pointer<Utf8>);
typedef _FileStreamControlC = Int32 Function(Pointer<Void>, Uint32);
typedef _FileStreamControlDart = int Function(Pointer<Void>, int);
typedef _FileStreamStateC = Uint32 Function(Pointer<Void>, Uint32);
typedef _FileStreamStateDart = int Function(Pointer<Void>, int);
typedef _SeekFileStreamC = Int32 Function(Pointer<Void>, Uint32, Uint64);
typedef _SeekFileStreamDart = int Function(Pointer<Void>, int, int);
typedef _SetFileStreamLoopC = Int32 Function(Pointer<Void>, Uint32, Uint32);
typedef _SetFileStreamLoopDart = int Function(Pointer<Void>, int, int);
typedef _FreeBufferC = Void Function(Pointer<Float>);
typedef _FreeBufferDart = void Function(Pointer<Float>);
typedef _EnqueueScalarC =
    Int32 Function(Pointer<Void>, Uint32, Uint32, Uint32, Uint32, Float, Float);
typedef _EnqueueScalarDart =
    int Function(Pointer<Void>, int, int, int, int, double, double);
typedef _WriteTrackPcmC =
    Int32 Function(
      Pointer<Void>,
      Uint32,
      Pointer<Float>,
      Pointer<Float>,
      Uint32,
    );
typedef _WriteTrackPcmDart =
    int Function(Pointer<Void>, int, Pointer<Float>, Pointer<Float>, int);
typedef _ReadCapturePcmC =
    Int32 Function(Pointer<Void>, Pointer<Float>, Pointer<Float>, Uint32);
typedef _ReadCapturePcmDart =
    int Function(Pointer<Void>, Pointer<Float>, Pointer<Float>, int);
typedef _SetMasterCapC = Int32 Function(Pointer<Void>, Int32);
typedef _SetMasterCapDart = int Function(Pointer<Void>, int);
typedef _ReadMasterPcmC =
    Int32 Function(Pointer<Void>, Pointer<Float>, Pointer<Float>, Uint32);
typedef _ReadMasterPcmDart =
    int Function(Pointer<Void>, Pointer<Float>, Pointer<Float>, int);
typedef _RenderBlockC =
    Void Function(Pointer<Void>, Pointer<Float>, Pointer<Float>, Uint32);
typedef _RenderBlockDart =
    void Function(Pointer<Void>, Pointer<Float>, Pointer<Float>, int);
typedef _RenderBlockPlanarC =
    Int32 Function(
      Pointer<Void>,
      Pointer<Float>,
      Pointer<Float>,
      Pointer<Float>,
      Pointer<Float>,
      Uint32,
    );
typedef _RenderBlockPlanarDart =
    int Function(
      Pointer<Void>,
      Pointer<Float>,
      Pointer<Float>,
      Pointer<Float>,
      Pointer<Float>,
      int,
    );
typedef _GetMetersPtrC =
    Pointer<TunnerEngineMetersStruct> Function(Pointer<Void>);
typedef _GetMetersPtrDart =
    Pointer<TunnerEngineMetersStruct> Function(Pointer<Void>);
typedef _ReadMetersC =
    Int32 Function(Pointer<Void>, Pointer<TunnerEngineMetersStruct>);
typedef _ReadMetersDart =
    int Function(Pointer<Void>, Pointer<TunnerEngineMetersStruct>);
typedef _ReadLatencyInfoC =
    Int32 Function(Pointer<Void>, Pointer<TunnerEngineLatencyInfoStruct>);
typedef _ReadLatencyInfoDart =
    int Function(Pointer<Void>, Pointer<TunnerEngineLatencyInfoStruct>);
typedef _GetQueueCapC = Uint32 Function();
typedef _GetQueueCapDart = int Function();
typedef _GetLookaheadC = Uint32 Function(Pointer<Void>);
typedef _GetLookaheadDart = int Function(Pointer<Void>);
typedef _GetSequencerC = Pointer<Void> Function(Pointer<Void>);
typedef _GetSequencerDart = Pointer<Void> Function(Pointer<Void>);
typedef _SetTrackSourceTypeC = Int32 Function(Pointer<Void>, Uint32, Uint32);
typedef _SetTrackSourceTypeDart = int Function(Pointer<Void>, int, int);
typedef _GetTrackLoopC = Int32 Function(Pointer<Void>, Uint32);
typedef _GetTrackLoopDart = int Function(Pointer<Void>, int);
typedef _LoadTrackBufferC =
    Int32 Function(
      Pointer<Void>,
      Uint32,
      Pointer<Float>,
      Pointer<Float>,
      Uint32,
      Uint32,
    );
typedef _LoadTrackBufferDart =
    int Function(Pointer<Void>, int, Pointer<Float>, Pointer<Float>, int, int);
typedef _SeekTrackC = Int32 Function(Pointer<Void>, Uint32, Uint32);
typedef _SeekTrackDart = int Function(Pointer<Void>, int, int);
typedef _SincResampleMonoC =
    Uint32 Function(Pointer<Float>, Uint32, Pointer<Float>, Uint32, Double);
typedef _SincResampleMonoDart =
    int Function(Pointer<Float>, int, Pointer<Float>, int, double);
typedef _WsolaStretchMonoC =
    Uint32 Function(
      Pointer<Float>,
      Uint32,
      Pointer<Float>,
      Uint32,
      Double,
      Uint32,
    );
typedef _WsolaStretchMonoDart =
    int Function(Pointer<Float>, int, Pointer<Float>, int, double, int);
typedef _FreeverbCountC = Uint32 Function();
typedef _FreeverbCountDart = int Function();
typedef _FftConvolveMonoC =
    Uint32 Function(
      Pointer<Float>,
      Uint32,
      Pointer<Float>,
      Uint32,
      Pointer<Float>,
      Uint32,
    );
typedef _FftConvolveMonoDart =
    int Function(Pointer<Float>, int, Pointer<Float>, int, Pointer<Float>, int);
typedef _TriggerNoteC = Int32 Function(Pointer<Void>, Float, Uint32, Float);
typedef _TriggerNoteDart = int Function(Pointer<Void>, double, int, double);
typedef _EngineIntVoidC = Int32 Function(Pointer<Void>);
typedef _EngineIntVoidDart = int Function(Pointer<Void>);
typedef _PlayPcmClipC =
    Int32 Function(
      Pointer<Void>,
      Uint32,
      Uint32,
      Pointer<Float>,
      Pointer<Float>,
      Uint32,
      Uint32,
      Uint32,
      Float,
      Float,
    );
typedef _PlayPcmClipDart =
    int Function(
      Pointer<Void>,
      int,
      int,
      Pointer<Float>,
      Pointer<Float>,
      int,
      int,
      int,
      double,
      double,
    );
typedef _EngineIntU32C = Int32 Function(Pointer<Void>, Uint32);
typedef _EngineIntU32Dart = int Function(Pointer<Void>, int);
typedef _EngineIntU32U32C = Int32 Function(Pointer<Void>, Uint32, Uint32);
typedef _EngineIntU32U32Dart = int Function(Pointer<Void>, int, int);
typedef _EngineIntU32FloatC = Int32 Function(Pointer<Void>, Uint32, Float);
typedef _EngineIntU32FloatDart = int Function(Pointer<Void>, int, double);
typedef _EngineDoubleU32C = Double Function(Pointer<Void>, Uint32);
typedef _EngineDoubleU32Dart = double Function(Pointer<Void>, int);
typedef _EngineU32U32C = Uint32 Function(Pointer<Void>, Uint32);
typedef _EngineU32U32Dart = int Function(Pointer<Void>, int);

typedef _GetPlaybackDeviceCountC = Int32 Function();
typedef _GetPlaybackDeviceCountDart = int Function();
typedef _GetPlaybackDeviceInfoC =
    Int32 Function(Uint32, Pointer<Utf8>, Uint32, Pointer<Utf8>, Uint32);
typedef _GetPlaybackDeviceInfoDart =
    int Function(int, Pointer<Utf8>, int, Pointer<Utf8>, int);
typedef _ReconfigureC = Int32 Function(Pointer<Void>, Uint32, Uint32);
typedef _ReconfigureDart = int Function(Pointer<Void>, int, int);
typedef _SelectDeviceC = Int32 Function(Pointer<Void>, Pointer<Utf8>);
typedef _SelectDeviceDart = int Function(Pointer<Void>, Pointer<Utf8>);
typedef _GetSelectedDeviceC =
    Int32 Function(Pointer<Void>, Pointer<Utf8>, Uint32);
typedef _GetSelectedDeviceDart =
    int Function(Pointer<Void>, Pointer<Utf8>, int);

class _NativeEngineResources {
  Pointer<Void> enginePtr = nullptr;
  _DestroyDart? destroyFn;
  Pointer<TunnerEngineMetersStruct>? metersCopyBuf;
  Pointer<TunnerEngineLatencyInfoStruct>? latencyInfoCopyBuf;
  Pointer<Float>? scratchLeft;
  int scratchLeftCap = 0;
  Pointer<Float>? scratchRight;
  int scratchRightCap = 0;
  Pointer<Float>? scratchCapLeft;
  int scratchCapLeftCap = 0;
  Pointer<Float>? scratchCapRight;
  int scratchCapRightCap = 0;
  Pointer<Float>? scratchInterleavedIn;
  int scratchInterleavedInCap = 0;
  Pointer<Float>? scratchInterleavedOut;
  int scratchInterleavedOutCap = 0;

  void release() {
    if (enginePtr != nullptr && destroyFn != null) {
      destroyFn!(enginePtr);
      enginePtr = nullptr;
    }
    if (metersCopyBuf != null) {
      calloc.free(metersCopyBuf!);
      metersCopyBuf = null;
    }
    if (latencyInfoCopyBuf != null) {
      calloc.free(latencyInfoCopyBuf!);
      latencyInfoCopyBuf = null;
    }
    if (scratchLeft != null) {
      calloc.free(scratchLeft!);
      scratchLeft = null;
      scratchLeftCap = 0;
    }
    if (scratchRight != null) {
      calloc.free(scratchRight!);
      scratchRight = null;
      scratchRightCap = 0;
    }
    if (scratchCapLeft != null) {
      calloc.free(scratchCapLeft!);
      scratchCapLeft = null;
      scratchCapLeftCap = 0;
    }
    if (scratchCapRight != null) {
      calloc.free(scratchCapRight!);
      scratchCapRight = null;
      scratchCapRightCap = 0;
    }
    if (scratchInterleavedIn != null) {
      calloc.free(scratchInterleavedIn!);
      scratchInterleavedIn = null;
      scratchInterleavedInCap = 0;
    }
    if (scratchInterleavedOut != null) {
      calloc.free(scratchInterleavedOut!);
      scratchInterleavedOut = null;
      scratchInterleavedOutCap = 0;
    }
  }
}

typedef _ReadFileKeySamplesC =
    Int32 Function(Pointer<Utf8>, Pointer<Float>, Uint32);
typedef _ReadFileKeySamplesDart =
    int Function(Pointer<Utf8>, Pointer<Float>, int);
typedef _RenderOfflineBlockC =
    Int32 Function(
      Pointer<Void>,
      Pointer<Float>,
      Pointer<Float>,
      Uint32,
      Uint32,
    );
typedef _RenderOfflineBlockDart =
    int Function(Pointer<Void>, Pointer<Float>, Pointer<Float>, int, int);
typedef _BounceToWavC =
    Int32 Function(
      Pointer<Void>,
      Pointer<Utf8>,
      Uint64,
      Uint32,
      Uint32,
      Uint32,
    );
typedef _BounceToWavDart =
    int Function(Pointer<Void>, Pointer<Utf8>, int, int, int, int);
