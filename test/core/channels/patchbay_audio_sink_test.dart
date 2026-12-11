import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/channels/domain/i_patchbay_audio_sink.dart';
import 'package:tunner/core/channels/domain/studio_patchbay_routing_service.dart';

class RecordingSink implements IPatchbayAudioSink {
  RecordingSink(this.isNativeAvailable);
  @override
  final bool isNativeAvailable;
  final calls = <String>[];
  @override
  void setTrackRouteBus(int track, int bus) => calls.add('route:$track:$bus');
  @override
  void setBusGainDb(int bus, double gainDb) =>
      calls.add('busGain:$bus:$gainDb');
  @override
  void setTrackGainDb(int track, double gainDb) =>
      calls.add('trackGain:$track:$gainDb');
  @override
  void setBusMute(int bus, bool muted) => calls.add('busMute:$bus:$muted');
  @override
  void setTrackMute(int track, bool muted) =>
      calls.add('trackMute:$track:$muted');
  @override
  void setChannelRouting(String channelId, String target) =>
      calls.add('matrix:$channelId:$target');
}

void main() {
  test('gain and mute reach native audio and matrix', () {
    final sink = RecordingSink(true);
    final service = StudioPatchbayRoutingService(
      audioSink: sink,
      headless: true,
    );
    service.setChannelGain('canal_a', 1);
    service.toggleChannelMute('canal_a');
    expect(sink.calls, [
      'busGain:0:0.0',
      'trackGain:0:0.0',
      'matrix:canal_a:master',
      'busMute:0:true',
      'trackMute:0:true',
      'matrix:canal_a:mute',
    ]);
    service.dispose();
  });
  test('unavailable engine still updates matrix', () {
    final sink = RecordingSink(false);
    final service = StudioPatchbayRoutingService(
      audioSink: sink,
      headless: true,
    );
    service.toggleChannelMute('canal_a');
    expect(sink.calls, ['matrix:canal_a:mute']);
    service.dispose();
  });
}
