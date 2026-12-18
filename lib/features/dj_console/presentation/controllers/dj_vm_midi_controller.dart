import 'dart:async';
import '../../domain/dj_action.dart';
import '../../domain/dj_midi_input_service.dart';
import '../../domain/dj_midi_mapping_entity.dart';
import '../../domain/dj_midi_message.dart';
import '../../domain/i_dj_midi_device_port.dart';
import '../../domain/i_dj_midi_profile_persistence_service.dart';
import 'dj_vm_context.dart';
import 'dj_vm_deck_transport_controller.dart';
import 'dj_vm_hardware_input_controller.dart';
import 'dj_vm_mixer_fx_controller.dart';

/// Controller managing external USB MIDI devices, MIDI Learn capture,
/// conflict resolution, and persistent controller profiles for [DjConsoleViewModel].
class DjVmMidiController {
  final DjVmContext ctx;
  final DjVmMixerFxController mixerFx;
  final DjVmDeckTransportController deckTransport;
  final DjVmHardwareInputController hardwareInput;
  final IDjMidiDevicePort devicePort;
  final IDjMidiProfilePersistenceService persistenceService;
  final DjMidiInputService inputService;

  StreamSubscription<List<DjMidiDeviceInfo>>? _devicesSub;
  List<DjMidiDeviceInfo> availableDevices = const [];
  List<DjMidiProfileEntity> savedProfiles =
      DjMidiProfileEntity.factoryProfiles();
  double? _lastAbsJogA;
  double? _lastAbsJogB;
  bool _isDisposed = false;

  DjVmMidiController({
    required this.ctx,
    required this.mixerFx,
    required this.deckTransport,
    required this.hardwareInput,
    required this.devicePort,
    required this.persistenceService,
    DjMidiInputService? inputService,
  }) : inputService =
           inputService ??
           DjMidiInputService(
             devicePort: devicePort,
             profile: DjMidiProfileEntity.genericDjController(),
           ) {
    this.inputService.onActionTriggered = _onActionTriggered;
    this.inputService.onContinuousChanged = applyContinuousParam;
    this.inputService.onProfileChanged = _onProfileChanged;
    this.inputService.onStateChanged = _notify;
    _devicesSub = devicePort.devicesChanged.listen((devices) {
      availableDevices = devices;
      _notify();
    });
  }

  DjMidiProfileEntity get activeProfile => inputService.profile;
  bool get isLearnModeActive => inputService.isLearnModeActive;
  DjAction? get pendingLearnAction => inputService.pendingLearnAction;
  DjMidiContinuousParam? get pendingLearnContinuousParam =>
      inputService.pendingLearnContinuousParam;
  DjMidiMessage? get lastCapturedMessage => inputService.lastCapturedMessage;
  DjMidiConflict? get pendingConflict => inputService.pendingConflict;
  List<DjMidiDeviceInfo> get connectedDevices =>
      availableDevices.where((d) => d.isConnected).toList();

  Future<void> init() async {
    try {
      final active = await persistenceService.loadActiveProfile();
      final all = await persistenceService.loadAllProfiles();
      final devices = await devicePort.listDevices();
      if (_isDisposed || ctx.isDisposed) return;
      inputService.setProfile(active);
      savedProfiles = all.isEmpty ? DjMidiProfileEntity.factoryProfiles() : all;
      availableDevices = devices;
      _notify();
    } catch (e, st) {
      ctx.logger.warning(
        'DjVmMidiController',
        'Error inicializando MIDI USB: $e',
        error: e,
        stackTrace: st,
      );
    }
  }

  Future<void> refreshDevices() async {
    availableDevices = await devicePort.listDevices();
    _notify();
  }

  Future<bool> connectDevice(String deviceId) async {
    final ok = await devicePort.connectDevice(deviceId);
    availableDevices = await devicePort.listDevices();
    if (ok) {
      await syncLedFeedback();
    }
    _notify();
    return ok;
  }

  Future<void> disconnectDevice(String deviceId) async {
    await devicePort.disconnectDevice(deviceId);
    availableDevices = await devicePort.listDevices();
    _notify();
  }

  Future<void> selectProfile(DjMidiProfileEntity profile) async {
    inputService.setProfile(profile);
    await persistenceService.saveActiveProfile(profile);
    savedProfiles = await persistenceService.loadAllProfiles();
    await syncLedFeedback();
    _notify();
  }

