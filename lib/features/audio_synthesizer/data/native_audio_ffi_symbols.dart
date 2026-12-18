part of 'native_audio_engine_ffi.dart';

@Native<Pointer<Void> Function(Uint32, Uint32)>(symbol: 'tunner_engine_create')
external Pointer<Void> _nativeCreate(int sampleRate, int blockSize);

@Native<Void Function(Pointer<Void>)>(symbol: 'tunner_engine_destroy')
external void _nativeDestroy(Pointer<Void> engine);

@Native<Int32 Function()>(symbol: 'tunner_engine_has_miniaudio')
external int _nativeHasMiniaudio();

@Native<Int32 Function(Pointer<Void>)>(symbol: 'tunner_engine_start_duplex')
external int _nativeStartDuplex(Pointer<Void> engine);

@Native<Int32 Function(Pointer<Void>)>(symbol: 'tunner_engine_start_playback')
external int _nativeStartPlayback(Pointer<Void> engine);

@Native<Void Function(Pointer<Void>)>(symbol: 'tunner_engine_stop_duplex')
external void _nativeStopDuplex(Pointer<Void> engine);

@Native<Int32 Function(Pointer<Void>)>(symbol: 'tunner_engine_is_running')
external int _nativeIsRunning(Pointer<Void> engine);

@Native<
  Int32 Function(Pointer<Void>, Uint32, Uint32, Uint32, Uint32, Float, Float)
>(symbol: 'tunner_engine_enqueue_scalar')
external int _nativeEnqueueScalar(
  Pointer<Void> engine,
  int type,
  int targetId,
  int auxId,
  int valueU1,
  double valueF1,
  double valueF2,
);

@Native<
  Int32 Function(Pointer<Void>, Uint32, Pointer<Float>, Pointer<Float>, Uint32)
>(symbol: 'tunner_engine_write_track_pcm')
external int _nativeWriteTrackPcm(
  Pointer<Void> engine,
  int trackIndex,
  Pointer<Float> left,
  Pointer<Float> right,
  int frameCount,
);

@Native<Int32 Function(Pointer<Void>, Pointer<Float>, Pointer<Float>, Uint32)>(
  symbol: 'tunner_engine_read_capture_pcm',
)
external int _nativeReadCapturePcm(
  Pointer<Void> engine,
  Pointer<Float> outLeft,
  Pointer<Float> outRight,
  int maxFrames,
);

@Native<Int32 Function(Pointer<Void>, Int32)>(
  symbol: 'tunner_engine_set_master_capture_enabled',
)
external int _nativeSetMasterCaptureEnabled(Pointer<Void> engine, int enabled);

@Native<Int32 Function(Pointer<Void>, Pointer<Float>, Pointer<Float>, Uint32)>(
  symbol: 'tunner_engine_read_master_pcm',
)
external int _nativeReadMasterPcm(
  Pointer<Void> engine,
  Pointer<Float> outLeft,
  Pointer<Float> outRight,
  int maxFrames,
);

@Native<Void Function(Pointer<Void>, Pointer<Float>, Pointer<Float>, Uint32)>(
  symbol: 'tunner_engine_render_block',
)
external void _nativeRenderBlock(
  Pointer<Void> engine,
  Pointer<Float> captureIn,
  Pointer<Float> stereoOut,
  int frameCount,
);

@Native<
  Int32 Function(
    Pointer<Void>,
    Pointer<Float>,
    Pointer<Float>,
    Pointer<Float>,
    Pointer<Float>,
    Uint32,
  )
>(symbol: 'tunner_engine_render_block_planar')
external int _nativeRenderBlockPlanar(
  Pointer<Void> engine,
  Pointer<Float> capLeft,
  Pointer<Float> capRight,
  Pointer<Float> outLeft,
  Pointer<Float> outRight,
  int frameCount,
);

@Native<Pointer<TunnerEngineMetersStruct> Function(Pointer<Void>)>(
  symbol: 'tunner_engine_get_meters_ptr',
)
external Pointer<TunnerEngineMetersStruct> _nativeGetMetersPtr(
  Pointer<Void> engine,
);

@Native<Int32 Function(Pointer<Void>, Pointer<TunnerEngineMetersStruct>)>(
  symbol: 'tunner_engine_read_meters',
)
external int _nativeReadMeters(
  Pointer<Void> engine,
  Pointer<TunnerEngineMetersStruct> outMeters,
);

@Native<Int32 Function(Pointer<Void>, Pointer<TunnerEngineLatencyInfoStruct>)>(
  symbol: 'tunner_engine_read_latency_info',
)
external int _nativeReadLatencyInfo(
  Pointer<Void> engine,
  Pointer<TunnerEngineLatencyInfoStruct> outInfo,
);

