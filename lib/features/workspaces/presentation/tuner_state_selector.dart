import 'package:flutter/widgets.dart';

import '../../tuner_viewmodel.dart';

/// Proyecta el [TunerViewModel] a un valor `S` con igualdad estructural
/// (típicamente un record de Dart 3) y reconstruye únicamente cuando esa
/// proyección cambia.
///
/// A diferencia de `context.select`, no exige un `Provider` en el árbol: el
/// ViewModel se recibe por parámetro, igual que en las vistas de workspace.
/// La suscripción se hace con `addListener` y se descarta en `dispose`, de modo
/// que la vista queda suscrita exactamente a los campos que la proyección lee.
class TunerStateSelector<S> extends StatefulWidget {
  final TunerViewModel viewModel;

  /// Función pura que extrae del ViewModel los campos leídos por la vista.
  /// Debe devolver valores comparables por `==` (primitivos, records de
  /// primitivos o entidades inmutables) y nunca colecciones recién creadas.
  final S Function(TunerViewModel viewModel) selector;

  final Widget Function(BuildContext context, S state) builder;

  const TunerStateSelector({
    super.key,
    required this.viewModel,
    required this.selector,
    required this.builder,
  });

  @override
  State<TunerStateSelector<S>> createState() => _TunerStateSelectorState<S>();
}

class _TunerStateSelectorState<S> extends State<TunerStateSelector<S>> {
  late S _state;

  @override
  void initState() {
    super.initState();
    _state = widget.selector(widget.viewModel);
    widget.viewModel.addListener(_onViewModelChanged);
  }

  @override
  void didUpdateWidget(covariant TunerStateSelector<S> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.viewModel != widget.viewModel) {
      oldWidget.viewModel.removeListener(_onViewModelChanged);
      widget.viewModel.addListener(_onViewModelChanged);
    }
    _state = widget.selector(widget.viewModel);
  }

  @override
  void dispose() {
    widget.viewModel.removeListener(_onViewModelChanged);
    super.dispose();
  }

  void _onViewModelChanged() {
    final next = widget.selector(widget.viewModel);
    if (next == _state) return;
    setState(() => _state = next);
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _state);
}
