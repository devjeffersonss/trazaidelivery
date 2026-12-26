import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/widgets.dart';

/// A passagem de uma hora de abertura ou fechamento não gera um snapshot.
class StoreHoursBuilder extends StatefulWidget {
  const StoreHoursBuilder({
    super.key,
    required this.active,
    required this.builder,
  });

  final bool active;
  final WidgetBuilder builder;

  @override
  State<StoreHoursBuilder> createState() => _StoreHoursBuilderState();
}

class _StoreHoursBuilderState extends State<StoreHoursBuilder>
    with WidgetsBindingObserver {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _schedule();
  }

  @override
  void didUpdateWidget(StoreHoursBuilder oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active != oldWidget.active) _schedule();
  }

  void _schedule() {
    _timer?.cancel();
    if (!widget.active) return;
    final now = clock.now();
    final delay =
        Duration.millisecondsPerMinute -
        now.millisecondsSinceEpoch % Duration.millisecondsPerMinute;
    _timer = Timer(Duration(milliseconds: delay), _refresh);
  }

  void _refresh() {
    setState(() {});
    _schedule();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!widget.active) return;
    if (state == AppLifecycleState.resumed) {
      _refresh();
    } else if (state == AppLifecycleState.paused) {
      _timer?.cancel();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context);
}
