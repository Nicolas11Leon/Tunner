import '../../../core/dsl/domain/studio_os_audio_event.dart';
import 'dsl_terminal_context.dart';

class DslTerminalMcpHandlers {
  final DslTerminalMcpContext ctx;

  const DslTerminalMcpHandlers(this.ctx);

  Map<String, dynamic> eventToJson(StudioOsAudioEvent event) {
    final payload = <String, dynamic>{};
    if (event is StudioOsTempoEvent) {
      payload['bpm'] = event.bpm;
    } else if (event is StudioOsChannelDeclaredEvent) {
      payload['channelName'] = event.channelName;
    } else if (event is StudioOsConnectionEvent) {
      payload['source'] = event.source;
      payload['destination'] = event.destination;
    } else if (event is StudioOsParameterEvent) {
      payload['target'] = event.target;
      payload['parameter'] = event.parameter;
      payload['value'] = event.value;
      if (event.unit != null) payload['unit'] = event.unit;
    } else if (event is StudioOsNoteEvent) {
      payload['pitch'] = event.pitch;
      payload['frequencyHz'] = event.frequencyHz;
      payload['midiNote'] = event.midiNote;
      payload['durationFraction'] = event.durationFraction;
      payload['velocity'] = event.velocity;
      payload['scheduledOffsetMs'] = event.scheduledOffsetMs;
      payload['durationMs'] = event.durationMs;
    } else if (event is StudioOsChordEvent) {
      payload['pitches'] = event.pitches;
      payload['frequenciesHz'] = event.frequenciesHz;
      payload['midiNotes'] = event.midiNotes;
      payload['durationFraction'] = event.durationFraction;
      payload['velocity'] = event.velocity;
      payload['scheduledOffsetMs'] = event.scheduledOffsetMs;
      payload['durationMs'] = event.durationMs;
    } else if (event is StudioOsRestEvent) {
      payload['durationFraction'] = event.durationFraction;
      payload['scheduledOffsetMs'] = event.scheduledOffsetMs;
      payload['durationMs'] = event.durationMs;
    } else if (event is StudioOsTransportEvent) {
      payload['action'] = event.action;
    }

    return {
      'type': event.eventType,
      'timestampMicroseconds': event.timestampMicroseconds,
      'payload': payload,
    };
  }
}