  Future<void> saveProfileAs(String name, {String? deviceName}) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    final id =
        'midi_${trimmed.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_')}';
    final custom = activeProfile.copyWith(
      id: id,
      name: trimmed,
      deviceName: deviceName ?? activeProfile.deviceName,
    );
    inputService.setProfile(custom);
    await persistenceService.saveActiveProfile(custom);
    savedProfiles = await persistenceService.loadAllProfiles();
    _notify();
  }

  Future<void> deleteProfile(String profileId) async {
    await persistenceService.deleteProfile(profileId);
    savedProfiles = await persistenceService.loadAllProfiles();
    final active = await persistenceService.loadActiveProfile();
    inputService.setProfile(active);
    _notify();
  }

  Future<void> resetToDefault() async {
    await persistenceService.resetToDefault();
    final active = await persistenceService.loadActiveProfile();
    savedProfiles = await persistenceService.loadAllProfiles();
    inputService.setProfile(active);
    _notify();
  }

  void startLearnAction(
    DjAction action, {
    DjMidiControlMode mode = DjMidiControlMode.momentary,
  }) {
    inputService.startLearnForAction(action, mode: mode);
  }

  void startLearnContinuous(
    DjMidiContinuousParam param, {
    DjMidiControlMode? mode,
    DjMidiRelativeEncoding relativeEncoding =
        DjMidiRelativeEncoding.twosComplement,
  }) {
    inputService.startLearnForContinuousParam(
      param,
      mode: mode,
      relativeEncoding: relativeEncoding,
    );
  }

  void cancelLearn() => inputService.cancelLearn();

  void resolveConflict(DjMidiConflictResolution resolution) {
    inputService.resolveConflict(resolution);
  }

  void unbindControl(
    String controlKey, {
    DjAction? action,
    DjMidiContinuousParam? param,
  }) {
    inputService.removeBinding(controlKey, action: action, param: param);
  }

  bool injectMidiMessage(DjMidiMessage message) =>
      inputService.handleMidiMessage(message);

  bool injectRawMidiBytes(List<int> bytes, {String deviceId = 'default'}) =>
      inputService.handleRawMidiBytes(bytes, deviceId: deviceId);

  void _onActionTriggered(DjAction action) {
    hardwareInput.executeAction(action);
    unawaited(syncLedFeedback());
  }

  void _onProfileChanged(DjMidiProfileEntity profile) {
    unawaited(persistenceService.saveActiveProfile(profile));
  }

  void applyContinuousParam(
    DjMidiContinuousParam param,
    double value, {
    required bool isRelative,
  }) {
    switch (param) {
      case DjMidiContinuousParam.deckAVolume:
        deckTransport.setDeckVolume('A', value);
        break;
      case DjMidiContinuousParam.deckBVolume:
        deckTransport.setDeckVolume('B', value);
        break;
      case DjMidiContinuousParam.masterVolume:
        mixerFx.setMasterVolume(value);
        break;
      case DjMidiContinuousParam.crossfader:
        mixerFx.setCrossfaderPosition(value * 2.0 - 1.0);
        break;
      case DjMidiContinuousParam.deckAPitch:
        ctx.orchestrator.setPitchMultiplier(
          'A',
          (0.84 + value * 0.32).clamp(0.5, 2.0),
        );
        ctx.syncDeckPlaybackRate('A');
        _notify();
        break;
      case DjMidiContinuousParam.deckBPitch:
        ctx.orchestrator.setPitchMultiplier(
          'B',
          (0.84 + value * 0.32).clamp(0.5, 2.0),
        );
        ctx.syncDeckPlaybackRate('B');
        _notify();
        break;
      case DjMidiContinuousParam.deckAFilter:
        mixerFx.setChannelFilter('A', value * 2.0 - 1.0);
        break;
      case DjMidiContinuousParam.deckBFilter:
        mixerFx.setChannelFilter('B', value * 2.0 - 1.0);
        break;
      case DjMidiContinuousParam.deckAEqLow:
        mixerFx.setEqGains('A', low: value * 1.5);
        break;
      case DjMidiContinuousParam.deckAEqMid:
        mixerFx.setEqGains('A', mid: value * 1.5);
        break;
      case DjMidiContinuousParam.deckAEqHigh:
        mixerFx.setEqGains('A', high: value * 1.5);
        break;
      case DjMidiContinuousParam.deckBEqLow:
        mixerFx.setEqGains('B', low: value * 1.5);
        break;
      case DjMidiContinuousParam.deckBEqMid:
        mixerFx.setEqGains('B', mid: value * 1.5);
        break;
      case DjMidiContinuousParam.deckBEqHigh:
        mixerFx.setEqGains('B', high: value * 1.5);
        break;
      case DjMidiContinuousParam.deckAJog:
        final delta = isRelative
            ? value * 0.08
            : (_lastAbsJogA == null ? 0.0 : (value - _lastAbsJogA!) * 6.0);
        _lastAbsJogA = isRelative ? _lastAbsJogA : value;
        if (delta != 0.0) {
          deckTransport.scratchDeck('A', delta);
        }
        break;
      case DjMidiContinuousParam.deckBJog:
        final delta = isRelative
            ? value * 0.08
            : (_lastAbsJogB == null ? 0.0 : (value - _lastAbsJogB!) * 6.0);
        _lastAbsJogB = isRelative ? _lastAbsJogB : value;
        if (delta != 0.0) {
          deckTransport.scratchDeck('B', delta);
        }
        break;
      case DjMidiContinuousParam.deckATrim:
        hardwareInput.setTrim('A', value * 2.0);
        break;
      case DjMidiContinuousParam.deckBTrim:
        hardwareInput.setTrim('B', value * 2.0);
        break;
    }
  }

  /// Sends LED illumination feedback to connected USB MIDI controllers.
  Future<void> syncLedFeedback() async {
    final connected = connectedDevices;
    if (connected.isEmpty) return;
    final lit = ctx.activeLitActions;
    for (final binding in activeProfile.bindings) {
      final action = binding.discreteAction;
      if (action == null) continue;
      final isLit = lit.contains(action);
      final msg = DjMidiMessage.fromControlKey(
        binding.controlKey,
        value: isLit ? 127 : 0,
      );
      if (msg == null) continue;
      for (final dev in connected) {
        await devicePort.sendFeedback(dev.id, msg);
      }
    }
  }

  void _notify() {
    if (!_isDisposed && !ctx.isDisposed) {
      ctx.notifyListeners();
    }
  }

  void dispose() {
    if (_isDisposed) return;
    _isDisposed = true;
    unawaited(_devicesSub?.cancel());
    inputService.dispose();
    devicePort.dispose();
  }
}
