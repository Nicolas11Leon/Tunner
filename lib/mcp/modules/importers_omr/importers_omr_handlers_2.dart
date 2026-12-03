import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import '../../../core/audio/domain/offline_wav_decoder.dart';
import '../../../features/mixer/domain/mixer_track_entity.dart';
import '../../../features/sheet_music/domain/score_tree.dart';
import '../../../features/song_library/domain/song_package_entity.dart';
import '../../../features/transcription/domain/live_transcription_engine.dart';
import '../../../features/transcription/domain/polyphonic_transcription_engine.dart';
import '../../../features/transcription/domain/unified_transcription_pipeline.dart';
import '../../../features/universal_importer/domain/canonical_pitch_notation_codec.dart';
import '../../protocol/mcp_error_codes.dart';
import '../../protocol/mcp_primitives.dart';
import 'importers_omr_context.dart';

class ImportersOmrMcpHandlers2 {
  final ImportersOmrMcpContext ctx;

  const ImportersOmrMcpHandlers2(this.ctx);

  Future<McpToolResult> handleTranscribeAudio(Map<String, dynamic> args) async {
    final bytes = await loadInputBytes(
      filePath: args['wavPath'] as String?,
      contentBase64: args['wavBase64'] as String?,
      textContent: null,
    );
    if (bytes == null || bytes.isEmpty) {
      return McpToolResult.error(
        'Provide WAV audio via "wavPath" or "wavBase64".',
      );
    }

    try {
      OfflineWavDecoder.validateStrict(bytes, allowExtendedPcmBitDepths: true);
    } on FormatException catch (e) {
      return McpToolResult.error('Invalid or truncated WAV file: ${e.message}');
    }

    final rawMode = args['mode'] as String?;
    final mode = rawMode == null
        ? TranscriptionSourceMode.instrument
        : TranscriptionSourceProfile.tryParse(rawMode);
    if (mode == null) {
      return McpToolResult.error(
        'Invalid mode "$rawMode". Expected one of: voice, hum, whistle, instrument.',
      );
    }

    final int? forcedBpm = (args['bpm'] as num?)?.toInt().clamp(20, 320);
    final double a4Ref = ((args['a4ReferenceHz'] as num?)?.toDouble() ?? 440.0)
        .clamp(350.0, 500.0);
    final ts =
        ImportersOmrMcpContext.parseTimeSignature(
          args['timeSignature'] as String?,
        ) ??
        TimeSignature.commonTime44;
    final title = (args['title'] as String?)?.trim().isNotEmpty == true
        ? (args['title'] as String).trim()
        : 'Audio Transcription (${mode.name})';
    final allowTriplets = args['allowTriplets'] as bool? ?? false;
    final confidenceThreshold = (args['confidenceThreshold'] as num?)
        ?.toDouble()
        .clamp(0.0, 1.0);
    final loadAsActive = args['loadAsActive'] as bool? ?? true;

    final pipeline = UnifiedTranscriptionPipeline(allowTriplets: allowTriplets);
    final UnifiedTranscriptionResult result;
    try {
      result = pipeline.transcribeWavBytes(
        wavBytes: bytes,
        title: title,
        bpm: forcedBpm,
        timeSignature: ts,
        a4Ref: a4Ref,
        mode: mode,
        confidenceThreshold: confidenceThreshold,
      );
    } on FormatException catch (e) {
      return McpToolResult.error('Failed to transcribe WAV file: ${e.message}');
    }

    if (result.totalNotes == 0) {
      return McpToolResult.error(
        'No pitched musical notes could be transcribed in "${mode.name}" mode (audio is silent, unpitched, or outside mode frequency range).',
        details: {
          'mode': mode.name,
          'totalMeasures': result.score.totalMeasures,
          'totalNotes': 0,
        },
      );
    }

    String? scoreId;
    if (loadAsActive) {
      scoreId = ctx.facade.scoreSession.allocateScoreId(prefix: 'transcribe');
      ctx.facade.setActiveScore(
        result.score,
        scoreId: scoreId,
        transitionLabel: 'tunner_transcribe_audio',
      );
    }

    final notesList = <Map<String, dynamic>>[];
    int noteIdx = 0;
    for (final seg in result.segments) {
      if (!seg.isPitched) continue;
      notesList.add({
        'index': noteIdx++,
        'noteName': seg.noteName,
        'midiNumber': seg.midiNumber,
        'pitchHz': double.parse(seg.pitchHz.toStringAsFixed(2)),
        'startMs': seg.startMs,
        'endMs': seg.endMs,
        'durationMs': seg.durationMs.round(),
        'averageAbsCents': double.parse(seg.averageAbsCents.toStringAsFixed(2)),
        'confidence': double.parse(seg.confidence.toStringAsFixed(3)),
        'isUncertain': seg.isUncertain,
        if (seg.uncertaintyReason != null)
          'uncertaintyReason': seg.uncertaintyReason,
      });
    }

    final uncertainList = result.uncertainSpans
        .map((span) => span.toMap())
        .toList(growable: false);

    final summaryPayload = {
      'hasResult': true,
      'format': 'AudioWAV',
      'mode': mode.name,
      'title': result.score.title,
      'bpm': result.score.baseBpm,
      'estimatedBpm': result.estimatedBpm,
      'bpmWasAutoEstimated': forcedBpm == null,
      'estimatedKey': result.estimatedKey,
      'totalMeasures': result.score.totalMeasures,
      'totalNotes': result.totalNotes,
      'averageConfidence': double.parse(
        result.averageConfidence.toStringAsFixed(3),
      ),
      'uncertainCount': uncertainList.length,
      'summary': result.summary,
      'loadedAsActive': loadAsActive,
      'scoreId': ?scoreId,
    };
    ctx.lastImportResult = summaryPayload;

    return McpToolResult.json({
      ...summaryPayload,
      'notes': notesList,
      'uncertainSpans': uncertainList,
      'score': result.score.toMap(),
    });
  }

