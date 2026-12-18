import 'dart:async';
import 'dj_midi_message.dart';

/// Descriptor for an external USB MIDI hardware device.
class DjMidiDeviceInfo {
  final String id;
  final String name;
  final String manufacturer;
  final bool isConnected;
  final bool isUsb;

  const DjMidiDeviceInfo({
    required this.id,
    required this.name,
    this.manufacturer = 'Generic',
    this.isConnected = false,
    this.isUsb = true,
  });

  DjMidiDeviceInfo copyWith({
    String? id,
    String? name,
    String? manufacturer,
    bool? isConnected,
    bool? isUsb,
  }) {
    return DjMidiDeviceInfo(
      id: id ?? this.id,
      name: name ?? this.name,
      manufacturer: manufacturer ?? this.manufacturer,
      isConnected: isConnected ?? this.isConnected,
      isUsb: isUsb ?? this.isUsb,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'manufacturer': manufacturer,
    'isConnected': isConnected,
    'isUsb': isUsb,
  };

  factory DjMidiDeviceInfo.fromJson(Map<String, dynamic> json) {
    return DjMidiDeviceInfo(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? 'USB MIDI Device',
      manufacturer: json['manufacturer'] as String? ?? 'Generic',
      isConnected: json['isConnected'] as bool? ?? false,
      isUsb: json['isUsb'] as bool? ?? true,
    );
  }
}

/// Clean Architecture port for external USB MIDI hardware device communication.
abstract class IDjMidiDevicePort {
  Stream<DjMidiMessage> get incomingMessages;
  Stream<List<DjMidiDeviceInfo>> get devicesChanged;

  Future<List<DjMidiDeviceInfo>> listDevices();
  Future<bool> connectDevice(String deviceId);
  Future<void> disconnectDevice(String deviceId);
  Future<void> sendFeedback(String deviceId, DjMidiMessage message);
  void dispose();
}

/// In-memory / headless USB MIDI device port for offline simulation and testing.
class InMemoryDjMidiDevicePort implements IDjMidiDevicePort {
  final _incomingController = StreamController<DjMidiMessage>.broadcast();
  final _devicesController =
      StreamController<List<DjMidiDeviceInfo>>.broadcast();
  final List<DjMidiDeviceInfo> _devices;
  final List<({String deviceId, DjMidiMessage message})> sentFeedback = [];
  bool _isDisposed = false;

  InMemoryDjMidiDevicePort({List<DjMidiDeviceInfo>? initialDevices})
    : _devices = List<DjMidiDeviceInfo>.from(initialDevices ?? const []);

  @override
  Stream<DjMidiMessage> get incomingMessages => _incomingController.stream;

  @override
  Stream<List<DjMidiDeviceInfo>> get devicesChanged =>
      _devicesController.stream;

  @override
  Future<List<DjMidiDeviceInfo>> listDevices() async =>
      List.unmodifiable(_devices);

  @override
  Future<bool> connectDevice(String deviceId) async {
    final index = _devices.indexWhere((d) => d.id == deviceId);
    if (index < 0) return false;
    _devices[index] = _devices[index].copyWith(isConnected: true);
    if (!_isDisposed) _devicesController.add(List.unmodifiable(_devices));
    return true;
  }

  @override
  Future<void> disconnectDevice(String deviceId) async {
    final index = _devices.indexWhere((d) => d.id == deviceId);
    if (index < 0) return;
    _devices[index] = _devices[index].copyWith(isConnected: false);
    if (!_isDisposed) _devicesController.add(List.unmodifiable(_devices));
  }

  @override
  Future<void> sendFeedback(String deviceId, DjMidiMessage message) async {
    sentFeedback.add((deviceId: deviceId, message: message));
  }

  /// Registers or updates a virtual USB MIDI device in the port.
  void registerDevice(DjMidiDeviceInfo device) {
    final index = _devices.indexWhere((d) => d.id == device.id);
    if (index >= 0) {
      _devices[index] = device;
    } else {
      _devices.add(device);
    }
    if (!_isDisposed) _devicesController.add(List.unmodifiable(_devices));
  }

  /// Injects a parsed MIDI message as if received from a connected USB device.
  void emitMessage(DjMidiMessage message) {
    if (_isDisposed) return;
    _incomingController.add(message);
  }

  /// Injects raw MIDI 1.0 bytes as if received from a connected USB device.
  bool emitRawBytes(List<int> bytes, {String deviceId = 'default'}) {
    final msg = DjMidiMessage.fromBytes(bytes, deviceId: deviceId);
    if (msg == null) return false;
    emitMessage(msg);
    return true;
  }

  @override
  void dispose() {
    if (_isDisposed) return;
    _isDisposed = true;
    unawaited(_incomingController.close());
    unawaited(_devicesController.close());
  }
}