@Native<Uint32 Function()>(symbol: 'tunner_engine_get_command_queue_capacity')
external int _nativeGetCommandQueueCapacity();

@Native<Uint32 Function(Pointer<Void>)>(
  symbol: 'tunner_engine_get_lookahead_samples',
)
external int _nativeGetLookaheadSamples(Pointer<Void> engine);

@Native<Pointer<Void> Function(Pointer<Void>)>(
  symbol: 'tunner_engine_get_sequencer',
)
external Pointer<Void> _nativeGetSequencer(Pointer<Void> engine);

@Native<Int32 Function(Pointer<Void>, Uint32, Uint32)>(
  symbol: 'tunner_engine_set_track_source_type',
)
external int _nativeSetTrackSourceType(
  Pointer<Void> engine,
  int trackIndex,
  int sourceType,
);

@Native<Int32 Function(Pointer<Void>, Uint32)>(
  symbol: 'tunner_engine_get_track_loop',
)
external int _nativeGetTrackLoop(Pointer<Void> engine, int trackIndex);

@Native<Int32 Function(Pointer<Void>, Float, Uint32, Float)>(
  symbol: 'tunner_engine_trigger_note',
)
external int _nativeTriggerNote(
  Pointer<Void> engine,
  double frequencyHz,
  int durationMs,
  double gain,
);

@Native<Int32 Function(Pointer<Void>)>(symbol: 'tunner_engine_stop_poly_notes')
external int _nativeStopPolyNotes(Pointer<Void> engine);

@Native<
  Int32 Function(
    Pointer<Void>,
    Uint32,
    Pointer<Float>,
    Pointer<Float>,
    Uint32,
    Uint32,
  )
>(symbol: 'tunner_engine_load_track_buffer')
external int _nativeLoadTrackBuffer(
  Pointer<Void> engine,
  int trackIndex,
  Pointer<Float> left,
  Pointer<Float> right,
  int frameCount,
  int loopEnabled,
);

@Native<Int32 Function(Pointer<Void>, Uint32, Uint32)>(
  symbol: 'tunner_engine_seek_track',
)
external int _nativeSeekTrack(
  Pointer<Void> engine,
  int trackIndex,
  int framePos,
);

@Native<
  Uint32 Function(Pointer<Float>, Uint32, Pointer<Float>, Uint32, Double)
>(symbol: 'tunner_sinc_resample_mono')
external int _nativeSincResampleMono(
  Pointer<Float> inSamples,
  int inFrames,
  Pointer<Float> outSamples,
  int maxOutFrames,
  double rateRatio,
);

@Native<
  Uint32 Function(
    Pointer<Float>,
    Uint32,
    Pointer<Float>,
    Uint32,
    Double,
    Uint32,
  )
>(symbol: 'tunner_wsola_stretch_mono')
external int _nativeWsolaStretchMono(
  Pointer<Float> inSamples,
  int inFrames,
  Pointer<Float> outSamples,
  int maxOutFrames,
  double tempoRatio,
  int sampleRate,
);

@Native<Uint32 Function()>(symbol: 'tunner_freeverb_get_comb_count')
external int _nativeFreeverbCombCount();

@Native<Uint32 Function()>(symbol: 'tunner_freeverb_get_allpass_count')
external int _nativeFreeverbAllpassCount();

@Native<
  Uint32 Function(
    Pointer<Float>,
    Uint32,
    Pointer<Float>,
    Uint32,
    Pointer<Float>,
    Uint32,
  )
>(symbol: 'tunner_fft_convolve_mono')
external int _nativeFftConvolveMono(
  Pointer<Float> signal,
  int signalLen,
  Pointer<Float> ir,
  int irLen,
  Pointer<Float> outSamples,
  int maxOutLen,
);

@Native<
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
  )
>(symbol: 'tunner_engine_play_pcm_clip')
external int _nativePlayPcmClip(
  Pointer<Void> engine,
  int trackIndex,
  int category,
  Pointer<Float> left,
  Pointer<Float> right,
  int frameCount,
  int sourceSampleRate,
  int loop,
  double gain,
  double playbackRate,
);

@Native<Int32 Function(Pointer<Void>, Uint32)>(
  symbol: 'tunner_engine_stop_clip_slot',
)
external int _nativeStopClipSlot(Pointer<Void> engine, int slotId);

@Native<Int32 Function(Pointer<Void>, Uint32)>(
  symbol: 'tunner_engine_stop_clips_by_category',
)
external int _nativeStopClipsByCategory(Pointer<Void> engine, int category);

@Native<Int32 Function(Pointer<Void>)>(symbol: 'tunner_engine_stop_all_clips')
external int _nativeStopAllClips(Pointer<Void> engine);

