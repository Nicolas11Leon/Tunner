import 'dart:async';
import 'dj_action.dart';
import 'dj_midi_mapping_entity.dart';
import 'dj_midi_message.dart';
import 'i_dj_midi_device_port.dart';

/// Callback when a mapped discrete DJ action is triggered by MIDI input.
typedef DjMidiActionCallback = void Function(DjAction action);

/// Callback when a mapped continuous parameter is updated by a MIDI fader, knob, or jog.
typedef DjMidiContinuousCallback =
    void Function(
      DjMidiContinuousParam param,
      double value, {
      required bool isRelative,
    });

/// Callback when a MIDI message is captured during MIDI Learn mode.
typedef DjMidiLearnCapturedCallback =
    void Function(
      DjMidiMessage message,
      DjMidiBinding? appliedBinding,
      DjMidiConflict? conflict,
    );

/// Processes external USB MIDI messages, 14-bit CC/PitchBend pairs, MIDI Learn,
/// conflict resolution, and dispatches DJ deck/mixer actions.
class DjMidiInputService {
  DjMidiProfileEntity _profile;
  final IDjMidiDevicePort? devicePort;
  StreamSubscription<DjMidiMessage>? _portSubscription;

  DjMidiActionCallback? onActionTriggered;
  DjMidiContinuousCallback? onContinuousChanged;
  DjMidiLearnCapturedCallback? onMidiLearned;
  void Function(DjMidiProfileEntity profile)? onProfileChanged;
  void Function()? onStateChanged;

  // MIDI Learn state
  bool _isLearnModeActive = false;
  DjAction? _pendingLearnAction;
  DjMidiContinuousParam? _pendingLearnContinuousParam;
  DjMidiControlMode? _pendingLearnMode;
  DjMidiRelativeEncoding _pendingRelativeEncoding =
      DjMidiRelativeEncoding.twosComplement;
  DjMidiMessage? _lastCapturedMessage;
  DjMidiConflict? _pendingConflict;

  // 14-bit CC MSB cache keyed by "channel:msbCc"
  final Map<String, int> _msbCache = {};
  // Toggle latch states keyed by controlKey
  final Map<String, bool> _toggleStates = {};

  final _messageStreamController = StreamController<DjMidiMessage>.broadcast();
  bool _isDisposed = false;

  DjMidiInputService({
    DjMidiProfileEntity? profile,
    this.devicePort,
    this.onActionTriggered,
    this.onContinuousChanged,
    this.onMidiLearned,
    this.onProfileChanged,
    this.onStateChanged,
  }) : _profile = profile ?? DjMidiProfileEntity.genericDjController() {
    if (devicePort != null) {
      _portSubscription = devicePort!.incomingMessages.listen(
        handleMidiMessage,
      );
    }
  }

  DjMidiProfileEntity get profile => _profile;
  bool get isLearnModeActive => _isLearnModeActive;
  DjAction? get pendingLearnAction => _pendingLearnAction;
  DjMidiContinuousParam? get pendingLearnContinuousParam =>
      _pendingLearnContinuousParam;
  DjMidiMessage? get lastCapturedMessage => _lastCapturedMessage;
  DjMidiConflict? get pendingConflict => _pendingConflict;
  Stream<DjMidiMessage> get midiMessages => _messageStreamController.stream;

  void setProfile(DjMidiProfileEntity newProfile) {
    _profile = newProfile;
    _msbCache.clear();
    _toggleStates.clear();
    onStateChanged?.call();
  }

  /// Starts MIDI Learn capture mode for a discrete DJ button/pad action.
  void startLearnForAction(
    DjAction action, {
    DjMidiControlMode mode = DjMidiControlMode.momentary,
  }) {
    _isLearnModeActive = true;
    _pendingLearnAction = action;
    _pendingLearnContinuousParam = null;
    _pendingLearnMode = mode;
    _pendingConflict = null;
    onStateChanged?.call();
  }

