/// Pure Drag & Drop reordering state manager for modular rack chains,
/// synchronizing visual card order with audio DSP processing order.
class RackModuleOrderController<T> {
  final List<T> _modules;

  RackModuleOrderController(List<T> initial) : _modules = List<T>.from(initial);

  List<T> get modules => List<T>.unmodifiable(_modules);

  /// Moves module from [oldIndex] to [newIndex] (following Flutter ReorderableListView semantics).
  bool reorder(int oldIndex, int newIndex) {
    if (oldIndex < 0 || oldIndex >= _modules.length) return false;
    var target = newIndex;
    if (target > oldIndex) target -= 1;
    if (target < 0 || target >= _modules.length || target == oldIndex) {
      return false;
    }
    final item = _modules.removeAt(oldIndex);
    _modules.insert(target, item);
    return true;
  }

  void swap(int indexA, int indexB) {
    if (indexA < 0 ||
        indexA >= _modules.length ||
        indexB < 0 ||
        indexB >= _modules.length ||
        indexA == indexB) {
      return;
    }
    final tmp = _modules[indexA];
    _modules[indexA] = _modules[indexB];
    _modules[indexB] = tmp;
  }
}
