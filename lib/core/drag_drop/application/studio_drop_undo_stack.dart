import 'dart:async';

import '../../domain/i_studio_listenable.dart';

/// Capacidad maxima determinista por defecto de la pila de Undo/Redo de drops.
///
/// Limita el consumo de memoria a 50 operaciones reversibles recientes con
/// desalojo FIFO del registro mas antiguo cuando se supera el umbral.
const int kDefaultMaxDropUndoEntries = 50;

/// Registro inmutable de una operacion de drop reversible dentro del estudio.
///
/// Encapsula la metadata descriptiva del drop y los comandos inversos
/// ([onUndo] y [onRedo]) ejecutables de forma sincrona o asincrona en Dart puro.
class StudioDropUndoEntry {
  /// Identificador unico de la entrada en el historial.
  final String id;

  /// Descripcion legible de la operacion (ej. "Cargado en Deck A").
  final String description;

  /// Identificador estable de la zona o modulo destino del drop.
  final String targetId;

  /// Marca de tiempo de cuando se registro la operacion de drop.
  final DateTime timestamp;

  /// Accion que revierte la operacion de drop.
  final FutureOr<void> Function() onUndo;

  /// Accion que reaplica la operacion de drop previamente revertida.
  final FutureOr<void> Function() onRedo;

  /// Crea una entrada de historial de drop reversible.
  ///
  /// Si no se proporciona [timestamp], se asigna [DateTime.now].
  StudioDropUndoEntry({
    required this.id,
    required this.description,
    required this.targetId,
    DateTime? timestamp,
    required this.onUndo,
    required this.onRedo,
  }) : timestamp = timestamp ?? DateTime.now();

  @override
  String toString() =>
      'StudioDropUndoEntry(id: $id, targetId: $targetId, '
      'description: $description, timestamp: ${timestamp.toIso8601String()})';
}

/// Pila determinista de Undo/Redo en Dart puro para operaciones de Drag & Drop.
///
/// Implementa [IStudioListenable] mediante [StudioPureNotifierMixin] sin
/// dependencias de Flutter, garantizando:
/// - Capacidad acotada determinista ([maxEntries], por defecto
///   [kDefaultMaxDropUndoEntries] = 50) con desalojo FIFO del registro mas antiguo.
/// - Invalidacion automatica de la rama de redo al registrar una nueva operacion.
/// - Proteccion de re-entrancia ([_isExecuting]) para impedir corrupcion de la
///   pila durante la ejecucion de callbacks [StudioDropUndoEntry.onUndo] o
///   [StudioDropUndoEntry.onRedo].
class StudioDropUndoStack with StudioPureNotifierMixin {
  /// Numero maximo de entradas retenidas simultaneamente en cada pila.
  final int maxEntries;

  final List<StudioDropUndoEntry> _undoStack = <StudioDropUndoEntry>[];
  final List<StudioDropUndoEntry> _redoStack = <StudioDropUndoEntry>[];
  bool _isExecuting = false;
  bool _isDisposed = false;

  /// Crea una nueva pila de historial de drops con limite [maxEntries].
  ///
  /// Lanza [ArgumentError] si [maxEntries] es menor o igual que cero.
  StudioDropUndoStack({this.maxEntries = kDefaultMaxDropUndoEntries}) {
    if (maxEntries <= 0) {
      throw ArgumentError.value(
        maxEntries,
        'maxEntries',
        'Must be greater than zero.',
      );
    }
  }

  /// Indica si existe una operacion disponible para deshacer y no hay
  /// ejecucion en curso.
  bool get canUndo => !_isDisposed && !_isExecuting && _undoStack.isNotEmpty;

  /// Indica si existe una operacion disponible para rehacer y no hay
  /// ejecucion en curso.
  bool get canRedo => !_isDisposed && !_isExecuting && _redoStack.isNotEmpty;

  /// Indica si actualmente se esta ejecutando una operacion de undo o redo.
  bool get isExecuting => _isExecuting;

  /// Cantidad de entradas disponibles en la pila de deshacer.
  int get undoCount => _undoStack.length;

  /// Cantidad de entradas disponibles en la pila de rehacer.
  int get redoCount => _redoStack.length;

