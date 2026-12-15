import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/dj_console/domain/dj_cue_routing_port.dart';
import 'package:tunner/features/dj_console/domain/memory_dj_deck_audio_player.dart';
import 'package:tunner/features/dj_console/presentation/dj_console_view_model.dart';

class _CuePlayer extends MemoryDjDeckAudioPlayer
    implements IDjCueRoutingPlayer {
  @override
  final bool supportsSplitCue;
  final List<({bool enabled, bool a, bool b})> routes = [];
  _CuePlayer({this.supportsSplitCue = true});

  @override
  void setSplitCue({
    required bool enabled,
    required bool cueA,
    required bool cueB,
  }) {
    routes.add((enabled: enabled, a: cueA, b: cueB));
  }
}

void main() {
  test('Split-Cue publishes selection and restores stereo on disposal', () {
    final player = _CuePlayer();
    final vm = DjConsoleViewModel(deckAudioPlayer: player);
    vm.toggleCueMonitor('B');
    vm.toggleSplitCue();
    expect(player.routes.last, (enabled: true, a: false, b: true));
    vm.toggleCueMonitor('A');
    expect(player.routes.last, (enabled: true, a: true, b: true));
    vm.dispose();
    expect(player.routes.last.enabled, isFalse);
  });

  test('Split-Cue stays disabled without a native route', () {
    final player = _CuePlayer(supportsSplitCue: false);
    final vm = DjConsoleViewModel(deckAudioPlayer: player);
    expect(vm.supportsSplitCue, isFalse);
    vm.toggleSplitCue();
    expect(vm.cueMonitor.isSplitCueActive, isFalse);
    vm.dispose();
  });
}
