import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Entrance animation: fade + short slide-up, optionally staggered by [index].
/// Runs once, then the controller is idle; skipped when reduced motion is requested.
class FadeSlideIn extends StatefulWidget {
  const FadeSlideIn({super.key, required this.child, this.index = 0});

  final Widget child;
  final int index;

  @override
  State<FadeSlideIn> createState() => _FadeSlideInState();
}

class _FadeSlideInState extends State<FadeSlideIn>
    with SingleTickerProviderStateMixin {
  // The stagger delay is the leading part of one controller run (no timers to cancel).
  late final int _delayMs =
      AppMotion.stagger.inMilliseconds * widget.index.clamp(0, 8);
  late final _controller = AnimationController(
    vsync: this,
    duration: AppMotion.slow + Duration(milliseconds: _delayMs),
  );
  late final _curve = CurvedAnimation(
    parent: _controller,
    curve: Interval(
      _delayMs / (AppMotion.slow.inMilliseconds + _delayMs),
      1,
      curve: AppMotion.standard,
    ),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (AppMotion.reduced(context)) {
      _controller.value = 1;
    } else {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: _curve,
    child: SlideTransition(
      position: Tween(
        begin: const Offset(0, 0.06),
        end: Offset.zero,
      ).animate(_curve),
      child: widget.child,
    ),
  );
}

/// Counts a number up to [value] when it first appears or changes.
class AnimatedNumberText extends StatelessWidget {
  const AnimatedNumberText({
    super.key,
    required this.value,
    required this.format,
    this.style,
  });

  final int value;
  final String Function(int value) format;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    if (AppMotion.reduced(context)) return Text(format(value), style: style);
    return TweenAnimationBuilder<double>(
      tween: Tween(end: value.toDouble()),
      duration: const Duration(milliseconds: 600),
      curve: AppMotion.standard,
      builder: (context, current, _) =>
          Text(format(current.round()), style: style),
    );
  }
}

/// Subtle press feedback: scales the child to 97 % while a pointer is down.
/// Pair with an InkWell or button so the Material ripple still shows.
class PressFeedback extends StatefulWidget {
  const PressFeedback({super.key, required this.child, this.enabled = true});

  final Widget child;
  final bool enabled;

  @override
  State<PressFeedback> createState() => _PressFeedbackState();
}

class _PressFeedbackState extends State<PressFeedback> {
  bool _down = false;

  void _set(bool down) {
    if (widget.enabled && _down != down) setState(() => _down = down);
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => _set(true),
    onPointerUp: (_) => _set(false),
    onPointerCancel: (_) => _set(false),
    child: AnimatedScale(
      scale: _down && !AppMotion.reduced(context) ? 0.97 : 1,
      duration: AppMotion.fast,
      curve: AppMotion.standard,
      child: widget.child,
    ),
  );
}
