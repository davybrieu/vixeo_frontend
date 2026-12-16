import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design.dart';
import '../../core/device/layout.dart';
import '../../core/theme.dart';
import '../../core/widgets/common.dart';
import 'session.dart';

/// The posters of the sign-in pages: this week's trending movies and TV shows on TMDb, cached by
/// the API (`GET /welcome/posters`, no account needed; vixeo_backend WelcomePostersController).
/// Read once per launch; empty when they could not be read (the plain background stays).
final welcomePostersProvider = FutureProvider<List<String>>((ref) async {
  try {
    final json = await ref.read(apiClientProvider).get('/welcome/posters');
    return [
      for (final raw in (json['data'] as List? ?? const []).whereType<Map<String, dynamic>>())
        if (raw['poster_url'] is String) raw['poster_url'] as String,
    ];
  } catch (_) {
    return const [];
  }
});

/// The animated background of the sign-in pages (developer's request, 15/12/2026, after the video
/// of bingers.com's sign-in page): large posters, slightly tilted, in columns that all rise slowly
/// together (each column shifted in height), over the top of the page only, darkened, and fading
/// into the background towards the middle of the page. Still when the system asks for less
/// motion. [dim]: a darker veil, for a page with a form over it.
class PosterWallBackground extends ConsumerWidget {
  const PosterWallBackground({super.key, this.dim = false});

  final bool dim;

  /// Part of the page under the posters, from the top.
  static const coverage = 0.6;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final posters = ref.watch(welcomePostersProvider).value ?? const [];
    return ExcludeSemantics(
      child: Stack(
        fit: StackFit.expand,
        children: [
          const ColoredBox(color: VxColors.background),
          Align(
            alignment: Alignment.topCenter,
            child: FractionallySizedBox(
              heightFactor: coverage,
              widthFactor: 1,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  AnimatedOpacity(
                    opacity: posters.isEmpty ? 0 : 1,
                    duration: const Duration(milliseconds: 900),
                    child: posters.isEmpty ? const SizedBox() : _Wall(posters: posters),
                  ),
                  // Darkened enough for the logo and the text to stand out (developer's request,
                  // 16/12/2026), then melting into the background at the bottom.
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: const [0, 0.45, 0.8, 1],
                        colors: [
                          VxColors.background.withValues(alpha: dim ? 0.84 : 0.74),
                          VxColors.background.withValues(alpha: dim ? 0.86 : 0.76),
                          VxColors.background.withValues(alpha: dim ? 0.95 : 0.92),
                          VxColors.background,
                        ],
                      ),
                    ),
                  ),
                  // Darker still around the logo, at the top center.
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        center: const Alignment(0, -0.72),
                        radius: 0.7,
                        colors: [VxColors.background.withValues(alpha: 0.75), VxColors.background.withValues(alpha: 0)],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Wall extends StatefulWidget {
  const _Wall({required this.posters});

  final List<String> posters;

  @override
  State<_Wall> createState() => _WallState();
}

class _WallState extends State<_Wall> with SingleTickerProviderStateMixin {
  /// Time for a poster to rise by its own height (about 20 s, as on bingers.com).
  static const _secondsPerPoster = 20.0;

  /// Time since the wall appeared: one clock for all the columns.
  final _elapsed = ValueNotifier<Duration>(Duration.zero);
  late final _ticker = createTicker((elapsed) => _elapsed.value = elapsed);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (still && _ticker.isActive) {
      _ticker.stop();
    } else if (!still && !_ticker.isActive) {
      _ticker.start();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _elapsed.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        // About three posters across a phone; tilted, the wall is larger than its place.
        final posterWidth = layout.isPhone ? constraints.maxWidth * 0.37 : layout.size(200, tv: 280);
        final gap = posterWidth * 0.055;
        final posterHeight = posterWidth * 1.5;
        final width = constraints.maxWidth * 1.25;
        final height = constraints.maxHeight * 1.25;
        final columns = (width / (posterWidth + gap)).ceil() + 1;
        final perColumn = (height / (posterHeight + gap)).ceil() + 1;
        final step = posterHeight + gap;
        final loop = perColumn * step;
        final speed = posterHeight / _secondsPerPoster;

        return ClipRect(
          child: OverflowBox(
            maxWidth: width,
            maxHeight: height,
            child: Transform.rotate(
              angle: -6 * math.pi / 180,
              child: SizedBox(
                width: width,
                height: height,
                child: OverflowBox(
                  maxWidth: columns * (posterWidth + gap),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (var c = 0; c < columns; c++)
                        Padding(
                          padding: EdgeInsets.symmetric(horizontal: gap / 2),
                          child: SizedBox(
                            width: posterWidth,
                            height: height,
                            child: RepaintBoundary(
                              child: ValueListenableBuilder<Duration>(
                                valueListenable: _elapsed,
                                builder: (context, elapsed, child) {
                                  // All rise; each column starts at another height.
                                  final shift = (c * 0.43 % 1) * step;
                                  final risen = (elapsed.inMicroseconds / 1e6 * speed + shift) % loop;
                                  return ClipRect(
                                    child: OverflowBox(
                                      alignment: Alignment.topCenter,
                                      maxHeight: loop * 2,
                                      child: Transform.translate(offset: Offset(0, -risen), child: child),
                                    ),
                                  );
                                },
                                child: _Column(
                                  posters: widget.posters,
                                  first: c * perColumn,
                                  count: perColumn,
                                  width: posterWidth,
                                  height: posterHeight,
                                  gap: gap,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
/// A column of posters, twice the same ones: when the first run has slid away, the second is in
/// its place and the clock starts again, without a jump.
class _Column extends StatelessWidget {
  const _Column({
    required this.posters,
    required this.first,
    required this.count,
    required this.width,
    required this.height,
    required this.gap,
  });

  final List<String> posters;
  final int first;
  final int count;
  final double width;
  final double height;
  final double gap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(width * 0.06);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var run = 0; run < 2; run++)
          for (var i = 0; i < count; i++)
            Padding(
              padding: EdgeInsets.only(bottom: gap),
              child: ClipRRect(
                borderRadius: radius,
                child: SizedBox(
                  width: width,
                  height: height,
                  child: NetImage(url: posters[(first + i) % posters.length], seed: first + i),
                ),
              ),
            ),
      ],
    );
  }
}