@Native<Int32 Function(Pointer<Void>, Uint32, Uint32)>(
  symbol: 'tunner_engine_pause_clip_slot',
)
external int _nativePauseClipSlot(Pointer<Void> engine, int slotId, int paused);

@Native<Int32 Function(Pointer<Void>, Uint32, Float)>(
  symbol: 'tunner_engine_set_clip_gain',
)
external int _nativeSetClipGain(Pointer<Void> engine, int slotId, double gain);

@Native<Int32 Function(Pointer<Void>, Uint32, Float)>(
  symbol: 'tunner_engine_set_clip_playback_rate',
)
external int _nativeSetClipPlaybackRate(
  Pointer<Void> engine,
  int slotId,
  double rate,
);

@Native<Int32 Function(Pointer<Void>, Uint32, Uint32)>(
  symbol: 'tunner_engine_seek_clip_slot',
)
external int _nativeSeekClipSlot(
  Pointer<Void> engine,
  int slotId,
  int framePos,
);

@Native<Int32 Function(Pointer<Void>, Uint32)>(
  symbol: 'tunner_engine_is_clip_slot_active',
)
external int _nativeIsClipSlotActive(Pointer<Void> engine, int slotId);

@Native<Int32 Function(Pointer<Void>)>(
  symbol: 'tunner_engine_get_active_clip_count',
)
external int _nativeGetActiveClipCount(Pointer<Void> engine);

@Native<Int32 Function(Pointer<Void>)>(
  symbol: 'tunner_engine_get_active_synth_voice_count',
)
external int _nativeGetActiveSynthVoiceCount(Pointer<Void> engine);

@Native<
  Int32 Function(
    Pointer<Uint8>,
    IntPtr,
    Pointer<Pointer<Float>>,
    Pointer<Pointer<Float>>,
    Pointer<Uint32>,
    Pointer<Uint32>,
  )
>(symbol: 'tunner_engine_decode_memory')
external int _nativeDecodeMemory(
  Pointer<Uint8> data,
  int dataSize,
  Pointer<Pointer<Float>> outLeft,
  Pointer<Pointer<Float>> outRight,
  Pointer<Uint32> outFrameCount,
  Pointer<Uint32> outSampleRate,
);

@Native<
  Int32 Function(
    Pointer<Utf8>,
    Pointer<Pointer<Float>>,
    Pointer<Pointer<Float>>,
    Pointer<Uint32>,
    Pointer<Uint32>,
  )
>(symbol: 'tunner_engine_decode_file')
external int _nativeDecodeFile(
  Pointer<Utf8> filePath,
  Pointer<Pointer<Float>> outLeft,
  Pointer<Pointer<Float>> outRight,
  Pointer<Uint32> outFrameCount,
  Pointer<Uint32> outSampleRate,
);

@Native<
  Int32 Function(
    Pointer<Utf8>,
    Pointer<Double>,
    Pointer<Uint64>,
    Pointer<Uint32>,
    Pointer<Float>,
    Uint32,
  )
>(symbol: 'tunner_engine_analyze_file_tempo')
external int _nativeAnalyzeFileTempo(
  Pointer<Utf8> filePath,
  Pointer<Double> outBpm,
  Pointer<Uint64> outDurationFrames,
  Pointer<Uint32> outSampleRate,
  Pointer<Float> outWaveform,
  int waveformCapacity,
);

@Native<Int32 Function(Pointer<Void>, Uint32, Pointer<Utf8>)>(
  symbol: 'tunner_engine_start_file_stream',
)
external int _nativeStartFileStream(
  Pointer<Void> engine,
  int trackIndex,
  Pointer<Utf8> filePath,
);

@Native<Int32 Function(Pointer<Void>, Uint32)>(
  symbol: 'tunner_engine_stop_file_stream',
)
external int _nativeStopFileStream(Pointer<Void> engine, int trackIndex);

@Native<Uint32 Function(Pointer<Void>, Uint32)>(
  symbol: 'tunner_engine_get_file_stream_state',
)
external int _nativeGetFileStreamState(Pointer<Void> engine, int trackIndex);

@Native<Int32 Function(Pointer<Void>, Uint32, Uint64)>(
  symbol: 'tunner_engine_seek_file_stream',
)
external int _nativeSeekFileStream(
  Pointer<Void> engine,
  int trackIndex,
  int frame,
);

@Native<Int32 Function(Pointer<Void>, Uint32, Uint32)>(
  symbol: 'tunner_engine_set_file_stream_loop',
)
external int _nativeSetFileStreamLoop(
  Pointer<Void> engine,
  int trackIndex,
  int enabled,
);

