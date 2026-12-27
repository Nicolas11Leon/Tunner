part of 'native_audio_engine_ffi.dart';

mixin _NativeEnginePcm on _NativeEngineBindings {
  int setSplitCue({required bool enabled, required int trackMask}) {
    if (!isNativeAvailable || trackMask < 0 || trackMask >= (1 << maxTracks)) {
      return -1;
    }
    return _nativeSetSplitCue(_res.enginePtr, enabled ? 1 : 0, trackMask);
  }

  int startFileStream(int trackIndex, String filePath) {
    if (!isNativeAvailable ||
        trackIndex < 0 ||
        trackIndex >= maxTracks ||
        filePath.isEmpty ||
        _hasMiniaudioFn() != 1) {
      return -1;
    }
    final pathPtr = filePath.toNativeUtf8();
    try {
      return _startFileStreamFn(_res.enginePtr, trackIndex, pathPtr);
    } finally {
      calloc.free(pathPtr);
    }
  }

  int stopFileStream(int trackIndex) {
    if (!isNativeAvailable || trackIndex < 0 || trackIndex >= maxTracks) {
      return -1;
    }
    return _stopFileStreamFn(_res.enginePtr, trackIndex);
  }

  int fileStreamState(int trackIndex) {
    if (!isNativeAvailable || trackIndex < 0 || trackIndex >= maxTracks) {
      return 3;
    }
    return _getFileStreamStateFn(_res.enginePtr, trackIndex);
  }

  int seekFileStream(int trackIndex, int frame) {
    if (!isNativeAvailable || trackIndex < 0 || trackIndex >= maxTracks) {
      return -1;
    }
    return _seekFileStreamFn(_res.enginePtr, trackIndex, math.max(0, frame));
  }

  int setTrackLoopRegion(int trackIndex, int start, int end, bool enabled) {
    if (!isNativeAvailable ||
        trackIndex < 0 ||
        trackIndex >= maxTracks ||
        start < 0 ||
        end < start ||
        (enabled && end == start)) {
      return -1;
    }
    try {
      final setRegion = _customDylib == null
          ? _nativeSetTrackLoopRegion
          : _customDylib!.lookupFunction<
              Int32 Function(Pointer<Void>, Uint32, Uint64, Uint64, Uint32),
              int Function(Pointer<Void>, int, int, int, int)
            >('tunner_engine_set_track_loop_region');
      return setRegion(_res.enginePtr, trackIndex, start, end, enabled ? 1 : 0);
    } on ArgumentError {
      return -1;
    }
  }

  int setFileStreamLoop(int trackIndex, bool enabled) {
    if (!isNativeAvailable || trackIndex < 0 || trackIndex >= maxTracks) {
      return -1;
    }
    return _setFileStreamLoopFn(_res.enginePtr, trackIndex, enabled ? 1 : 0);
  }

  NativeFileTempoAnalysis? analyzeFileTempo(String filePath) {
    if (!isNativeAvailable || filePath.isEmpty || _hasMiniaudioFn() != 1) {
      return null;
    }
    final pathPtr = filePath.toNativeUtf8();
    final bpmPtr = calloc<Double>();
    final framesPtr = calloc<Uint64>();
    final sampleRatePtr = calloc<Uint32>();
    final waveformPtr = calloc<Float>(96 * 3);
    try {
      final result = _analyzeFileTempoFn(
        pathPtr,
        bpmPtr,
        framesPtr,
        sampleRatePtr,
        waveformPtr,
        96 * 3,
      );
      if (result < 0 || sampleRatePtr.value == 0) return null;
      return NativeFileTempoAnalysis(
        bpm: result == 1 ? bpmPtr.value : null,
        durationFrames: framesPtr.value,
        sampleRate: sampleRatePtr.value,
        waveformSummary: Float32List.fromList(waveformPtr.asTypedList(96 * 3)),
      );
    } finally {
      calloc.free(pathPtr);
      calloc.free(bpmPtr);
      calloc.free(framesPtr);
      calloc.free(sampleRatePtr);
      calloc.free(waveformPtr);
    }
  }

  int loadTrackBuffer(
    int trackIndex,
    Float32List left, {
    Float32List? right,
    bool loop = false,
  }) {
    if (!isNativeAvailable ||
        trackIndex < 0 ||
        trackIndex >= maxTracks ||
        left.isEmpty) {
      return -1;
    }
    final frames = right == null
        ? left.length
        : math.min(left.length, right.length);
    final ptrL = _ensureScratchLeft(frames);
    final ptrR = _ensureScratchRight(frames);
    ptrL.asTypedList(frames).setRange(0, frames, left);
    ptrR.asTypedList(frames).setRange(0, frames, right ?? left);
    return _loadTrackBufferFn(
      _res.enginePtr,
      trackIndex,
      ptrL,
      ptrR,
      frames,
      loop ? 1 : 0,
    );
  }

  int seekTrack(int trackIndex, int framePos) {
    if (!isNativeAvailable || trackIndex < 0 || trackIndex >= maxTracks) {
      return -1;
    }
    return _seekTrackFn(_res.enginePtr, trackIndex, math.max(0, framePos));
  }

  Float32List sincResampleMono(Float32List input, {required double rateRatio}) {
    if (!isNativeAvailable || input.isEmpty) return Float32List(0);
    final safeRate = rateRatio.clamp(0.25, 4.0);
    final maxOut = (input.length / safeRate).ceil() + 64;
    final inPtr = _ensureScratchLeft(input.length);
    final outPtr = _ensureScratchRight(maxOut);
    inPtr.asTypedList(input.length).setRange(0, input.length, input);
    final produced = _sincResampleMonoFn(
      inPtr,
      input.length,
      outPtr,
      maxOut,
      safeRate,
    );
    return Float32List.fromList(outPtr.asTypedList(produced));
  }

  Float32List wsolaStretchMono(
    Float32List input, {
    required double tempoRatio,
    int? sampleRate,
  }) {
    if (!isNativeAvailable || input.isEmpty) return Float32List(0);
    final safeTempo = tempoRatio.clamp(0.5, 2.0);
    final maxOut = (input.length / safeTempo).ceil() + 2048;
    final inPtr = _ensureScratchLeft(input.length);
    final outPtr = _ensureScratchRight(maxOut);
    inPtr.asTypedList(input.length).setRange(0, input.length, input);
    final produced = _wsolaStretchMonoFn(
      inPtr,
      input.length,
      outPtr,
      maxOut,
      safeTempo,
      sampleRate ?? this.sampleRate,
    );
    return Float32List.fromList(outPtr.asTypedList(produced));
  }

  Float32List fftConvolveMono(Float32List signal, Float32List ir) {
    if (!isNativeAvailable || signal.isEmpty || ir.isEmpty) {
      return Float32List(0);
    }
    final maxOut = signal.length + ir.length - 1;
    final sigPtr = _ensureScratchLeft(signal.length);
    final irPtr = _ensureScratchCapLeft(ir.length);
    final outPtr = _ensureScratchRight(maxOut);
    sigPtr.asTypedList(signal.length).setRange(0, signal.length, signal);
    irPtr.asTypedList(ir.length).setRange(0, ir.length, ir);
    final produced = _fftConvolveMonoFn(
      sigPtr,
      signal.length,
      irPtr,
      ir.length,
      outPtr,
      maxOut,
    );
    return Float32List.fromList(outPtr.asTypedList(produced));
  }

  int writeTrackPcm(int trackIndex, Float32List left, Float32List right) {
    if (!isNativeAvailable || trackIndex < 0 || trackIndex >= maxTracks) {
      return -1;
    }
    final frames = left.length < right.length ? left.length : right.length;
    if (frames <= 0) return 0;

    final ptrL = _ensureScratchLeft(frames);
    final ptrR = _ensureScratchRight(frames);
    ptrL.asTypedList(frames).setRange(0, frames, left);
    ptrR.asTypedList(frames).setRange(0, frames, right);
    return _writeTrackPcmFn(_res.enginePtr, trackIndex, ptrL, ptrR, frames);
  }

  int readCapturePcm(Float32List leftOut, Float32List rightOut, int maxFrames) {
    if (!isNativeAvailable || maxFrames <= 0) return -1;
    final limit = [
      maxFrames,
      leftOut.length,
      rightOut.length,
    ].reduce((a, b) => a < b ? a : b);
    if (limit <= 0) return 0;

    final ptrL = _ensureScratchLeft(limit);
    final ptrR = _ensureScratchRight(limit);
    final readCount = _readCapturePcmFn(_res.enginePtr, ptrL, ptrR, limit);
    if (readCount > 0) {
      leftOut.setRange(0, readCount, ptrL.asTypedList(readCount));
      rightOut.setRange(0, readCount, ptrR.asTypedList(readCount));
    }
    return readCount;
  }

  @override
  int setMasterCaptureEnabled(bool enabled) {
    if (!isNativeAvailable) return -1;
    return _setMasterCapFn(_res.enginePtr, enabled ? 1 : 0);
  }

  @override
  int readMasterCapturePcm(
    Float32List leftOut,
    Float32List rightOut,
    int maxFrames,
  ) {
    if (!isNativeAvailable || maxFrames <= 0) return -1;
    final limit = [
      maxFrames,
      leftOut.length,
      rightOut.length,
    ].reduce((a, b) => a < b ? a : b);
    if (limit <= 0) return 0;

    final ptrL = _ensureScratchLeft(limit);
    final ptrR = _ensureScratchRight(limit);
    final readCount = _readMasterPcmFn(_res.enginePtr, ptrL, ptrR, limit);
    if (readCount > 0) {
      leftOut.setRange(0, readCount, ptrL.asTypedList(readCount));
      rightOut.setRange(0, readCount, ptrR.asTypedList(readCount));
    }
    return readCount;
  }

  /// Pinta un bloque del grafo en el hilo que llama.
  ///
  /// Devuelve `-4`, sin tocar el grafo ni los búferes, si el dispositivo está en
  /// marcha: su hilo ya pinta este grafo y el estado admite un solo hilo.
  int renderBlock({
    required Float32List leftOut,
    required Float32List rightOut,
    Float32List? captureLeftIn,
    Float32List? captureRightIn,
    int? frameCount,
  }) {
    if (!isNativeAvailable) return -1;
    final frames =
        frameCount ??
        (leftOut.length < rightOut.length ? leftOut.length : rightOut.length);
    if (frames <= 0 || leftOut.length < frames || rightOut.length < frames) {
      return -1;
    }

    final outL = _ensureScratchLeft(frames);
    final outR = _ensureScratchRight(frames);
    Pointer<Float> capL = nullptr;
    Pointer<Float> capR = nullptr;
    if (captureLeftIn != null &&
        captureRightIn != null &&
        captureLeftIn.length >= frames &&
        captureRightIn.length >= frames) {
      capL = _ensureScratchCapLeft(frames);
      capR = _ensureScratchCapRight(frames);
      capL.asTypedList(frames).setRange(0, frames, captureLeftIn);
      capR.asTypedList(frames).setRange(0, frames, captureRightIn);
    }

    final rc = _renderBlockPlanarFn(
      _res.enginePtr,
      capL,
      capR,
      outL,
      outR,
      frames,
    );
    if (rc == 0) {
      leftOut.setRange(0, frames, outL.asTypedList(frames));
      rightOut.setRange(0, frames, outR.asTypedList(frames));
    }
    return rc;
  }

  /// Variante intercalada de [renderBlock], con los mismos códigos de error.
  int renderBlockInterleaved({
    required Float32List stereoOut,
    Float32List? captureIn,
    required int frameCount,
  }) {
    if (!isNativeAvailable ||
        frameCount <= 0 ||
        stereoOut.length < frameCount * 2) {
      return -1;
    }
    // La función nativa es la misma que usa el dispositivo, así que el rechazo
    // solo puede hacerse aquí.
    if (isDuplexRunning) return -4;
    final outPtr = _ensureScratchInterleavedOut(frameCount * 2);
    Pointer<Float> capPtr = nullptr;
    if (captureIn != null && captureIn.length >= frameCount * 2) {
      capPtr = _ensureScratchInterleavedIn(frameCount * 2);
      capPtr.asTypedList(frameCount * 2).setRange(0, frameCount * 2, captureIn);
    }
    _renderBlockFn(_res.enginePtr, capPtr, outPtr, frameCount);
    stereoOut.setRange(0, frameCount * 2, outPtr.asTypedList(frameCount * 2));
    return 0;
  }

  @override
  int renderOfflineBlock({
    required Float32List leftOut,
    required Float32List rightOut,
    int? frameCount,
    int trackMask = 0,
  }) {
    if (!isNativeAvailable || trackMask < 0) return -1;
    final frames =
        frameCount ??
        (leftOut.length < rightOut.length ? leftOut.length : rightOut.length);
    if (frames <= 0 || leftOut.length < frames || rightOut.length < frames) {
      return -1;
    }

    final outL = _ensureScratchLeft(frames);
    final outR = _ensureScratchRight(frames);
    final rc = _renderOfflineBlockFn(
      _res.enginePtr,
      outL,
      outR,
      frames,
      trackMask,
    );
    if (rc == 0) {
      leftOut.setRange(0, frames, outL.asTypedList(frames));
      rightOut.setRange(0, frames, outR.asTypedList(frames));
    }
    return rc;
  }

  @override
  int bounceToWav({
    required String wavPath,
    required int totalFrames,
    int blockFrames = 0,
    int trackMask = 0,
    WavSampleFormat format = WavSampleFormat.ieeeFloat32,
  }) {
    if (!isNativeAvailable ||
        wavPath.isEmpty ||
        totalFrames <= 0 ||
        blockFrames < 0 ||
        trackMask < 0) {
      return -1;
    }
    final pathPtr = wavPath.toNativeUtf8();
    try {
      return _bounceToWavFn(
        _res.enginePtr,
        pathPtr,
        totalFrames,
        blockFrames,
        trackMask,
        format.bitsPerSample,
      );
    } finally {
      calloc.free(pathPtr);
    }
  }

  TunnerEngineMetersSnapshot readMeters() {
    if (!isNativeAvailable || _res.metersCopyBuf == null) {
      return TunnerEngineMetersSnapshot(
        sequence: 0,
        processedFrames: 0,
        callbackCount: 0,
        commandQueueDropped: 0,
        captureOverruns: 0,
        masterPeakL: 0.0,
        masterPeakR: 0.0,
        masterRmsL: 0.0,
        masterRmsR: 0.0,
        masterPeakDbL: -120.0,
        masterPeakDbR: -120.0,
        limiterGainReductionDb: 0.0,
        trackPeaks: List<double>.filled(kTunnerEngineMaxTracks, 0.0),
        busPeaks: List<double>.filled(kTunnerEngineMaxBuses, 0.0),
      );
    }
    final buf = _res.metersCopyBuf!;
    _readMetersFn(_res.enginePtr, buf);
    return TunnerEngineMetersSnapshot.fromStruct(buf.ref);
  }

  @override
  AudioEngineLatencyMetrics? readLatencyMetrics() {
    final info = _res.latencyInfoCopyBuf;
    if (!isNativeAvailable || info == null) return null;
    if (_readLatencyInfoFn(_res.enginePtr, info) != 0) return null;
    final value = info.ref;
    return AudioEngineLatencyMetrics(
      configuredSampleRate: value.configuredSampleRate,
      configuredBlockFrames: value.configuredBlockFrames,
      playbackSampleRate: value.playbackAvailable == 1
          ? value.playbackSampleRate
          : null,
      playbackPeriodFrames: value.playbackAvailable == 1
          ? value.playbackPeriodFrames
          : null,
    );
  }

  DecodedAudioResult? decodeAudioMemory(Uint8List bytes) {
    if (!isNativeAvailable || bytes.isEmpty) return null;
    final dataPtr = calloc<Uint8>(bytes.length);
    for (int i = 0; i < bytes.length; i++) {
      dataPtr[i] = bytes[i];
    }
    final outLeftPtr = calloc<Pointer<Float>>();
    final outRightPtr = calloc<Pointer<Float>>();
    final outFrameCountPtr = calloc<Uint32>();
    final outSampleRatePtr = calloc<Uint32>();

    try {
      final res = _decodeMemoryFn(
        dataPtr,
        bytes.length,
        outLeftPtr,
        outRightPtr,
        outFrameCountPtr,
        outSampleRatePtr,
      );
      if (res != 0) return null;

      final frameCount = outFrameCountPtr.value;
      final sampleRate = outSampleRatePtr.value;
      final leftPtr = outLeftPtr.value;
      final rightPtr = outRightPtr.value;

      if (frameCount == 0 || leftPtr == nullptr || rightPtr == nullptr) {
        if (leftPtr != nullptr) _freeBufferFn(leftPtr);
        if (rightPtr != nullptr) _freeBufferFn(rightPtr);
        return null;
      }

      final leftList = Float32List(frameCount);
      final rightList = Float32List(frameCount);
      for (int i = 0; i < frameCount; i++) {
        leftList[i] = leftPtr[i];
        rightList[i] = rightPtr[i];
      }

      _freeBufferFn(leftPtr);
      _freeBufferFn(rightPtr);

      return DecodedAudioResult(
        left: leftList,
        right: rightList,
        sampleRate: sampleRate,
        channels: 2,
      );
    } finally {
      calloc.free(dataPtr);
      calloc.free(outLeftPtr);
      calloc.free(outRightPtr);
      calloc.free(outFrameCountPtr);
      calloc.free(outSampleRatePtr);
    }
  }

  DecodedAudioResult? decodeAudioFile(String filePath) {
    if (!isNativeAvailable || filePath.isEmpty) return null;
    final pathPtr = filePath.toNativeUtf8();
    final outLeftPtr = calloc<Pointer<Float>>();
    final outRightPtr = calloc<Pointer<Float>>();
    final outFrameCountPtr = calloc<Uint32>();
    final outSampleRatePtr = calloc<Uint32>();

    try {
      final res = _decodeFileFn(
        pathPtr,
        outLeftPtr,
        outRightPtr,
        outFrameCountPtr,
        outSampleRatePtr,
      );
      if (res != 0) return null;

      final frameCount = outFrameCountPtr.value;
      final sampleRate = outSampleRatePtr.value;
      final leftPtr = outLeftPtr.value;
      final rightPtr = outRightPtr.value;

      if (frameCount == 0 || leftPtr == nullptr || rightPtr == nullptr) {
        if (leftPtr != nullptr) _freeBufferFn(leftPtr);
        if (rightPtr != nullptr) _freeBufferFn(rightPtr);
        return null;
      }

      final leftList = Float32List(frameCount);
      final rightList = Float32List(frameCount);
      for (int i = 0; i < frameCount; i++) {
        leftList[i] = leftPtr[i];
        rightList[i] = rightPtr[i];
      }

      _freeBufferFn(leftPtr);
      _freeBufferFn(rightPtr);

      return DecodedAudioResult(
        left: leftList,
        right: rightList,
        sampleRate: sampleRate,
        channels: 2,
      );
    } finally {
      calloc.free(pathPtr);
      calloc.free(outLeftPtr);
      calloc.free(outRightPtr);
      calloc.free(outFrameCountPtr);
      calloc.free(outSampleRatePtr);
    }
  }

  Pointer<Float> _ensureScratchLeft(int frames) {
    if (_res.scratchLeft == null || _res.scratchLeftCap < frames) {
      if (_res.scratchLeft != null) calloc.free(_res.scratchLeft!);
      _res.scratchLeft = calloc<Float>(frames);
      _res.scratchLeftCap = frames;
    }
    return _res.scratchLeft!;
  }

  Pointer<Float> _ensureScratchRight(int frames) {
    if (_res.scratchRight == null || _res.scratchRightCap < frames) {
      if (_res.scratchRight != null) calloc.free(_res.scratchRight!);
      _res.scratchRight = calloc<Float>(frames);
      _res.scratchRightCap = frames;
    }
    return _res.scratchRight!;
  }

  Pointer<Float> _ensureScratchCapLeft(int frames) {
    if (_res.scratchCapLeft == null || _res.scratchCapLeftCap < frames) {
      if (_res.scratchCapLeft != null) calloc.free(_res.scratchCapLeft!);
      _res.scratchCapLeft = calloc<Float>(frames);
      _res.scratchCapLeftCap = frames;
    }
    return _res.scratchCapLeft!;
  }

  Pointer<Float> _ensureScratchCapRight(int frames) {
    if (_res.scratchCapRight == null || _res.scratchCapRightCap < frames) {
      if (_res.scratchCapRight != null) calloc.free(_res.scratchCapRight!);
      _res.scratchCapRight = calloc<Float>(frames);
      _res.scratchCapRightCap = frames;
    }
    return _res.scratchCapRight!;
  }

  Pointer<Float> _ensureScratchInterleavedIn(int samples) {
    if (_res.scratchInterleavedIn == null ||
        _res.scratchInterleavedInCap < samples) {
      if (_res.scratchInterleavedIn != null) {
        calloc.free(_res.scratchInterleavedIn!);
      }
      _res.scratchInterleavedIn = calloc<Float>(samples);
      _res.scratchInterleavedInCap = samples;
    }
    return _res.scratchInterleavedIn!;
  }

  Pointer<Float> _ensureScratchInterleavedOut(int samples) {
    if (_res.scratchInterleavedOut == null ||
        _res.scratchInterleavedOutCap < samples) {
      if (_res.scratchInterleavedOut != null) {
        calloc.free(_res.scratchInterleavedOut!);
      }
      _res.scratchInterleavedOut = calloc<Float>(samples);
      _res.scratchInterleavedOutCap = samples;
    }
    return _res.scratchInterleavedOut!;
  }
}
