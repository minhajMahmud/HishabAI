import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Smooth hover micro-interaction for Web/Desktop: scales slightly and adds a subtle lift.
class HoverLift extends StatefulWidget {
  const HoverLift({
    super.key,
    required this.child,
    this.scale = 1.03,
    this.enabled = true,
    this.borderRadius,
    this.highlightBorder = false,
  });

  final Widget child;
  final double scale;
  final bool enabled;
  final BorderRadius? borderRadius;
  final bool highlightBorder;

  @override
  State<HoverLift> createState() => _HoverLiftState();
}

class _HoverLiftState extends State<HoverLift> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    final reduced = AppMotion.reduced(context);
    final duration = reduced ? Duration.zero : AppMotion.fast;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedScale(
        scale: _hovered ? widget.scale : 1.0,
        duration: duration,
        curve: AppMotion.standard,
        child: widget.highlightBorder
            ? AnimatedContainer(
                duration: duration,
                curve: AppMotion.standard,
                decoration: BoxDecoration(
                  borderRadius:
                      widget.borderRadius ?? BorderRadius.circular(AppRadius.l),
                  boxShadow: _hovered ? AppShadows.soft : const [],
                ),
                child: widget.child,
              )
            : widget.child,
      ),
    );
  }
}
