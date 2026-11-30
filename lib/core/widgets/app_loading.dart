import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'common.dart';

/// The app's only start-up loading: the logo alone, centred on the dark background, fading in and
/// out as if it were loading (developer's request, 30/11/2026: no spinner). Still, fully shown,
/// when the system asks for less motion.
///
/// Every screen of the start (session check, profile resolution, the home page) shows this same widget while it loads:
/// one loading that stays in place, never two or three at once (developer's request). The pulse
/// follows one clock for the whole launch, so going from one screen's loading to the next one's
/// doesn't make the logo jump.
class AppLoading extends StatefulWidget {
  const AppLoading({super.key});

  /// One breath: from faint to fully shown and back.
  static const period = Duration(milliseconds: 1600);

  /// The faintest the logo gets.
  static const faintest = 0.3;

  /// When the first loading appeared: the phase of every pulse of this launch.
  static final _clock = Stopwatch();

  @override
  State<AppLoading> createState() => _AppLoadingState();
}

class _AppLoadingState extends State<AppLoading> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this, duration: AppLoading.period);
  late final _opacity = _controller.drive(const _Breath());

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      // Less motion: the logo fully shown, still (the middle of a breath).
      _controller
        ..stop()
        ..value = 0.5;
    } else if (!_controller.isAnimating) {
      if (!AppLoading._clock.isRunning) AppLoading._clock.start();
      final period = AppLoading.period.inMicroseconds;
      _controller
        ..value = AppLoading._clock.elapsedMicroseconds % period / period
        ..repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: VxColors.background,
      child: Center(
        child: FadeTransition(opacity: _opacity, child: const VxLogo(size: 40)),
      ),
    );
  }
}

/// The opacity along a breath (0 to 1): faint at its start and end, fully shown in its middle,
/// smoothly (a cosine, no jump from one breath to the next).
class _Breath extends Animatable<double> {
  const _Breath();

  @override
  double transform(double t) =>
      AppLoading.faintest + (1 - AppLoading.faintest) * (0.5 - 0.5 * math.cos(2 * math.pi * t));
}
