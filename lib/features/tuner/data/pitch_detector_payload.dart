import 'dart:isolate';

/// Decodes a worker telemetry window without copying transferable memory.
List<double> decodeWindowPayload(Object? payload) {
  if (payload is TransferableTypedData) {
    return payload.materialize().asFloat64List();
  }
  return List<double>.from(payload as List);
}
