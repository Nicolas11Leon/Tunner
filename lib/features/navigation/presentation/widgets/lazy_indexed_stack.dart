import 'package:flutter/material.dart';

class LazyIndexedStack extends StatefulWidget {
  final int index;
  final List<Widget> children;

  const LazyIndexedStack({
    super.key,
    required this.index,
    required this.children,
  });

  @override
  State<LazyIndexedStack> createState() => _LazyIndexedStackState();
}

class _LazyIndexedStackState extends State<LazyIndexedStack> {
  late final List<bool> _visited;

  @override
  void initState() {
    super.initState();
    _visited = List.generate(widget.children.length, (i) => i == widget.index);
  }

  @override
  void didUpdateWidget(LazyIndexedStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.index >= 0 && widget.index < _visited.length) {
      _visited[widget.index] = true;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.index >= 0 && widget.index < _visited.length) {
      _visited[widget.index] = true;
    }

    return FocusTraversalGroup(
      policy: ReadingOrderTraversalPolicy(),
      child: IndexedStack(
        index: widget.index,
        children: [
          for (int i = 0; i < widget.children.length; i++)
            _visited[i]
                ? ExcludeFocus(
                    excluding: i != widget.index,
                    child: widget.children[i],
                  )
                : const SizedBox.shrink(),
        ],
      ),
    );
  }
}