  /// Starts MIDI Learn capture mode for a continuous fader, knob, or jog wheel.
  void startLearnForContinuousParam(
    DjMidiContinuousParam param, {
    DjMidiControlMode? mode,
    DjMidiRelativeEncoding relativeEncoding =
        DjMidiRelativeEncoding.twosComplement,
  }) {
    _isLearnModeActive = true;
    _pendingLearnContinuousParam = param;
    _pendingLearnAction = null;
    _pendingLearnMode =
        mode ??
        (param.isJogWheel
            ? DjMidiControlMode.relativeJog
            : DjMidiControlMode.absoluteFader);
    _pendingRelativeEncoding = relativeEncoding;
    _pendingConflict = null;
    onStateChanged?.call();
  }

  /// Cancels any active MIDI Learn session and clears pending conflict.
  void cancelLearn() {
    _isLearnModeActive = false;
    _pendingLearnAction = null;
    _pendingLearnContinuousParam = null;
    _pendingLearnMode = null;
    _pendingConflict = null;
    _lastCapturedMessage = null;
    onStateChanged?.call();
  }

  /// Resolves a pending MIDI Learn conflict detected during capture.
  void resolveConflict(DjMidiConflictResolution resolution) {
    final conflict = _pendingConflict;
    if (conflict == null) return;
    _pendingConflict = null;

    if (resolution != DjMidiConflictResolution.keepExisting) {
      _profile = _profile.applyBinding(
        conflict.newBinding,
        resolution: resolution,
      );
      onProfileChanged?.call(_profile);
    }

    _isLearnModeActive = false;
    _pendingLearnAction = null;
    _pendingLearnContinuousParam = null;
    _pendingLearnMode = null;
    onStateChanged?.call();
  }

  /// Directly binds or updates a MIDI binding in the active profile.
  void applyBinding(
    DjMidiBinding binding, {
    DjMidiConflictResolution resolution =
        DjMidiConflictResolution.replaceExisting,
  }) {
    _profile = _profile.applyBinding(binding, resolution: resolution);
    onProfileChanged?.call(_profile);
    onStateChanged?.call();
  }

  /// Removes a binding by [controlKey] from the active profile.
  void removeBinding(
    String controlKey, {
    DjAction? action,
    DjMidiContinuousParam? param,
  }) {
    _profile = _profile.removeBinding(controlKey, action: action, param: param);
    onProfileChanged?.call(_profile);
    onStateChanged?.call();
  }

  /// Parses and processes raw MIDI 1.0 packet bytes.
  bool handleRawMidiBytes(List<int> bytes, {String deviceId = 'default'}) {
    final msg = DjMidiMessage.fromBytes(bytes, deviceId: deviceId);
    if (msg == null) return false;
    return handleMidiMessage(msg);
  }

  /// Processes a parsed [DjMidiMessage] through MIDI Learn or active bindings.
  bool handleMidiMessage(DjMidiMessage message) {
    if (_isDisposed) return false;
    _messageStreamController.add(message);

    // Cache MSB CCs (0..31) for optional 14-bit CC pairs.
    if (message.type == DjMidiMessageType.controlChange && message.data1 < 32) {
      _msbCache['${message.channel}:${message.data1}'] = message.data2;
    }

    if (_isLearnModeActive) {
      return _handleLearnCapture(message);
    }

    // Check if this message is an LSB CC completing a 14-bit binding.
    if (message.type == DjMidiMessageType.controlChange &&
        message.data1 >= 32 &&
        message.data1 < 64) {
      final msbCc = message.data1 - 32;
      final msbKey = 'midi:ch${message.channel + 1}:cc:$msbCc';
      final msbBindings = _profile.findBindingsForControl(msbKey);
      final fourteenBitBindings = msbBindings
          .where((b) => b.msbCc == msbCc && b.lsbCc == message.data1)
          .toList();
      if (fourteenBitBindings.isNotEmpty) {
        final msbVal = _msbCache['${message.channel}:$msbCc'] ?? 0;
        final combined14 = (msbVal << 7) | message.data2;
        final enriched = DjMidiMessage(
          type: message.type,
          channel: message.channel,
          data1: msbCc,
          data2: msbVal,
          deviceId: message.deviceId,
          value14Bit: combined14,
        );
        for (final b in fourteenBitBindings) {
          _executeBinding(b, enriched);
        }
        return true;
      }
    }

    final bindings = _profile.findBindingsForControl(message.controlKey);
    if (bindings.isEmpty) return false;

    for (final binding in bindings) {
      _executeBinding(binding, message);
    }
    return true;
  }

