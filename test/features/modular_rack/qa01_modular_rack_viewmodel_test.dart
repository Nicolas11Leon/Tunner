import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/file_system/domain/i_platform_file_gateway.dart';
import 'package:tunner/features/modular_rack/domain/rack_module_entity.dart';
import 'package:tunner/features/modular_rack/domain/module_connection.dart';
import 'package:tunner/features/modular_rack/domain/signal_type.dart';
import 'package:tunner/features/modular_rack/domain/port_id.dart';
import 'package:tunner/features/modular_rack/domain/atomic_signal_event.dart';
import 'package:tunner/features/modular_rack/presentation/modular_rack_viewmodel.dart';
import 'package:tunner/features/project_format/domain/patchbay_routing_connection.dart';
import 'package:tunner/features/project_format/domain/tunner_project_package.dart';
import 'package:tunner/features/project_format/domain/tunner_tool_preset.dart';
import 'package:tunner/features/instrument/domain/universal_instrument_definition.dart';
import 'package:tunner/features/instrument/domain/instrument_customization_profile.dart';

final class _Gateway extends NoOpPlatformFileGateway {
  @override
  Future<PlatformPickedFile?> pickFile({
    List<String>? allowedExtensions,
  }) async {
    return PlatformPickedFile(
      name: 'session.tunner',
      path: '/tmp/session.tunner',
    );
  }
}