  /// Entrada mas reciente en la pila de deshacer, o `null` si esta vacia.
  StudioDropUndoEntry? get latestUndoEntry =>
      _undoStack.isEmpty ? null : _undoStack.last;

  /// Entrada mas reciente en la pila de rehacer, o `null` si esta vacia.
  StudioDropUndoEntry? get latestRedoEntry =>
      _redoStack.isEmpty ? null : _redoStack.last;

  /// Vista inmutable de las entradas de deshacer (de la mas antigua a la mas reciente).
  List<StudioDropUndoEntry> get undoEntries =>
      List<StudioDropUndoEntry>.unmodifiable(_undoStack);

  /// Vista inmutable de las entradas de rehacer (de la mas antigua a la mas reciente).
  List<StudioDropUndoEntry> get redoEntries =>
      List<StudioDropUndoEntry>.unmodifiable(_redoStack);

  /// Registra una nueva operacion de drop reversible en la cima de la pila.
  ///
  /// Si la pila esta ejecutando un undo/redo ([_isExecuting]) o ya fue
  /// liberada, la llamada se ignora para evitar re-entrancia o corrupcion.
  /// Al registrar una entrada se limpia la pila de rehacer y, si se supera
  /// [maxEntries], se descarta la entrada mas antigua.
  void record(StudioDropUndoEntry entry) {
    if (_isDisposed || _isExecuting) return;

    _undoStack.add(entry);
    while (_undoStack.length > maxEntries) {
      _undoStack.removeAt(0);
    }
    _redoStack.clear();
    notifyListeners();
  }

  /// Revierte la operacion de drop mas reciente y la traslada a la pila de redo.
  ///
  /// Devuelve la [StudioDropUndoEntry] revertida, o `null` si no hay entradas
  /// o si existe una ejecucion concurrente bloqueada por [_isExecuting].
  /// Si [StudioDropUndoEntry.onUndo] lanza una excepcion, la entrada se
  /// restaura en la pila de undo y el error se propaga.
  Future<StudioDropUndoEntry?> undo() async {
    if (_isDisposed || _isExecuting || _undoStack.isEmpty) {
      return null;
    }

    _isExecuting = true;
    final entry = _undoStack.removeLast();
    try {
      await entry.onUndo();
      if (!_isDisposed) {
        _redoStack.add(entry);
        while (_redoStack.length > maxEntries) {
          _redoStack.removeAt(0);
        }
      }
      return entry;
    } catch (_) {
      if (!_isDisposed) {
        _undoStack.add(entry);
      }
      rethrow;
    } finally {
      _isExecuting = false;
      notifyListeners();
    }
  }

  /// Reaplica la operacion de drop mas reciente de la pila de redo y la
  /// devuelve a la pila de undo.
  ///
  /// Devuelve la [StudioDropUndoEntry] reaplicada, o `null` si no hay entradas
  /// o si existe una ejecucion concurrente bloqueada por [_isExecuting].
  /// Si [StudioDropUndoEntry.onRedo] lanza una excepcion, la entrada se
  /// restaura en la pila de redo y el error se propaga.
  Future<StudioDropUndoEntry?> redo() async {
    if (_isDisposed || _isExecuting || _redoStack.isEmpty) {
      return null;
    }

    _isExecuting = true;
    final entry = _redoStack.removeLast();
    try {
      await entry.onRedo();
      if (!_isDisposed) {
        _undoStack.add(entry);
        while (_undoStack.length > maxEntries) {
          _undoStack.removeAt(0);
        }
      }
      return entry;
    } catch (_) {
      if (!_isDisposed) {
        _redoStack.add(entry);
      }
      rethrow;
    } finally {
      _isExecuting = false;
      notifyListeners();
    }
  }

  /// Limpia completamente las pilas de deshacer y rehacer.
  ///
  /// Se ignora si existe una ejecucion en curso ([_isExecuting]) o si ambas
  /// pilas ya se encuentran vacias.
  void clear() {
    if (_isDisposed || _isExecuting) return;
    if (_undoStack.isEmpty && _redoStack.isEmpty) return;

    _undoStack.clear();
    _redoStack.clear();
    notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    _undoStack.clear();
    _redoStack.clear();
    super.dispose();
  }
}
