import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';

enum VoiceActivity { idle, listening, processing }

const _restingBars = <double>[22, 30, 40, 26, 14, 30, 18, 8];

/// Microphone between two waveforms: pulse rings and live bars while listening, a spinner while processing.
/// The animation controller runs only in the listening state.
class VoiceActivityIndicator extends StatefulWidget {
  const VoiceActivityIndicator({
    super.key,
    required this.activity,
    required this.semanticLabel,
    this.onTap,
    this.level,
  });

  /// Live microphone level 0..1. When set, the waveform follows it (flat in silence);
  /// when null (demo), the waveform is a decorative pulse.
  final double? level;

  final VoiceActivity activity;
  final String semanticLabel;
  final VoidCallback? onTap;

  @override
  State<VoiceActivityIndicator> createState() => _VoiceActivityIndicatorState();
}

class _VoiceActivityIndicatorState extends State<VoiceActivityIndicator>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(covariant VoiceActivityIndicator oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _sync() {
    final animate =
        widget.activity == VoiceActivity.listening &&
        !AppMotion.reduced(context);
    if (animate && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!animate && _controller.isAnimating) {
      _controller
        ..stop()
        ..value = 0;
    }
  }

  /// 0..1 height of waveform bar [i]: shaped by the live level when there is one.
  double _barHeight(int i) {
    final wave =
        (0.5 + 0.5 * math.sin(2 * math.pi * _controller.value * 2 + i * 0.7))
            .abs();
    final level = widget.level;
    return level == null ? wave : level * (0.6 + 0.4 * wave);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final listening = widget.activity == VoiceActivity.listening;
    final processing = widget.activity == VoiceActivity.processing;
    final color = listening ? AppColors.due : AppColors.accent;
    // Bars on both sides of the microphone: still while idle, moving with the voice while listening.
    Widget wave({required bool mirrored}) => Expanded(
      child: ExcludeSemantics(
        child: LayoutBuilder(
          // Narrow phones show fewer bars.
          builder: (context, constraints) => AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              final bars = [
                for (final (i, rest)
                    in _restingBars.take(constraints.maxWidth ~/ 8).indexed)
                  Container(
                    width: 4,
                    height: listening ? 5 + 34 * _barHeight(i) : rest,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 1 - i * 0.1),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
              ];
              return Row(
                mainAxisAlignment: mirrored
                    ? MainAxisAlignment.end
                    : MainAxisAlignment.start,
                spacing: 4,
                children: mirrored ? bars.reversed.toList() : bars,
              );
            },
          ),
        ),
      ),
    );
    return Row(
      children: [
        wave(mirrored: true),
        SizedBox(
          width: 180,
          height: 180,
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, child) => Stack(
              alignment: Alignment.center,
              children: [
                if (!listening)
                  for (final (size, alpha) in [(172.0, 0.08), (146.0, 0.14)])
                    Container(
                      width: size,
                      height: size,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: color.withValues(alpha: alpha),
                      ),
                    ),
                if (listening)
                  for (final phase in [0.0, 0.5])
                    _Ring(
                      progress: (_controller.value + phase) % 1,
                      color: color,
                    ),
                child!,
              ],
            ),
            child: Semantics(
              button: widget.onTap != null,
              label: widget.semanticLabel,
              child: Material(
                color: color,
                shape: const CircleBorder(),
                elevation: listening ? 6 : 2,
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: processing ? null : widget.onTap,
                  child: SizedBox(
                    width: 120,
                    height: 120,
                    child: AnimatedSwitcher(
                      duration: AppMotion.medium,
                      transitionBuilder: (child, animation) =>
                          ScaleTransition(scale: animation, child: child),
                      child: processing
                          ? const Padding(
                              key: ValueKey('busy'),
                              padding: EdgeInsets.all(40),
                              child: CircularProgressIndicator(
                                color: Colors.white,
                                strokeWidth: 3,
                              ),
                            )
                          : Icon(
                              listening ? Icons.stop_rounded : Icons.mic,
                              key: ValueKey(listening),
                              color: Colors.white,
                              size: 52,
                            ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        wave(mirrored: false),
      ],
    );
  }
}

class _Ring extends StatelessWidget {
  const _Ring({required this.progress, required this.color});

  final double progress;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final size = 120 + 60 * progress;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color.withValues(alpha: 0.22 * (1 - progress)),
      ),
    );
  }
}
