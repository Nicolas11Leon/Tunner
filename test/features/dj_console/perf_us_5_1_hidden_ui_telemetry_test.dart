import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/dj_console/presentation/dj_console_view_model.dart';
import 'package:tunner/features/media_vault/presentation/media_vault_viewmodel.dart';

void main() {
  group('PERF-US-5.1 hidden UI telemetry', () {
    test(
      'DJ suppresses hidden snapshots and publishes when visible again',
      () async {
        final viewModel = DjConsoleViewModel();
        var telemetryEmissions = 0;
        viewModel.telemetryNotifier.addListener(() => telemetryEmissions++);
        viewModel.setUiTelemetryVisible(false);

        viewModel.playDeck('A');
        expect(viewModel.isTickerActive, isTrue);
        await Future<void>.delayed(const Duration(milliseconds: 80));
        expect(telemetryEmissions, 0);

        viewModel.setUiTelemetryVisible(true);
        expect(telemetryEmissions, 1);
        viewModel.pauseDeck('A');
        expect(viewModel.isTickerActive, isFalse);
        viewModel.dispose();
      },
    );

    test(
      'Media Vault advances internally while hidden and syncs on visibility',
      () async {
        final viewModel = MediaVaultViewModel();
        var playheadEmissions = 0;
        viewModel.playheadMsNotifier.addListener(() => playheadEmissions++);
        viewModel.setUiTelemetryVisible(false);
        viewModel.togglePlayback();

        await Future<void>.delayed(const Duration(milliseconds: 80));
        expect(viewModel.isPlaying, isTrue);
        expect(viewModel.playheadMs, greaterThan(0));
        expect(playheadEmissions, 0);

        viewModel.setUiTelemetryVisible(true);
        expect(playheadEmissions, 1);
        expect(viewModel.playheadMsNotifier.value, viewModel.playheadMs);
        viewModel.stopPlayback();
        expect(viewModel.playheadMs, 0);
        viewModel.dispose();
      },
    );
  });
}
