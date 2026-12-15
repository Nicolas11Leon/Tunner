import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/music_domain/score_tree.dart';
import 'package:tunner/core/theme/tunner_theme.dart';
import 'package:tunner/features/tuner_viewmodel.dart';
import 'package:tunner/features/workspaces/presentation/controllers/composition_workspace_controller.dart';

class _ViewModel implements TunerViewModel {
  int? lastBpm;
  int? selected;
  @override
  int get totalMeasures => 4;
  @override
  void updateBpm(int newBpm) => lastBpm = newBpm;
  @override
  void selectMeasure(int measureIndex) => selected = measureIndex;
  @override
  List<HierarchicalNote> get currentMeasureNotes => const [];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('quick commands clamp measure selection and apply tempo', () {
    final vm = _ViewModel();
    final controller = CompositionWorkspaceController(
      viewModel: vm,
      palette: TunnerThemePalette.obsidianStudio,
      onOpenLibraryModal: () {},
      onOpenMixerModal: () {},
      updateState: (callback) => callback(),
    );
    addTearDown(controller.doricoPopoverController.dispose);
    controller.isDoricoPopoverOpen = true;
    controller.doricoPopoverController.text = ' compás 99 ';
    controller.applyDoricoQuickCommand();
    expect(vm.selected, 3);
    expect(controller.isDoricoPopoverOpen, isFalse);
    expect(controller.doricoPopoverController.text, isEmpty);
    controller.doricoPopoverController.text = '112 bpm';
    controller.applyDoricoQuickCommand();
    expect(vm.lastBpm, 112);
    controller.doricoPopoverController.text = 'desconocido';
    controller.applyDoricoQuickCommand();
    expect(controller.doricoPopoverController.text, 'desconocido');
  });
}
