part of 'native_audio_engine_ffi.dart';

abstract class _NativeEngineBindings
    implements INativeAudioEnginePort, IOfflineAudioBouncePort {
  static final Finalizer<_NativeEngineResources> _finalizer =
      Finalizer<_NativeEngineResources>((res) => res.release());

  @override
  final int sampleRate;
  @override
  final int blockSize;
  final bool masterLimiterEnabled;
  final double masterLimiterThresholdDb;
  final double masterLimiterReleaseMs;
  final bool masterLimiterMultibandEnabled;
  final _NativeEngineResources _res = _NativeEngineResources();

  DynamicLibrary? _customDylib;
  String? _customLibraryPath;
  bool _isNativeAvailable = false;
  bool _isDisposed = false;

  late final _HasMiniaudioDart _hasMiniaudioFn;
  late final _StartDuplexDart _startDuplexFn;
  late final _StartDuplexDart _startPlaybackFn;
  late final _StopDuplexDart _stopDuplexFn;
  late final _IsRunningDart _isRunningFn;
  late final _EnqueueScalarDart _enqueueScalarFn;
  late final _WriteTrackPcmDart _writeTrackPcmFn;
  late final _ReadCapturePcmDart _readCapturePcmFn;
  late final _SetMasterCapDart _setMasterCapFn;
  late final _ReadMasterPcmDart _readMasterPcmFn;
  late final _RenderBlockDart _renderBlockFn;
  late final _RenderBlockPlanarDart _renderBlockPlanarFn;
  late final _GetMetersPtrDart _getMetersPtrFn;
  late final _ReadMetersDart _readMetersFn;
  late final _ReadLatencyInfoDart _readLatencyInfoFn;
  late final _GetQueueCapDart _getQueueCapFn;
  late final _GetLookaheadDart _getLookaheadFn;
  late final _GetSequencerDart _getSequencerFn;
  late final _SetTrackSourceTypeDart _setTrackSourceTypeFn;
  late final _GetTrackLoopDart _getTrackLoopFn;
  late final _LoadTrackBufferDart _loadTrackBufferFn;
  late final _SeekTrackDart _seekTrackFn;
  late final _SincResampleMonoDart _sincResampleMonoFn;
  late final _WsolaStretchMonoDart _wsolaStretchMonoFn;
  late final _FreeverbCountDart _freeverbCombCountFn;
  late final _FreeverbCountDart _freeverbAllpassCountFn;
  late final _FftConvolveMonoDart _fftConvolveMonoFn;
  late final _TriggerNoteDart _triggerNoteFn;
  late final _EngineIntVoidDart _stopPolyNotesFn;
  late final _PlayPcmClipDart _playPcmClipFn;
  late final _EngineIntU32Dart _stopClipSlotFn;
  late final _EngineIntU32Dart _stopClipsByCategoryFn;
  late final _EngineIntVoidDart _stopAllClipsFn;
  late final _EngineIntU32U32Dart _pauseClipSlotFn;
  late final _EngineIntU32FloatDart _setClipGainFn;
  late final _EngineIntU32FloatDart _setClipPlaybackRateFn;
  late final _EngineIntU32U32Dart _seekClipSlotFn;
  late final _EngineIntU32Dart _isClipSlotActiveFn;
  late final _EngineIntVoidDart _getActiveClipCountFn;
  late final _EngineIntVoidDart _getActiveSynthVoiceCountFn;
  late final _DecodeMemoryDart _decodeMemoryFn;
  late final _DecodeFileDart _decodeFileFn;
  late final _AnalyzeFileTempoDart _analyzeFileTempoFn;
  late final _StartFileStreamDart _startFileStreamFn;
  late final _FileStreamControlDart _stopFileStreamFn;
  late final _FileStreamStateDart _getFileStreamStateFn;
  late final _SeekFileStreamDart _seekFileStreamFn;
  late final _SetFileStreamLoopDart _setFileStreamLoopFn;
  late final _FreeBufferDart _freeBufferFn;
  late final _EngineDoubleU32Dart _getClipPlayheadFn;
  late final _EngineU32U32Dart _getClipStateFn;
  late final _GetPlaybackDeviceCountDart _getPlaybackDeviceCountFn;
  late final _GetPlaybackDeviceInfoDart _getPlaybackDeviceInfoFn;
  late final _GetPlaybackDeviceCountDart _getCaptureDeviceCountFn;
  late final _GetPlaybackDeviceInfoDart _getCaptureDeviceInfoFn;
  late final _ReconfigureDart _reconfigureFn;
  late final _SelectDeviceDart _selectOutputDeviceFn;
  late final _SelectDeviceDart _selectInputDeviceFn;
  late final _GetSelectedDeviceDart _getSelectedInputDeviceFn;
  late final _SelectDeviceDart _selectCueOutputDeviceFn;
  late final _RenderOfflineBlockDart _renderOfflineBlockFn;
  late final _BounceToWavDart _bounceToWavFn;

  _NativeEngineBindings({
    this.sampleRate = 48000,
    this.blockSize = 256,
    this.masterLimiterEnabled = true,
    this.masterLimiterThresholdDb = -0.3,
    this.masterLimiterReleaseMs = 50.0,
    this.masterLimiterMultibandEnabled = false,
    String? customLibraryPath,
  }) {
    _finalizer.attach(this, _res, detach: this);
    _init(customLibraryPath);
    if (_isNativeAvailable && masterLimiterEnabled) {
      setMasterLimiter(
        enabled: masterLimiterEnabled,
        thresholdDb: masterLimiterThresholdDb,
        releaseMs: masterLimiterReleaseMs,
      );
    }
    if (_isNativeAvailable && masterLimiterMultibandEnabled) {
      setMasterLimiterMultiband(true);
    }
  }

  void _init(String? customLibraryPath) {
    try {
      final _CreateDart createFn;
      if (customLibraryPath != null) {
        final file = File(customLibraryPath);
        if (customLibraryPath.isEmpty ||
            !file.isAbsolute ||
            !file.existsSync()) {
          throw ArgumentError.value(
            customLibraryPath,
            'customLibraryPath',
            'Debe ser una ruta absoluta existente hacia la biblioteca nativa.',
          );
        }
        final dylib = DynamicLibrary.open(file.path);
        _customDylib = dylib;
        _customLibraryPath = file.path;
        createFn = dylib.lookupFunction<_CreateC, _CreateDart>(
          'tunner_engine_create',
        );
        _res.destroyFn = dylib.lookupFunction<_DestroyC, _DestroyDart>(
          'tunner_engine_destroy',
        );
        _hasMiniaudioFn = dylib
            .lookupFunction<_HasMiniaudioC, _HasMiniaudioDart>(
              'tunner_engine_has_miniaudio',
            );
        _startDuplexFn = dylib.lookupFunction<_StartDuplexC, _StartDuplexDart>(
          'tunner_engine_start_duplex',
        );
        _startPlaybackFn = dylib
            .lookupFunction<_StartDuplexC, _StartDuplexDart>(
              'tunner_engine_start_playback',
            );
        _stopDuplexFn = dylib.lookupFunction<_StopDuplexC, _StopDuplexDart>(
          'tunner_engine_stop_duplex',
        );
        _isRunningFn = dylib.lookupFunction<_IsRunningC, _IsRunningDart>(
          'tunner_engine_is_running',
        );
        _enqueueScalarFn = dylib
            .lookupFunction<_EnqueueScalarC, _EnqueueScalarDart>(
              'tunner_engine_enqueue_scalar',
            );
        _writeTrackPcmFn = dylib
            .lookupFunction<_WriteTrackPcmC, _WriteTrackPcmDart>(
              'tunner_engine_write_track_pcm',
            );
        _readCapturePcmFn = dylib
            .lookupFunction<_ReadCapturePcmC, _ReadCapturePcmDart>(
              'tunner_engine_read_capture_pcm',
            );
        _setMasterCapFn = dylib
            .lookupFunction<_SetMasterCapC, _SetMasterCapDart>(
              'tunner_engine_set_master_capture_enabled',
            );
        _readMasterPcmFn = dylib
            .lookupFunction<_ReadMasterPcmC, _ReadMasterPcmDart>(
              'tunner_engine_read_master_pcm',
            );
        _renderBlockFn = dylib.lookupFunction<_RenderBlockC, _RenderBlockDart>(
          'tunner_engine_render_block',
        );
        _renderBlockPlanarFn = dylib
            .lookupFunction<_RenderBlockPlanarC, _RenderBlockPlanarDart>(
              'tunner_engine_render_block_planar',
            );
        _getMetersPtrFn = dylib
            .lookupFunction<_GetMetersPtrC, _GetMetersPtrDart>(
              'tunner_engine_get_meters_ptr',
            );
        _readMetersFn = dylib.lookupFunction<_ReadMetersC, _ReadMetersDart>(
          'tunner_engine_read_meters',
        );
        _readLatencyInfoFn = dylib
            .lookupFunction<_ReadLatencyInfoC, _ReadLatencyInfoDart>(
              'tunner_engine_read_latency_info',
            );
        _getQueueCapFn = dylib.lookupFunction<_GetQueueCapC, _GetQueueCapDart>(
          'tunner_engine_get_command_queue_capacity',
        );
        _getLookaheadFn = dylib
            .lookupFunction<_GetLookaheadC, _GetLookaheadDart>(
              'tunner_engine_get_lookahead_samples',
            );
        _getSequencerFn = dylib
            .lookupFunction<_GetSequencerC, _GetSequencerDart>(
              'tunner_engine_get_sequencer',
            );
        _setTrackSourceTypeFn = dylib
            .lookupFunction<_SetTrackSourceTypeC, _SetTrackSourceTypeDart>(
              'tunner_engine_set_track_source_type',
            );
        _getTrackLoopFn = dylib
            .lookupFunction<_GetTrackLoopC, _GetTrackLoopDart>(
              'tunner_engine_get_track_loop',
            );
        _loadTrackBufferFn = dylib
            .lookupFunction<_LoadTrackBufferC, _LoadTrackBufferDart>(
              'tunner_engine_load_track_buffer',
            );
        _seekTrackFn = dylib.lookupFunction<_SeekTrackC, _SeekTrackDart>(
          'tunner_engine_seek_track',
        );
        _sincResampleMonoFn = dylib
            .lookupFunction<_SincResampleMonoC, _SincResampleMonoDart>(
              'tunner_sinc_resample_mono',
            );
        _wsolaStretchMonoFn = dylib
            .lookupFunction<_WsolaStretchMonoC, _WsolaStretchMonoDart>(
              'tunner_wsola_stretch_mono',
            );
        _freeverbCombCountFn = dylib
            .lookupFunction<_FreeverbCountC, _FreeverbCountDart>(
              'tunner_freeverb_get_comb_count',
            );
        _freeverbAllpassCountFn = dylib
            .lookupFunction<_FreeverbCountC, _FreeverbCountDart>(
              'tunner_freeverb_get_allpass_count',
            );
        _fftConvolveMonoFn = dylib
            .lookupFunction<_FftConvolveMonoC, _FftConvolveMonoDart>(
              'tunner_fft_convolve_mono',
            );
        _triggerNoteFn = dylib.lookupFunction<_TriggerNoteC, _TriggerNoteDart>(
          'tunner_engine_trigger_note',
        );
        _stopPolyNotesFn = dylib
            .lookupFunction<_EngineIntVoidC, _EngineIntVoidDart>(
              'tunner_engine_stop_poly_notes',
            );
        _playPcmClipFn = dylib.lookupFunction<_PlayPcmClipC, _PlayPcmClipDart>(
          'tunner_engine_play_pcm_clip',
        );
        _stopClipSlotFn = dylib
            .lookupFunction<_EngineIntU32C, _EngineIntU32Dart>(
              'tunner_engine_stop_clip_slot',
            );
        _stopClipsByCategoryFn = dylib
            .lookupFunction<_EngineIntU32C, _EngineIntU32Dart>(
              'tunner_engine_stop_clips_by_category',
            );
        _stopAllClipsFn = dylib
            .lookupFunction<_EngineIntVoidC, _EngineIntVoidDart>(
              'tunner_engine_stop_all_clips',
            );
        _pauseClipSlotFn = dylib
            .lookupFunction<_EngineIntU32U32C, _EngineIntU32U32Dart>(
              'tunner_engine_pause_clip_slot',
            );
        _setClipGainFn = dylib
            .lookupFunction<_EngineIntU32FloatC, _EngineIntU32FloatDart>(
              'tunner_engine_set_clip_gain',
            );
        _setClipPlaybackRateFn = dylib
            .lookupFunction<_EngineIntU32FloatC, _EngineIntU32FloatDart>(
              'tunner_engine_set_clip_playback_rate',
            );
        _seekClipSlotFn = dylib
            .lookupFunction<_EngineIntU32U32C, _EngineIntU32U32Dart>(
              'tunner_engine_seek_clip_slot',
            );
        _isClipSlotActiveFn = dylib
            .lookupFunction<_EngineIntU32C, _EngineIntU32Dart>(
              'tunner_engine_is_clip_slot_active',
            );
        _getActiveClipCountFn = dylib
            .lookupFunction<_EngineIntVoidC, _EngineIntVoidDart>(
              'tunner_engine_get_active_clip_count',
            );
        _getActiveSynthVoiceCountFn = dylib
            .lookupFunction<_EngineIntVoidC, _EngineIntVoidDart>(
              'tunner_engine_get_active_synth_voice_count',
            );
        _decodeMemoryFn = dylib
            .lookupFunction<_DecodeMemoryC, _DecodeMemoryDart>(
              'tunner_engine_decode_memory',
            );
        _decodeFileFn = dylib.lookupFunction<_DecodeFileC, _DecodeFileDart>(
          'tunner_engine_decode_file',
        );
        _analyzeFileTempoFn = dylib
            .lookupFunction<_AnalyzeFileTempoC, _AnalyzeFileTempoDart>(
              'tunner_engine_analyze_file_tempo',
            );
        _startFileStreamFn = dylib
            .lookupFunction<_StartFileStreamC, _StartFileStreamDart>(
              'tunner_engine_start_file_stream',
            );
        _stopFileStreamFn = dylib
            .lookupFunction<_FileStreamControlC, _FileStreamControlDart>(
              'tunner_engine_stop_file_stream',
            );
        _getFileStreamStateFn = dylib
            .lookupFunction<_FileStreamStateC, _FileStreamStateDart>(
              'tunner_engine_get_file_stream_state',
            );
        _seekFileStreamFn = dylib
            .lookupFunction<_SeekFileStreamC, _SeekFileStreamDart>(
              'tunner_engine_seek_file_stream',
            );
        _setFileStreamLoopFn = dylib
            .lookupFunction<_SetFileStreamLoopC, _SetFileStreamLoopDart>(
              'tunner_engine_set_file_stream_loop',
            );
        _freeBufferFn = dylib.lookupFunction<_FreeBufferC, _FreeBufferDart>(
          'tunner_engine_free_buffer',
        );
        _getClipPlayheadFn = dylib
            .lookupFunction<_EngineDoubleU32C, _EngineDoubleU32Dart>(
              'tunner_engine_get_clip_playhead',
            );
        _getClipStateFn = dylib
            .lookupFunction<_EngineU32U32C, _EngineU32U32Dart>(
              'tunner_engine_get_clip_state',
            );
        _getPlaybackDeviceCountFn = dylib
            .lookupFunction<
              _GetPlaybackDeviceCountC,
              _GetPlaybackDeviceCountDart
            >('tunner_engine_get_playback_device_count');
        _getPlaybackDeviceInfoFn = dylib
            .lookupFunction<
              _GetPlaybackDeviceInfoC,
              _GetPlaybackDeviceInfoDart
            >('tunner_engine_get_playback_device_info');
        _getCaptureDeviceCountFn = dylib
            .lookupFunction<
              _GetPlaybackDeviceCountC,
              _GetPlaybackDeviceCountDart
            >('tunner_engine_get_capture_device_count');
        _getCaptureDeviceInfoFn = dylib
            .lookupFunction<
              _GetPlaybackDeviceInfoC,
              _GetPlaybackDeviceInfoDart
            >('tunner_engine_get_capture_device_info');
        _reconfigureFn = dylib.lookupFunction<_ReconfigureC, _ReconfigureDart>(
          'tunner_engine_reconfigure',
        );
        _selectOutputDeviceFn = dylib
            .lookupFunction<_SelectDeviceC, _SelectDeviceDart>(
              'tunner_engine_select_output_device',
            );
        _selectInputDeviceFn = dylib
            .lookupFunction<_SelectDeviceC, _SelectDeviceDart>(
              'tunner_engine_select_input_device',
            );
        _getSelectedInputDeviceFn = dylib
            .lookupFunction<_GetSelectedDeviceC, _GetSelectedDeviceDart>(
              'tunner_engine_get_selected_input_device',
            );
        _selectCueOutputDeviceFn = dylib
            .lookupFunction<_SelectDeviceC, _SelectDeviceDart>(
              'tunner_engine_select_cue_output_device',
            );
        _renderOfflineBlockFn = dylib
            .lookupFunction<_RenderOfflineBlockC, _RenderOfflineBlockDart>(
              'tunner_engine_render_offline_block',
            );
        _bounceToWavFn = dylib.lookupFunction<_BounceToWavC, _BounceToWavDart>(
          'tunner_engine_bounce_to_wav',
        );
      } else {
        createFn = _nativeCreate;
        _res.destroyFn = _nativeDestroy;
        _hasMiniaudioFn = _nativeHasMiniaudio;
        _startDuplexFn = _nativeStartDuplex;
        _startPlaybackFn = _nativeStartPlayback;
        _stopDuplexFn = _nativeStopDuplex;
        _isRunningFn = _nativeIsRunning;
        _enqueueScalarFn = _nativeEnqueueScalar;
        _writeTrackPcmFn = _nativeWriteTrackPcm;
        _readCapturePcmFn = _nativeReadCapturePcm;
        _setMasterCapFn = _nativeSetMasterCaptureEnabled;
        _readMasterPcmFn = _nativeReadMasterPcm;
        _renderBlockFn = _nativeRenderBlock;
        _renderBlockPlanarFn = _nativeRenderBlockPlanar;
        _getMetersPtrFn = _nativeGetMetersPtr;
        _readMetersFn = _nativeReadMeters;
        _readLatencyInfoFn = _nativeReadLatencyInfo;
        _getQueueCapFn = _nativeGetCommandQueueCapacity;
        _getLookaheadFn = _nativeGetLookaheadSamples;
        _getSequencerFn = _nativeGetSequencer;
        _setTrackSourceTypeFn = _nativeSetTrackSourceType;
        _getTrackLoopFn = _nativeGetTrackLoop;
        _loadTrackBufferFn = _nativeLoadTrackBuffer;
        _seekTrackFn = _nativeSeekTrack;
        _sincResampleMonoFn = _nativeSincResampleMono;
        _wsolaStretchMonoFn = _nativeWsolaStretchMono;
        _freeverbCombCountFn = _nativeFreeverbCombCount;
        _freeverbAllpassCountFn = _nativeFreeverbAllpassCount;
        _fftConvolveMonoFn = _nativeFftConvolveMono;
        _triggerNoteFn = _nativeTriggerNote;
        _stopPolyNotesFn = _nativeStopPolyNotes;
        _playPcmClipFn = _nativePlayPcmClip;
        _stopClipSlotFn = _nativeStopClipSlot;
        _stopClipsByCategoryFn = _nativeStopClipsByCategory;
        _stopAllClipsFn = _nativeStopAllClips;
        _pauseClipSlotFn = _nativePauseClipSlot;
        _setClipGainFn = _nativeSetClipGain;
        _setClipPlaybackRateFn = _nativeSetClipPlaybackRate;
        _seekClipSlotFn = _nativeSeekClipSlot;
        _isClipSlotActiveFn = _nativeIsClipSlotActive;
        _getActiveClipCountFn = _nativeGetActiveClipCount;
        _getActiveSynthVoiceCountFn = _nativeGetActiveSynthVoiceCount;
        _decodeMemoryFn = _nativeDecodeMemory;
        _decodeFileFn = _nativeDecodeFile;
        _analyzeFileTempoFn = _nativeAnalyzeFileTempo;
        _startFileStreamFn = _nativeStartFileStream;
        _stopFileStreamFn = _nativeStopFileStream;
        _getFileStreamStateFn = _nativeGetFileStreamState;
        _seekFileStreamFn = _nativeSeekFileStream;
        _setFileStreamLoopFn = _nativeSetFileStreamLoop;
        _freeBufferFn = _nativeFreeBuffer;
        _getClipPlayheadFn = _nativeGetClipPlayhead;
        _getClipStateFn = _nativeGetClipState;
        _getPlaybackDeviceCountFn = _nativeGetPlaybackDeviceCount;
        _getPlaybackDeviceInfoFn = _nativeGetPlaybackDeviceInfo;
        _getCaptureDeviceCountFn = _nativeGetCaptureDeviceCount;
        _getCaptureDeviceInfoFn = _nativeGetCaptureDeviceInfo;
        _reconfigureFn = _nativeReconfigure;
        _selectOutputDeviceFn = _nativeSelectOutputDevice;
        _selectInputDeviceFn = _nativeSelectInputDevice;
        _getSelectedInputDeviceFn = _nativeGetSelectedInputDevice;
        _selectCueOutputDeviceFn = _nativeSelectCueOutputDevice;
        _renderOfflineBlockFn = _nativeRenderOfflineBlock;
        _bounceToWavFn = _nativeBounceToWav;
      }

      final ptr = createFn(sampleRate, blockSize);
      if (ptr == nullptr) {
        throw StateError('No se pudo asignar TunnerAudioEngine nativo.');
      }
      _res.enginePtr = ptr;
      _res.metersCopyBuf = calloc<TunnerEngineMetersStruct>();
      _res.latencyInfoCopyBuf = calloc<TunnerEngineLatencyInfoStruct>();
      _isNativeAvailable = true;
    } catch (_) {
      _customDylib = null;
      _customLibraryPath = null;
      _isNativeAvailable = false;
      _res.release();
    }
  }

  DynamicLibrary? get customDynamicLibrary => _customDylib;
  String? get customLibraryPath => _customLibraryPath;
  Pointer<Void> get nativeEnginePointer =>
      isNativeAvailable ? _res.enginePtr : nullptr;
  @override
  bool get isNativeAvailable => _isNativeAvailable && !_isDisposed;
  int get maxTracks => kTunnerEngineMaxTracks;
  int get maxBuses => kTunnerEngineMaxBuses;

  bool get hasMiniaudio => isNativeAvailable && _hasMiniaudioFn() == 1;

  @override
  bool get isDuplexRunning =>
      isNativeAvailable && _isRunningFn(_res.enginePtr) == 1;

  int get commandQueueCapacity => isNativeAvailable ? _getQueueCapFn() : 0;

  int get lookaheadSamples =>
      isNativeAvailable ? _getLookaheadFn(_res.enginePtr) : 0;

  int get freeverbCombCount => isNativeAvailable ? _freeverbCombCountFn() : 0;

  int get freeverbAllPassCount =>
      isNativeAvailable ? _freeverbAllpassCountFn() : 0;

  bool getTrackLoop(int trackIndex) {
    if (!isNativeAvailable || trackIndex < 0 || trackIndex >= maxTracks) {
      return false;
    }
    return _getTrackLoopFn(_res.enginePtr, trackIndex) == 1;
  }

  Pointer<Void> get sharedMetersAddress {
    if (!isNativeAvailable) return nullptr;
    return _getMetersPtrFn(_res.enginePtr).cast<Void>();
  }

  Pointer<Void> get sequencerPointer {
    if (!isNativeAvailable) return nullptr;
    return _getSequencerFn(_res.enginePtr);
  }

  List<AudioDeviceEntity> _enumerateDevices({
    required _GetPlaybackDeviceCountDart countFn,
    required _GetPlaybackDeviceInfoDart infoFn,
    required AudioDeviceDirection direction,
    required String idPrefix,
    required List<AudioDeviceEntity> Function() fallback,
  }) {
    if (!isNativeAvailable) return fallback();
    try {
      final count = countFn();
      final devices = <AudioDeviceEntity>[];
      for (int i = 0; i < count; i++) {
        final namePtr = calloc<Char>(256).cast<Utf8>();
        final idPtr = calloc<Char>(256).cast<Utf8>();
        try {
          final rc = infoFn(i, namePtr, 256, idPtr, 256);
          if (rc == 0) {
            final name = namePtr.toDartString();
            final id = idPtr.toDartString();
            devices.add(
              AudioDeviceEntity(
                id: id.isNotEmpty ? id : '${idPrefix}_$i',
                label: name.isNotEmpty ? name : 'Dispositivo $i',
                direction: direction,
                channels: 2,
                supportedSampleRates: [44100, 48000, 96000],
              ),
            );
          }
        } finally {
          calloc.free(namePtr);
          calloc.free(idPtr);
        }
      }
      return devices.isEmpty ? fallback() : devices;
    } catch (_) {
      return fallback();
    }
  }

  @override
  List<AudioDeviceEntity> listPlaybackDevices() => _enumerateDevices(
    countFn: () => _getPlaybackDeviceCountFn(),
    infoFn: (i, n, nl, id, idl) => _getPlaybackDeviceInfoFn(i, n, nl, id, idl),
    direction: AudioDeviceDirection.output,
    idPrefix: 'playback',
    fallback: () => [
      AudioDeviceEntity.defaultOutput(),
      AudioDeviceEntity.cueHeadphones(),
    ],
  );

  @override
  List<AudioDeviceEntity> listCaptureDevices() => _enumerateDevices(
    countFn: () => _getCaptureDeviceCountFn(),
    infoFn: (i, n, nl, id, idl) => _getCaptureDeviceInfoFn(i, n, nl, id, idl),
    direction: AudioDeviceDirection.input,
    idPrefix: 'capture',
    fallback: () => [AudioDeviceEntity.systemDefault()],
  );

  @override
  int reconfigure({required int sampleRate, required int blockSize}) {
    if (!isNativeAvailable || _res.enginePtr == nullptr) return -1;
    return _reconfigureFn(_res.enginePtr, sampleRate, blockSize);
  }

  @override
  int selectOutputDevice(String deviceId) {
    if (!isNativeAvailable || _res.enginePtr == nullptr) return -1;
    final ptr = deviceId.toNativeUtf8();
    try {
      return _selectOutputDeviceFn(_res.enginePtr, ptr);
    } finally {
      calloc.free(ptr);
    }
  }

  @override
  int selectInputDevice(String deviceId) {
    if (!isNativeAvailable || _res.enginePtr == nullptr) return -1;
    final ptr = deviceId.toNativeUtf8();
    try {
      return _selectInputDeviceFn(_res.enginePtr, ptr);
    } finally {
      calloc.free(ptr);
    }
  }

  @override
  String getSelectedInputDevice() {
    if (!isNativeAvailable || _res.enginePtr == nullptr) return 'default';
    final outPtr = calloc<Char>(256).cast<Utf8>();
    try {
      final rc = _getSelectedInputDeviceFn(_res.enginePtr, outPtr, 256);
      if (rc != 0) return 'default';
      final value = outPtr.toDartString();
      return value.isEmpty ? 'default' : value;
    } finally {
      calloc.free(outPtr);
    }
  }

  @override
  int selectCueOutputDevice(String deviceId) {
    if (!isNativeAvailable || _res.enginePtr == nullptr) return -1;
    final ptr = deviceId.toNativeUtf8();
    try {
      return _selectCueOutputDeviceFn(_res.enginePtr, ptr);
    } finally {
      calloc.free(ptr);
    }
  }

  int setTrackSourceType(int trackIndex, int sourceType) {
    if (!isNativeAvailable || trackIndex < 0 || trackIndex >= maxTracks) {
      return -1;
    }
    return _setTrackSourceTypeFn(_res.enginePtr, trackIndex, sourceType);
  }

  void dispose() {
    if (_isDisposed) return;
    _isDisposed = true;
    _isNativeAvailable = false;
    _finalizer.detach(this);
    _res.release();
  }

  int _enqueue(
    int type,
    int targetId,
    int auxId,
    int valueU1,
    double valueF1,
    double valueF2,
  ) {
    if (!isNativeAvailable || targetId < 0 || auxId < 0) {
      return -1;
    }
    return _enqueueScalarFn(
      _res.enginePtr,
      type,
      targetId,
      auxId,
      valueU1,
      valueF1,
      valueF2,
    );
  }
}
