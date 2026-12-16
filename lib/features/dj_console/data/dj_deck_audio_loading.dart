part of 'dj_deck_audio_service.dart';

extension _DjDeckAudioLoading on DjDeckAudioService {
  Future<void> _loadDeckTrackInternal(
    String deckId, {
    String? filePath,
    Uint8List? wavBytes,
    String? title,
    double? bpm,
    bool loop = false,
  }) async {
    final isDeckA = deckId.toUpperCase() == 'A';
    final trackIdx = _trackIndexFor(deckId);
    if (isDeckA) {
      _loopA = loop;
    } else {
      _loopB = loop;
    }

    final g = _graphEngine;
    final bool useGraph = g != null && g.isNativeAvailable;
    Uint8List? bytesForGraph = wavBytes;

    if (useGraph) {
      final wasStreaming = isDeckA ? _streamingA : _streamingB;
      if (wasStreaming) {
        g.stopFileStream(trackIdx);
        if (isDeckA) {
          _streamingA = false;
        } else {
          _streamingB = false;
        }
      }
      if (filePath != null &&
          filePath.isNotEmpty &&
          await File(filePath).exists()) {
        final file = File(filePath);
        final streamResult = g.startFileStream(trackIdx, file.path);
        if (streamResult == 0) {
          if (isDeckA) {
            _streamingA = true;
            _sampleRateA = g.sampleRate;
          } else {
            _streamingB = true;
            _sampleRateB = g.sampleRate;
          }
          g.setTrackLoop(trackIdx, loop);
          g.setTrackMute(trackIdx, !isDeckPlaying(deckId));
          return;
        }
        final fileBytes = await file.length();
        if (fileBytes > DjDeckAudioService._maxBufferedFallbackBytes) {
          throw StateError(
            'No se pudo iniciar el stream nativo de la pista local '
            '($streamResult); se evita cargar el archivo completo en memoria.',
          );
        }
        bytesForGraph = await file.readAsBytes();
      }
      if (filePath != null && filePath.isNotEmpty) {
        if (bytesForGraph == null) {
          try {
            final file = File(filePath);
            if (await file.exists()) {
              bytesForGraph = await file.readAsBytes();
            } else {
              _logger.warning(
                'DjDeckAudioService',
                'No existe la ruta de audio para el grafo ($deckId): $filePath',
              );
            }
          } catch (error, stackTrace) {
            _logger.warning(
              'DjDeckAudioService',
              'No se pudo leer la ruta de audio para el grafo ($deckId): $filePath',
              error: error,
              stackTrace: stackTrace,
            );
          }
        }
      } else if (wavBytes != null && wavBytes.isNotEmpty) {
        bytesForGraph = wavBytes;
      } else {
        await _ensureDemoGrooveLoaded(isDeckA);
        bytesForGraph = isDeckA ? _demoGrooveABytes : _demoGrooveBBytes;
      }

      var loadedIntoGraph = false;
      if (bytesForGraph != null) {
        try {
          var decoded = OfflineWavDecoder.decode(bytesForGraph);
          if (decoded.samples.isEmpty) {
            final ext = inferDjCompressedExtension(
              filePath,
              title,
              bytesForGraph,
            );
            if (ext != null &&
                _audioTranscoder.isSupportedCompressedExtension(ext)) {
              final targetSr = g.sampleRate;
              final transcoded = await _audioTranscoder.transcodeToWav16BitPcm(
                bytesForGraph,
                fileExtension: ext,
                targetSampleRate: targetSr,
                channels: 2,
              );
              if (transcoded != null && transcoded.isNotEmpty) {
                bytesForGraph = transcoded;
                decoded = OfflineWavDecoder.decode(bytesForGraph);
              }
            }
          }
          if (decoded.samples.isNotEmpty) {
            final left = Float32List(decoded.frameCount);
            final right = Float32List(decoded.frameCount);
            final ch0 = decoded.channelSamples.first;
            for (int i = 0; i < decoded.frameCount; i++) {
              left[i] = ch0[i];
            }
            if (decoded.channelSamples.length > 1) {
              final ch1 = decoded.channelSamples[1];
              for (int i = 0; i < decoded.frameCount; i++) {
                right[i] = ch1[i];
              }
            } else {
              for (int i = 0; i < decoded.frameCount; i++) {
                right[i] = ch0[i];
              }
            }
            if (isDeckA) {
              _sampleRateA = decoded.sampleRate;
            } else {
              _sampleRateB = decoded.sampleRate;
            }
            g.loadTrackBuffer(trackIdx, left, right: right, loop: loop);
            g.setTrackLoop(trackIdx, loop);
            g.setTrackMute(trackIdx, !isDeckPlaying(deckId));
            loadedIntoGraph = true;
          }
        } catch (error, stackTrace) {
          _logger.warning(
            'DjDeckAudioService',
            'Falló la decodificación/carga de audio en el grafo ($deckId).',
            error: error,
            stackTrace: stackTrace,
          );
        }
      }
      if (!loadedIntoGraph) {
        _logger.warning(
          'DjDeckAudioService',
          'El deck $deckId quedará silenciado porque el grafo no recibió audio válido.',
        );
        g.setTrackMute(trackIdx, true);
        g.loadTrackBuffer(trackIdx, Float32List(0), right: Float32List(0));
      }
    } else {
      final channel = isDeckA ? _channelA : _channelB;
      if (filePath != null && filePath.isNotEmpty) {
        await channel.loadSource(filePath: filePath, loop: loop, title: title);
      } else if (wavBytes != null && wavBytes.isNotEmpty) {
        await channel.loadSource(bytes: wavBytes, loop: loop, title: title);
      } else {
        await _ensureDemoGrooveLoaded(isDeckA);
        final defaultBytes = isDeckA ? _demoGrooveABytes : _demoGrooveBBytes;
        if (defaultBytes != null) {
          await channel.loadSource(
            bytes: defaultBytes,
            loop: loop,
            title: 'Studio Groove',
          );
        }
      }
    }
  }
}