  Future<McpToolResult> handleTranscribeFrames(
    Map<String, dynamic> args,
  ) async {
    final mode = (args['mode'] as String?)?.trim().toLowerCase();
    if (mode != 'monophonic' && mode != 'polyphonic') {
      return McpToolResult.error(
        'Parameter "mode" must be "monophonic" or "polyphonic".',
      );
    }

    final bpm = ((args['bpm'] as num?)?.toInt() ?? 120).clamp(20, 300);
    final ts =
        ImportersOmrMcpContext.parseTimeSignature(
          args['timeSignature'] as String?,
        ) ??
        TimeSignature.commonTime44;
    final title = (args['title'] as String?)?.trim().isNotEmpty == true
        ? (args['title'] as String).trim()
        : 'Frame Transcription';
    final loadAsActive = args['loadAsActive'] as bool? ?? true;

    final rawFrames = args['frames'];
    if (rawFrames is! List || rawFrames.isEmpty) {
      return McpToolResult.error(
        'Parameter "frames" must be a non-empty array.',
      );
    }

    final seedPackage = SongPackage(
      id: 'frames_${DateTime.now().microsecondsSinceEpoch}',
      title: title,
      composer: 'Tunner Frame Transcriber',
      genre: MusicGenre.contemporary,
      difficulty: SongDifficulty.intermediate,
      defaultBpm: bpm,
      tracks: const [
        AudioTrack(
          id: 'transcribed_track',
          title: 'Transcribed Track',
          instrumentIcon: 'mic',
          volume: 1.0,
        ),
      ],
      score: HierarchicalScore(
        title: title,
        baseBpm: bpm,
        measures: [
          MeasureEntity(
            index: 0,
            timeSignature: ts,
            notes: [
              HierarchicalNote.rest(startTick: 0, durationTicks: ts.totalTicks),
            ],
          ),
        ],
      ),
    );

    SongPackage resultPackage = seedPackage;
    if (mode == 'monophonic') {
      final engine = LiveTranscriptionEngine();
      engine.start(initialPackage: seedPackage, bpm: bpm);
      for (final raw in rawFrames) {
        if (raw is! Map<String, dynamic>) continue;
        final frameDur = ((raw['frameDurationMs'] as num?)?.toDouble() ?? 20.0)
            .clamp(1.0, 2000.0);
        final noteName = (raw['noteName'] as String?)?.trim() ?? '--';
        final clarity = (raw['clarity'] as num?)?.toDouble() ?? 0.95;
        final freq =
            (raw['frequencyHz'] as num?)?.toDouble() ??
            (noteName != '--'
                ? CanonicalPitchNotationCodec.midiToFrequency(
                    CanonicalPitchNotationCodec.parseOrDefault(
                      noteName,
                    ).midiNumber,
                  )
                : 0.0);
        engine.processPitchFrame(
          frequencyHz: freq,
          clarity: clarity,
          noteName: noteName,
          frameDurationMs: frameDur,
          isOnset: raw['isOnset'] as bool? ?? false,
          energyRms: (raw['energyRms'] as num?)?.toDouble(),
        );
      }
      resultPackage = engine.stop() ?? seedPackage;
    } else {
      final engine = PolyphonicTranscriptionEngine();
      engine.start(initialPackage: seedPackage, bpm: bpm);
      for (final raw in rawFrames) {
        if (raw is! Map<String, dynamic>) continue;
        final frameDur = ((raw['frameDurationMs'] as num?)?.toDouble() ?? 20.0)
            .clamp(1.0, 2000.0);
        final rawNoteNames = raw['noteNames'];
        final noteNames = rawNoteNames is List
            ? rawNoteNames.map((e) => e.toString().trim()).toList()
            : <String>[];
        final energyRms = (raw['energyRms'] as num?)?.toDouble() ?? 0.2;
        engine.processPolyphonicFrame(
          noteNames: noteNames,
          energyRms: energyRms,
          frameDurationMs: frameDur,
        );
      }
      resultPackage = engine.stop() ?? seedPackage;
    }

    final score = resultPackage.score;
    if (loadAsActive) {
      final framesId = ctx.facade.scoreSession.allocateScoreId(
        prefix: 'frames',
      );
      ctx.facade.setActiveScore(
        score,
        scoreId: framesId,
        composer: resultPackage.composer,
        songPackage: resultPackage.copyWith(id: framesId, score: score),
        transitionLabel: 'tunner_transcribe_frames',
      );
    }

    int totalNotes = 0;
    for (final m in score.measures) {
      totalNotes += m.notes.where((n) => !n.isRest).length;
    }

    final summary = {
      'hasResult': true,
      'format': 'Frames($mode)',
      'title': score.title,
      'bpm': score.baseBpm,
      'totalMeasures': score.totalMeasures,
      'totalNotes': totalNotes,
      'warnings': const <String>[],
      'loadedAsActive': loadAsActive,
    };
    ctx.lastImportResult = summary;

    return McpToolResult.json({...summary, 'score': score.toMap()});
  }

