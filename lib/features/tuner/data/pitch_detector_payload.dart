import 'dart:isolate';
import 'dart:typed_data';

import '../domain/pitch_analysis_pipeline.dart';

/// Mensaje tipado para configurar la deteccion de acordes en el Isolate DSP.
class DspChordConfigMessage {
  final bool enabled;
  const DspChordConfigMessage(this.enabled);
}

/// Mensaje tipado para sincronizar la frecuencia de referencia A4 en el Isolate DSP.
class DspReferencePitchMessage {
  final double a4Ref;
  const DspReferencePitchMessage(this.a4Ref);
}

/// Mensaje tipado para habilitar o deshabilitar AEC NLMS en el Isolate DSP.
class DspAecConfigMessage {
  final bool enabled;
  const DspAecConfigMessage(this.enabled);
}

/// Mensaje tipado para enviar muestras de referencia de audio al AEC en Isolate DSP.
class DspAecReferenceMessage {
  final TransferableTypedData data;
  const DspAecReferenceMessage(this.data);
}

/// Despacha mensajes de control DSP dentro del Isolate worker.
bool handleDspControlMessage(Object? message, PitchAnalysisPipeline pipeline) {
  if (message is DspChordConfigMessage) {
    pipeline.setChordRecognitionEnabled(message.enabled);
    return true;
  }
  if (message is DspReferencePitchMessage) {
    pipeline.setReferencePitch(message.a4Ref);
    return true;
  }
  if (message is DspAecConfigMessage) {
    pipeline.setAecEnabled(message.enabled);
    return true;
  }
  if (message is DspAecReferenceMessage) {
    pipeline.pushAecReferenceSamples(
      message.data.materialize().asFloat32List(),
    );
    return true;
  }
  return false;
}

/// Envia muestras de referencia AEC al Isolate DSP sin copias adicionales.
void sendAecReferenceToWorker(
  SendPort? port,
  bool aecEnabled,
  Float32List samples,
) {
  if (!aecEnabled || port == null || samples.isEmpty) return;
  port.send(
    DspAecReferenceMessage(
      TransferableTypedData.fromList(<TypedData>[samples]),
    ),
  );
}

/// Decodes a worker telemetry window without copying transferable memory.
List<double> decodeWindowPayload(Object? payload) {
  if (payload is TransferableTypedData) {
    return payload.materialize().asFloat64List();
  }
  return List<double>.from(payload as List);
}