void main() {
  group('QA-01 ModularRackViewModel user flows', () {
    test(
      'resolves module IDs, aliases, and unknown values deterministically',
      () {
        expect(
          ModularRackViewModel.resolveModuleType(null),
          RackModuleType.strobeTuner,
        );
        expect(
          ModularRackViewModel.resolveModuleType('  '),
          RackModuleType.strobeTuner,
        );
        for (final type in RackModuleType.values) {
          expect(ModularRackViewModel.resolveModuleType(type.code), type);
          expect(ModularRackViewModel.resolveModuleType(type.name), type);
          expect(ModularRackViewModel.resolveModuleType(type.icon), type);
        }
        expect(
          ModularRackViewModel.resolveModuleType('space drone'),
          RackModuleType.harmonicDrone,
        );
        expect(
          ModularRackViewModel.resolveModuleType('tempo clock'),
          RackModuleType.metronome,
        );
        expect(
          ModularRackViewModel.resolveModuleType('chord scan'),
          RackModuleType.chordAnalyzer,
        );
        expect(
          ModularRackViewModel.resolveModuleType('acoustic spectrogram'),
          RackModuleType.spectrogram,
        );
        expect(
          ModularRackViewModel.resolveModuleType('sheet score'),
          RackModuleType.scoreNotation,
        );
        expect(
          ModularRackViewModel.resolveModuleType('vocal auto tune'),
          RackModuleType.vocalAutoTune,
        );
        expect(
          ModularRackViewModel.resolveModuleType('dj decks'),
          RackModuleType.djConsole,
        );
        expect(
          ModularRackViewModel.resolveModuleType('stem mix'),
          RackModuleType.stemMixer,
        );
        expect(
          ModularRackViewModel.resolveModuleType('audio recorder'),
          RackModuleType.practiceRecorder,
        );
        expect(
          ModularRackViewModel.resolveModuleType('lesson studio'),
          RackModuleType.guidedLessons,
        );
        expect(
          ModularRackViewModel.resolveModuleType('ear intervals'),
          RackModuleType.earTrainer,
        );
        expect(
          ModularRackViewModel.resolveModuleType('mystery instrument'),
          RackModuleType.strobeTuner,
        );
      },
    );

    test('loads all named presets and links their canonical ports', () {
      final viewModel = ModularRackViewModel();
      addTearDown(viewModel.dispose);

      viewModel.loadPreset('calentamiento');
      expect(viewModel.activeModules.map((m) => m.moduleType), [
        RackModuleType.strobeTuner,
        RackModuleType.harmonicDrone,
        RackModuleType.metronome,
      ]);
      expect(viewModel.signalBus.activeConnections, isEmpty);

      viewModel.loadPreset('transcripcion_partitura');
      expect(viewModel.activeModules.map((m) => m.moduleType), [
        RackModuleType.strobeTuner,
        RackModuleType.scoreNotation,
        RackModuleType.metronome,
      ]);
      expect(viewModel.signalBus.activeConnections, hasLength(1));
      expect(
        viewModel.signalBus.activeConnections.single.sourcePort.id,
        'pitch_out',
      );
      expect(
        viewModel.signalBus.activeConnections.single.destinationPort?.id,
        'pitch_in',
      );

      viewModel.loadPreset('produccion_vocal');
      expect(viewModel.activeModules.map((m) => m.moduleType), [
        RackModuleType.vocalAutoTune,
        RackModuleType.practiceRecorder,
        RackModuleType.spectrogram,
      ]);
      expect(
        viewModel.signalBus.activeConnections.single.sourcePort.id,
        'tuned_out',
      );
      expect(
        viewModel.signalBus.activeConnections.single.destinationPort?.id,
        'audio_in',
      );

      viewModel.loadPreset('unknown');
      expect(viewModel.activeModules, hasLength(4));
      expect(
        viewModel.activeModules.first.moduleType,
        RackModuleType.strobeTuner,
      );
    });

    test(
      'dispatches calibration, audio, and master transport to active nodes',
      () {
        final viewModel = ModularRackViewModel();
        addTearDown(viewModel.dispose);

        viewModel.updateCustomization(
          InstrumentCustomizationProfile.defaultFor(
            UniversalInstrumentDefinition.classicalGuitar,
          ).copyWith(referencePitchA4: 442.0),
        );
        final tuner =
            viewModel.signalBus.registeredNodes[viewModel
                    .activeModules
                    .first
                    .moduleId]
                as StandardRackNode;
        expect(tuner.lastCalibratedA4Hz, 442.0);
        expect(
          tuner.lastTemperamentName,
          viewModel.customization.temperament.name,
        );
        expect(viewModel.lastReferenceA4Hz, 442.0);

        viewModel.signalBus.broadcastGlobalSignal(
          const AudioPcmEvent(
            eventId: 'qa-audio-frame',
            sourcePort: ModularRackViewModel.masterAudioInputPort,
            timestampMicros: 42,
            samples: [0.5, -0.5],
            sampleRate: 48000,
            rmsLevel: 0.5,
          ),
        );
        expect(viewModel.audioCaptureFrameCount, 2);
        expect(viewModel.lastPcmRms, 0.5);
        expect(tuner.lastPcmSamples, [0.5, -0.5]);

        viewModel.signalBus.broadcastGlobalSignal(
          const ClockTickEvent(
            eventId: 'qa-clock-tick',
            sourcePort: ModularRackViewModel.masterClockOutputPort,
            timestampMicros: 43,
            tickIndex: 3,
            beatsPerBar: 4,
            bpm: 108,
            tickDurationMs: 138.89,
          ),
        );
        expect(viewModel.lastProcessedBpm, 108);
        expect(viewModel.lastTickIndex, 3);

        viewModel.signalBus.broadcastGlobalSignal(
          const PitchDetectionEvent(
            eventId: 'qa-pitch-event',
            sourcePort: ModularRackViewModel.masterPitchOutputPort,
            timestampMicros: 44,
            frequencyHz: 440,
            noteName: 'A4',
            centsOffset: 2,
            clarity: 0.99,
            amplitude: 0.8,
          ),
        );
        expect(viewModel.lastDetectedPitchHz, 440);
        expect(viewModel.lastDetectedNoteName, 'A4');

        viewModel.toggleMasterSession();
        expect(viewModel.isSessionRunning, isTrue);
        final metronome =
            viewModel.signalBus.registeredNodes[viewModel
                    .activeModules[1]
                    .moduleId]
                as StandardRackNode;
        expect(metronome.lastTransportCommand, TransportCommand.play);
        viewModel.toggleMasterRecording();
        expect(viewModel.isRecording, isTrue);
        viewModel.signalBus.broadcastGlobalSignal(
          const TransportControlEvent(
            eventId: 'qa-pause-event',
            sourcePort: PortId(
              id: 'transport_out',
              displayName: 'Transporte',
              signalType: SignalType.transportControl,
              direction: PortDirection.output,
              ownerModuleId: 'master_console',
            ),
            timestampMicros: 45,
            command: TransportCommand.pause,
          ),
        );
        expect(metronome.lastTransportCommand, TransportCommand.pause);
        viewModel.signalBus.broadcastGlobalSignal(
          const TransportControlEvent(
            eventId: 'qa-rewind-event',
            sourcePort: PortId(
              id: 'transport_out',
              displayName: 'Transporte',
              signalType: SignalType.transportControl,
              direction: PortDirection.output,
              ownerModuleId: 'master_console',
            ),
            timestampMicros: 46,
            command: TransportCommand.rewind,
          ),
        );
        expect(metronome.lastTransportCommand, TransportCommand.rewind);
        viewModel.stopMasterSession();
        expect(viewModel.isSessionRunning, isFalse);
        expect(viewModel.isRecording, isFalse);
        expect(metronome.lastTransportCommand, TransportCommand.stop);
      },
    );

    test('inserts, renames, reorders, powers, and removes modules safely', () {
      final viewModel = ModularRackViewModel();
      addTearDown(viewModel.dispose);

      final inserted = viewModel.insertModuleAt(
        RackModuleType.earTrainer,
        -20,
        customTitle: '  Intervalos  ',
        autoConnectPatchbay: false,
      );
      expect(viewModel.activeModules.first, same(inserted));
      expect(inserted.title, 'Intervalos');
      expect(inserted.orderIndex, 0);

      viewModel.renameModule(inserted.moduleId, ' Ensayo auditivo ');
      expect(viewModel.activeModules.first.title, 'Ensayo auditivo');
      viewModel.renameModule(inserted.moduleId, '   ');
      expect(viewModel.activeModules.first.title, 'Ensayo auditivo');

      viewModel.toggleViewMode(inserted.moduleId);
      expect(viewModel.activeModules.first.viewMode, ModuleViewMode.compact);
      viewModel.toggleModulePower(inserted.moduleId);
      expect(viewModel.activeModules.first.isPoweredOn, isFalse);
      viewModel.toggleModulePower(inserted.moduleId);
      expect(viewModel.activeModules.first.isPoweredOn, isTrue);

      final lastId = viewModel.activeModules.last.moduleId;
      viewModel.reorderModules(viewModel.activeModules.length - 1, 0);
      expect(viewModel.activeModules.first.moduleId, lastId);
      expect(viewModel.activeModules.map((m) => m.orderIndex), [0, 1, 2, 3, 4]);
      viewModel.removeModule('does-not-exist');
      expect(viewModel.activeModules, hasLength(5));
      viewModel.removeModule(inserted.moduleId);
      expect(
        viewModel.activeModules.any((m) => m.moduleId == inserted.moduleId),
        isFalse,
      );
      expect(viewModel.activeModules.map((m) => m.orderIndex), [0, 1, 2, 3]);
    });

    test('shuts down each module subsystem when its final node is removed', () {
      final viewModel = ModularRackViewModel();
      addTearDown(viewModel.dispose);

      for (final module in [...viewModel.activeModules]) {
        viewModel.removeModule(module.moduleId);
      }
      expect(viewModel.activeModules, isEmpty);

      for (final type in RackModuleType.values) {
        final module = viewModel.insertModuleAt(
          type,
          viewModel.activeModules.length,
          autoConnectPatchbay: false,
        );
        viewModel.removeModule(module.moduleId);
      }
      expect(viewModel.activeModules, isEmpty);
      expect(viewModel.signalBus.registeredNodes, isEmpty);
    });

    test(
      'creates and restores projects while ignoring invalid stored routes',
      () {
        final source = ModularRackViewModel();
        final restored = ModularRackViewModel();
        addTearDown(source.dispose);
        addTearDown(restored.dispose);

        source.loadPreset('transcripcion_partitura');
        source.connectPorts(
          source.activeModules.first.outputPorts.single,
          source.activeModules[1].inputPorts.first,
          broadcast: true,
        );
        final package = source.createProjectPackage(
          projectName: 'Prueba de Cobertura',
          author: 'QA',
          notes: 'Rutas y módulos reales',
        );
        expect(package.projectName, 'Prueba de Cobertura');
        expect(package.tools, hasLength(3));
        expect(package.patchConnections, hasLength(2));

        restored.loadProjectPackage(package);
        expect(restored.activeModules.map((m) => m.moduleType), [
          RackModuleType.strobeTuner,
          RackModuleType.scoreNotation,
          RackModuleType.metronome,
        ]);
        expect(restored.signalBus.activeConnections, hasLength(2));
        expect(
          restored.signalBus.activeConnections.any(
            (c) => c.scope == ConnectionScope.broadcast,
          ),
          isTrue,
        );

        final withInvalidRoutes = TunnerProjectPackage(
          projectId: 'invalid-route-case',
          projectName: 'Invalid route case',
          tools: package.tools,
          patchConnections: [
            ...package.patchConnections,
            const PatchbayRoutingConnection(
              connectionId: 'missing-source',
              sourceModuleId: 'missing',
              sourcePortId: 'pitch_out',
              signalType: SignalType.pitchEvents,
            ),
            const PatchbayRoutingConnection(
              connectionId: 'missing-destination',
              sourceModuleId: 'mod_strobe_tuner_0',
              sourcePortId: 'pitch_out',
              destinationModuleId: 'mod_score_notation_1',
              destinationPortId: 'no-such-port',
              signalType: SignalType.pitchEvents,
            ),
          ],
          createdAtMicros: 1,
          updatedAtMicros: 1,
        );
        restored.loadProjectPackage(withInvalidRoutes);
        expect(restored.signalBus.activeConnections, hasLength(2));
      },
    );

    test('exports, imports, and saves standalone tool presets', () async {
      final viewModel = ModularRackViewModel(fileGateway: _Gateway());
      addTearDown(viewModel.dispose);

      final moduleId = viewModel.activeModules.first.moduleId;
      viewModel.renameModule(moduleId, 'Afinador de concierto');
      final preset = viewModel.exportToolPreset(moduleId);
      expect(preset.customTitle, 'Afinador de concierto');
      await expectLater(
        viewModel.exportToolPresetToFile(moduleId),
        completion('${moduleId}_preset.tnt'),
      );
      viewModel.importToolPreset(
        const TunnerToolPreset(
          moduleTypeCode: 'metronome',
          customTitle: 'Metrónomo Importado',
          defaultViewMode: 'compact',
          savedAtMicros: 1,
        ),
      );
      expect(viewModel.activeModules.last.moduleType, RackModuleType.metronome);
      expect(viewModel.activeModules.last.viewMode, ModuleViewMode.compact);
      await expectLater(
        viewModel.pickAndLoadProject(),
        completion('session.tunner'),
      );
      await expectLater(
        viewModel.pickAndImportToolPreset(),
        completion('session.tunner'),
      );
      expect(viewModel.activeModules, hasLength(1));
      expect(viewModel.activeModules.single.title, 'Blank Preset');
    });

    test(
      'instrument selection refreshes customization and disposed VM is inert',
      () {
        final viewModel = ModularRackViewModel();
        viewModel.selectInstrument(UniversalInstrumentDefinition.fluteConcert);
        expect(
          viewModel.activeInstrument,
          UniversalInstrumentDefinition.fluteConcert,
        );
        expect(
          viewModel.customization.instrument,
          UniversalInstrumentDefinition.fluteConcert,
        );
        expect(viewModel.customization, isA<InstrumentCustomizationProfile>());
        viewModel.dispose();
        expect(() => viewModel.notifyListeners(), returnsNormally);
        expect(() => viewModel.dispose(), returnsNormally);
      },
    );
  });
}
