import 'package:flutter/material.dart';

/// Wraps a scrollable list: while there is more to scroll, a "Scroll ⌄" pill floats at the bottom until the
/// user scrolls for the first time. [builder] must give its scrollable the controller it is handed.
class ScrollHint extends StatefulWidget {
  const ScrollHint({super.key, required this.builder});
  final Widget Function(ScrollController controller) builder;
  @override
  State<ScrollHint> createState() => _ScrollHintState();
}

class _ScrollHintState extends State<ScrollHint> {
  final _scroll = ScrollController();
  bool _scrollable = false;
  bool _scrolled = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (!_scrolled && _scroll.offset > 0) setState(() => _scrolled = true);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
  }

  void _measure() {
    if (mounted && _scroll.hasClients) setState(() => _scrollable = _scroll.position.maxScrollExtent > 0);
  }

  @override
  void didUpdateWidget(ScrollHint old) {
    super.didUpdateWidget(old);
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure()); // the content may have grown
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Stack(children: [
      widget.builder(_scroll),
      if (_scrollable && !_scrolled)
        Positioned(
          bottom: 8,
          left: 0,
          right: 0,
          child: IgnorePointer(
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(color: scheme.primary, borderRadius: BorderRadius.circular(16)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text('Scroll', style: TextStyle(color: scheme.onPrimary)),
                  Icon(Icons.keyboard_arrow_down, size: 18, color: scheme.onPrimary),
                ]),
              ),
            ),
          ),
        ),
    ]);
  }
}
