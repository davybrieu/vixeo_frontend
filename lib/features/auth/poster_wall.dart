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

/// The animated background of the sign-in pages (developer's request, 15/12/2026, after
/// bingers.com): a wall of tilted columns of posters, each sliding slowly, one column up and the
/// next down, endlessly, under a dark veil and the jade light of the charter. One clock for all
/// the columns; still when the system asks for less motion. [dim]: a darker veil, for a page with
/// a form over it.
class PosterWallBackground extends ConsumerWidget {
  const PosterWallBackground({super.key, this.dim = false});

  final bool dim;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final posters = ref.watch(welcomePostersProvider).value ?? const [];
    return ExcludeSemantics(
      child: Stack(
        fit: StackFit.expand,
        children: [
          const ColoredBox(color: VxColors.background),
          AnimatedOpacity(
            opacity: posters.isEmpty ? 0 : 1,
            duration: const Duration(milliseconds: 900),
            child: posters.isEmpty ? const SizedBox() : _Wall(posters: posters),
          ),
          // The veil: darker at the bottom (the buttons) and at the top (the logo).
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: const [0, 0.35, 0.65, 1],
                colors: [
                  VxColors.background.withValues(alpha: dim ? 0.92 : 0.78),
                  VxColors.background.withValues(alpha: dim ? 0.86 : 0.55),
                  VxColors.background.withValues(alpha: dim ? 0.9 : 0.72),
                  VxColors.background.withValues(alpha: 0.97),
                ],
              ),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(0.7, -1.2),
                radius: 1.3,
                colors: [VxColors.accent.withValues(alpha: 0.18), VxColors.accent.withValues(alpha: 0)],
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
  /// One full turn of a column: slow, like a wall drifting behind the page.
  static const _period = Duration(seconds: 90);

  late final AnimationController _clock = AnimationController(vsync: this, duration: _period);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (still) {
      _clock.stop();
    } else if (!_clock.isAnimating) {
      _clock.repeat();
    }
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        // Tilted, the wall must be larger than the page to cover its corners.
        final width = constraints.maxWidth * 1.5;
        final height = constraints.maxHeight * 1.5;
        final columns = layout.isPhone ? 5 : (layout.isLarge ? 9 : 7);
        final gap = layout.size(10, tv: 16);
        final posterWidth = (width - gap * (columns - 1)) / columns;
        final posterHeight = posterWidth * 1.5;
        // Enough posters in a column to fill the wall twice (the loop).
        final perColumn = (height / (posterHeight + gap)).ceil() + 1;
        final loop = perColumn * (posterHeight + gap);

        return ClipRect(
          child: OverflowBox(
            maxWidth: width,
            maxHeight: height,
            child: Transform.rotate(
              angle: -12 * math.pi / 180,
              child: SizedBox(
                width: width,
                height: height,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var c = 0; c < columns; c++) ...[
                      if (c > 0) SizedBox(width: gap),
                      SizedBox(
                        width: posterWidth,
                        height: height,
                        child: RepaintBoundary(
                          child: AnimatedBuilder(
                            animation: _clock,
                            builder: (context, child) {
                              // One column up, the next down; each starts elsewhere in the loop.
                              final start = (c * 0.37) % 1;
                              final t = (_clock.value + start) % 1;
                              final offset = c.isEven ? -t * loop : -(1 - t) * loop;
                              return ClipRect(
                                child: OverflowBox(
                                  alignment: Alignment.topCenter,
                                  maxHeight: loop * 2,
                                  child: Transform.translate(offset: Offset(0, offset), child: child),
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
                    ],
                  ],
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
    final radius = BorderRadius.circular(width * 0.08);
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