  Future<McpToolResult> handlePitchConvert(Map<String, dynamic> args) async {
    final noteName = (args['noteName'] as String?)?.trim();
    final midiInput = (args['midiNumber'] as num?)?.toInt();
    final freqInput = (args['frequencyHz'] as num?)?.toDouble();
    final a4Ref = ((args['a4Ref'] as num?)?.toDouble() ?? 440.0).clamp(
      350.0,
      500.0,
    );
    final preferFlats = args['preferFlats'] as bool? ?? false;

    ParsedPitchNotation? parsed;
    int? midi;

    if (noteName != null && noteName.isNotEmpty) {
      parsed = CanonicalPitchNotationCodec.parse(noteName);
      if (parsed == null) {
        return McpToolResult.error('Invalid note name: "$noteName".');
      }
      midi = parsed.midiNumber;
    } else if (midiInput != null) {
      if (midiInput < 0 || midiInput > 127) {
        return McpToolResult.error('midiNumber must be between 0 and 127.');
      }
      midi = midiInput;
      final solfege = CanonicalPitchNotationCodec.midiToSolfege(
        midi,
        preferFlats: preferFlats,
      );
      parsed = CanonicalPitchNotationCodec.parse(solfege);
    } else if (freqInput != null) {
      midi = CanonicalPitchNotationCodec.frequencyToMidi(
        freqInput,
        a4Ref: a4Ref,
      );
      if (midi == null) {
        return McpToolResult.error('Invalid frequencyHz: $freqInput.');
      }
      final solfege = CanonicalPitchNotationCodec.midiToSolfege(
        midi,
        preferFlats: preferFlats,
      );
      parsed = CanonicalPitchNotationCodec.parse(solfege);
    } else {
      return McpToolResult.error(
        'Provide at least one of "noteName", "midiNumber", or "frequencyHz".',
      );
    }

    final frequencyHz = CanonicalPitchNotationCodec.midiToFrequency(
      midi,
      a4Ref: a4Ref,
    );

    return McpToolResult.json({
      'solfegeName':
          parsed?.solfegeName ??
          CanonicalPitchNotationCodec.midiToSolfege(
            midi,
            preferFlats: preferFlats,
          ),
      'englishName':
          parsed?.englishName ??
          CanonicalPitchNotationCodec.midiToEnglish(
            midi,
            preferFlats: preferFlats,
          ),
      'midiNumber': midi,
      'frequencyHz': double.parse(frequencyHz.toStringAsFixed(5)),
      'a4Ref': a4Ref,
      if (parsed != null) 'step': parsed.step,
      if (parsed != null) 'solfegeBase': parsed.solfegeBase,
      if (parsed != null) 'alter': parsed.alter,
      if (parsed != null) 'octave': parsed.octave,
    });
  }

  Future<Uint8List?> loadInputBytes({
    required String? filePath,
    required String? contentBase64,
    required String? textContent,
  }) async {
    if (filePath != null && filePath.trim().isNotEmpty) {
      final resolved = ctx.facade.pathGuard.resolvePath(filePath.trim());
      final file = File(resolved);
      if (!await file.exists()) {
        throw McpException.fileNotFound(
          'File not found in workspace: $filePath',
        );
      }
      return file.readAsBytes();
    }
    if (contentBase64 != null && contentBase64.trim().isNotEmpty) {
      try {
        return base64Decode(contentBase64.trim());
      } on FormatException {
        throw const McpException.invalidParams('Invalid base64 payload.');
      }
    }
    if (textContent != null && textContent.isNotEmpty) {
      return Uint8List.fromList(utf8.encode(textContent));
    }
    return null;
  }
}