@Native<Void Function(Pointer<Float>)>(symbol: 'tunner_engine_free_buffer')
external void _nativeFreeBuffer(Pointer<Float> ptr);

@Native<Double Function(Pointer<Void>, Uint32)>(
  symbol: 'tunner_engine_get_clip_playhead',
)
external double _nativeGetClipPlayhead(Pointer<Void> engine, int slotId);

@Native<Uint32 Function(Pointer<Void>, Uint32)>(
  symbol: 'tunner_engine_get_clip_state',
)
external int _nativeGetClipState(Pointer<Void> engine, int slotId);

@Native<Int32 Function()>(symbol: 'tunner_engine_get_playback_device_count')
external int _nativeGetPlaybackDeviceCount();

@Native<Int32 Function(Uint32, Pointer<Utf8>, Uint32, Pointer<Utf8>, Uint32)>(
  symbol: 'tunner_engine_get_playback_device_info',
)
external int _nativeGetPlaybackDeviceInfo(
  int index,
  Pointer<Utf8> outName,
  int maxNameLen,
  Pointer<Utf8> outId,
  int maxIdLen,
);

@Native<Int32 Function()>(symbol: 'tunner_engine_get_capture_device_count')
external int _nativeGetCaptureDeviceCount();

@Native<Int32 Function(Uint32, Pointer<Utf8>, Uint32, Pointer<Utf8>, Uint32)>(
  symbol: 'tunner_engine_get_capture_device_info',
)
external int _nativeGetCaptureDeviceInfo(
  int index,
  Pointer<Utf8> outName,
  int maxNameLen,
  Pointer<Utf8> outId,
  int maxIdLen,
);

@Native<Int32 Function(Pointer<Void>, Uint32, Uint32)>(
  symbol: 'tunner_engine_reconfigure',
)
external int _nativeReconfigure(
  Pointer<Void> engine,
  int sampleRate,
  int blockSize,
);

@Native<Int32 Function(Pointer<Void>, Pointer<Utf8>)>(
  symbol: 'tunner_engine_select_output_device',
)
external int _nativeSelectOutputDevice(
  Pointer<Void> engine,
  Pointer<Utf8> deviceId,
);

@Native<Int32 Function(Pointer<Void>, Pointer<Utf8>)>(
  symbol: 'tunner_engine_select_input_device',
)
external int _nativeSelectInputDevice(
  Pointer<Void> engine,
  Pointer<Utf8> deviceId,
);

@Native<Int32 Function(Pointer<Void>, Pointer<Utf8>, Uint32)>(
  symbol: 'tunner_engine_get_selected_input_device',
)
external int _nativeGetSelectedInputDevice(
  Pointer<Void> engine,
  Pointer<Utf8> outId,
  int maxLen,
);

@Native<Int32 Function(Pointer<Void>, Uint32, Uint32)>(
  symbol: 'tunner_engine_set_split_cue',
)
external int _nativeSetSplitCue(Pointer<Void> engine, int enabled, int mask);

@Native<Int32 Function(Pointer<Void>, Pointer<Utf8>)>(
  symbol: 'tunner_engine_select_cue_output_device',
)
external int _nativeSelectCueOutputDevice(
  Pointer<Void> engine,
  Pointer<Utf8> deviceId,
);

@Native<Int32 Function(Pointer<Utf8>, Pointer<Float>, Uint32)>(
  symbol: 'tunner_engine_read_file_key_samples',
)
external int _nativeReadFileKeySamples(
  Pointer<Utf8> path,
  Pointer<Float> output,
  int capacity,
);

@Native<Int32 Function(Pointer<Void>, Uint32, Uint64, Uint64, Uint32)>(
  symbol: 'tunner_engine_set_track_loop_region',
)
external int _nativeSetTrackLoopRegion(
  Pointer<Void> engine,
  int track,
  int start,
  int end,
  int enabled,
);

@Native<
  Int32 Function(Pointer<Void>, Pointer<Float>, Pointer<Float>, Uint32, Uint32)
>(symbol: 'tunner_engine_render_offline_block')
external int _nativeRenderOfflineBlock(
  Pointer<Void> engine,
  Pointer<Float> outLeft,
  Pointer<Float> outRight,
  int frameCount,
  int trackMask,
);

@Native<
  Int32 Function(Pointer<Void>, Pointer<Utf8>, Uint64, Uint32, Uint32, Uint32)
>(symbol: 'tunner_engine_bounce_to_wav')
external int _nativeBounceToWav(
  Pointer<Void> engine,
  Pointer<Utf8> wavPath,
  int totalFrames,
  int blockFrames,
  int trackMask,
  int bitsPerSample,
);
