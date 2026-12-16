import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/navigation/presentation/controllers/main_shell_context.dart';
import 'package:tunner/features/navigation/presentation/controllers/main_shell_file_actions.dart';
import 'package:tunner/features/tuner/presentation/tuner_viewmodel.dart';

void main() {
  test('shell command parsers enforce BPM and reference-pitch ranges', () {
    final viewModel = TunerViewModel();
    addTearDown(viewModel.dispose);
    var updates = 0;
    final context = MainShellContext(
      getContext: () => throw StateError('A widget context is not needed'),
      isMounted: () => true,
      updateState: (callback) {
        updates++;
        callback();
      },
    )..currentIndex = 0;
    final actions = MainShellFileActions(context);

    actions.parseAndSetBpm('bpm 128', viewModel);
    expect(viewModel.bpm, 128);

    actions.parseAndSetBpm('bpm 29', viewModel);
    expect(viewModel.isMetronomePlaying, isTrue);
    actions.parseAndSetBpm('bpm 301', viewModel);
    expect(viewModel.isMetronomePlaying, isFalse);
    actions.parseAndSetBpm('bpm invalid', viewModel);
    expect(viewModel.isMetronomePlaying, isTrue);

    actions.parseAndSetPitch('pitch 442', viewModel);
    expect(viewModel.referencePitch, 442);
    actions.parseAndSetPitch('pitch 379', viewModel);
    expect(viewModel.referencePitch, 442);
    actions.parseAndSetPitch('pitch invalid', viewModel);
    expect(viewModel.referencePitch, 442);

    actions.onAudioMatrixChanged();
    expect(updates, 1);

    actions.navigateToTab(5);
    expect(context.currentIndex, 5);
    actions.navigateToTab(-1);
    expect(context.currentIndex, 5);
    actions.navigateToTab(999);
    expect(context.currentIndex, 5);
    expect(updates, 2);
  });
}