  bool _handleLearnCapture(DjMidiMessage message) {
    // Ignore NoteOff releases during MIDI Learn so pad release doesn't overwrite.
    if (message.type == DjMidiMessageType.noteOff) {
      return true;
    }
    if (_pendingLearnAction == null && _pendingLearnContinuousParam == null) {
      _lastCapturedMessage = message;
      onMidiLearned?.call(message, null, null);
      onStateChanged?.call();
      return true;
    }

    _lastCapturedMessage = message;
    final resolvedMode = _resolveLearnMode(message);
    final candidate = DjMidiBinding(
      controlKey: message.controlKey,
      mode: resolvedMode,
      relativeEncoding: _pendingRelativeEncoding,
      discreteAction: _pendingLearnAction,
      continuousParam: _pendingLearnContinuousParam,
    );

    final conflict = _profile.detectConflict(candidate);
    if (conflict != null) {
      _pendingConflict = conflict;
      onMidiLearned?.call(message, null, conflict);
      onStateChanged?.call();
      return true;
    }

    _profile = _profile.applyBinding(candidate);
    _isLearnModeActive = false;
    _pendingLearnAction = null;
    _pendingLearnContinuousParam = null;
    _pendingLearnMode = null;
    onProfileChanged?.call(_profile);
    onMidiLearned?.call(message, candidate, null);
    onStateChanged?.call();
    return true;
  }

  DjMidiControlMode _resolveLearnMode(DjMidiMessage message) {
    if (message.type == DjMidiMessageType.pitchBend &&
        _pendingLearnContinuousParam != null) {
      return DjMidiControlMode.pitchBend14Bit;
    }
    return _pendingLearnMode ?? DjMidiControlMode.momentary;
  }

  void _executeBinding(DjMidiBinding binding, DjMidiMessage message) {
    if (binding.discreteAction != null) {
      final isPressed =
          message.type == DjMidiMessageType.noteOn ||
          (message.type == DjMidiMessageType.controlChange &&
              message.data2 >= 64) ||
          message.type == DjMidiMessageType.programChange;

      if (binding.mode == DjMidiControlMode.toggle) {
        if (isPressed) {
          final current = _toggleStates[binding.controlKey] ?? false;
          _toggleStates[binding.controlKey] = !current;
          onActionTriggered?.call(binding.discreteAction!);
        }
      } else {
        if (isPressed) {
          onActionTriggered?.call(binding.discreteAction!);
        }
      }
      return;
    }

    final param = binding.continuousParam;
    if (param == null) return;

    if (binding.mode == DjMidiControlMode.relativeJog) {
      final rawDelta = message.relativeEncoderDelta(
        encoding: binding.relativeEncoding,
      );
      if (rawDelta == 0) return;
      final signed = binding.inverted ? -rawDelta : rawDelta;
      onContinuousChanged?.call(
        param,
        signed * binding.sensitivity,
        isRelative: true,
      );
      return;
    }

    var norm = message.normalizedValue;
    if (binding.inverted) {
      norm = 1.0 - norm;
    }
    onContinuousChanged?.call(param, norm, isRelative: false);
  }

  void dispose() {
    if (_isDisposed) return;
    _isDisposed = true;
    unawaited(_portSubscription?.cancel());
    unawaited(_messageStreamController.close());
  }
}
