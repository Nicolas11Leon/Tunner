import 'dart:async';

/// Puerto de dominio para ejecutar trabajo CPU-intensivo fuera del hilo de UI.
///
/// La capa de presentacion depende unicamente de este contrato; la
/// infraestructura (`IsolateHeavyComputeRunner`) decide si el trabajo se
/// despacha a un Isolate secundario o, en plataformas sin Isolates reales
/// (Flutter web), se ejecuta en el mismo hilo.
///
/// Restriccion de [job]: la clausura y todo lo que captura debe ser enviable
/// entre Isolates (sin puertos, sockets ni objetos nativos). El resultado
/// regresa al llamador sin copia profunda en plataformas nativas porque
/// `Isolate.run` lo transfiere con `Isolate.exit`.
abstract interface class IHeavyComputeRunner {
  /// Ejecuta [job] y completa con su resultado.
  Future<R> run<R>(FutureOr<R> Function() job);
}

/// Implementacion determinista que ejecuta [job] en el mismo hilo.
///
/// Se usa como valor por defecto en pruebas unitarias y en ViewModels cuya
/// raiz de composicion no inyecta un ejecutor real. No ofrece descarga de
/// computo: el hilo llamador queda bloqueado mientras dura [job].
class InlineHeavyComputeRunner implements IHeavyComputeRunner {
  const InlineHeavyComputeRunner();

  @override
  Future<R> run<R>(FutureOr<R> Function() job) async => job();
}
