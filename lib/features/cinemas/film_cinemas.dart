import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design.dart';
import '../../core/device/layout.dart';
import '../../core/links.dart';
import '../../core/theme.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/focus_navigation.dart' show vxTraversalPolicy;
import '../../core/widgets/focusable.dart';
import '../../core/widgets/tabs.dart';
import '../catalog/models.dart' show TitleDetails;
import 'cinemas.dart';
import 'cinemas_screen.dart' show CinemaLogo, ShowtimeChip;

/// « Au cinéma près de chez vous » on a film's page (developer's request, 09/12/2026): the cinemas
/// near the device that show it, the nearest first, each with its logo, its name, its address and
/// distance, and the film's showtimes of the day chosen. The tabs are the days it is shown nearby,
/// today and the 6 after it (`meta.dates` of the API), the first one chosen. A press on a showtime
/// opens its booking page (not on a TV), on the logo the cinema's website.
///
/// Shown only with the device's position (allowed before: the page never asks) and when the film
/// is shown nearby this week.
class FilmCinemasSection extends ConsumerStatefulWidget {
  const FilmCinemasSection({super.key, required this.title, this.gap = 0});

  final TitleDetails title;

  /// Room above the section, only when it is shown.
  final double gap;

  @override
  ConsumerState<FilmCinemasSection> createState() => _FilmCinemasSectionState();
}

class _FilmCinemasSectionState extends ConsumerState<FilmCinemasSection> {
  int _day = 0;
  bool _scrolled = false;

  /// Opened from the home row (`?section=cinemas`): once, the page scrolls to the section.
  void _scrollHereOnce() {
    if (_scrolled || !FilmCinemasTarget.activeIn(context)) return;
    _scrolled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Scrollable.ensureVisible(
        context,
        alignment: 0.05,
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final now = DateTime.now();
    final todayKey = cinemaDateKey(now);
    // Today's answer gives the days it is shown this week.
    final today = ref.watch(filmShowtimesProvider((widget.title.id, todayKey))).value;
    final days = today?.dates ?? const <DateTime>[];
    // Not shown nearby this week (or no position): no section.
    if (today == null || days.isEmpty) return const SizedBox.shrink();
    final day = days[_day.clamp(0, days.length - 1)];
    final dayKey = cinemaDateKey(day);
    final page = dayKey == todayKey
        ? AsyncValue.data(today)
        : ref.watch(filmShowtimesProvider((widget.title.id, dayKey)));
    final cinemas = page.value?.items ?? const <NearbyCinema>[];
    _scrollHereOnce();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(height: widget.gap),
        const SectionHeader('Au cinéma près de chez vous'),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: layout.gutter),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              VxTabs(
                labels: [for (final day in days) cinemaDayLabel(day, now)],
                selected: _day.clamp(0, days.length - 1),
                onSelected: (i) => setState(() => _day = i),
              ),
              SizedBox(height: layout.space(VxSpace.s)),
              if (page.isLoading && page.value == null)
                Padding(
                  padding: EdgeInsets.symmetric(vertical: layout.space(VxSpace.m)),
                  child: const Center(child: CircularProgressIndicator()),
                )
              else if (page.hasError && page.value == null)
                ErrorPanel(
                  error: page.error!,
                  onRetry: () => ref.invalidate(filmShowtimesProvider((widget.title.id, dayKey))),
                )
              else if (cinemas.isEmpty)
                EmptyState(
                  icon: Icons.theaters_outlined,
                  title: 'Aucune séance',
                  message: 'Plus de séance de ce film près de chez vous ${cinemaDayName(day, now)}.',
                  fill: false,
                )
              else
                for (final (i, cinema) in cinemas.indexed) ...[
                  if (i > 0) const Divider(height: 1, thickness: 1, color: VxColors.line),
                  _CinemaShowtimes(cinema: cinema),
                ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Set by a film's page opened from « Au cinéma près de chez vous » (`?section=cinemas`): its
/// [FilmCinemasSection] scrolls into view once its showtimes are there.
class FilmCinemasTarget extends InheritedWidget {
  const FilmCinemasTarget({super.key, required this.active, required super.child});

  final bool active;

  static bool activeIn(BuildContext context) =>
      context.getInheritedWidgetOfExactType<FilmCinemasTarget>()?.active ?? false;

  @override
  bool updateShouldNotify(FilmCinemasTarget oldWidget) => active != oldWidget.active;
}

/// A cinema and the film's showtimes there.
class _CinemaShowtimes extends ConsumerWidget {
  const _CinemaShowtimes({required this.cinema});

  final NearbyCinema cinema;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = Layout.of(context);
    final site = cinema.ticketingUrl ?? cinema.website;
    final siteUri = site == null ? null : Uri.tryParse(site);
    final logo = CinemaLogo(cinema: cinema, size: layout.size(40, tv: 60));
    final showtimes = [for (final film in cinema.films) ...film.showtimes];
    final where = [formatDistance(cinema.distanceKm), if (cinema.where.isNotEmpty) cinema.where].join(' · ');

    return Padding(
      padding: EdgeInsets.symmetric(vertical: layout.space(VxSpace.s)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (siteUri == null || DeviceInfo.isTv)
                logo
              else
                VxFocusable(
                  borderRadius: layout.size(8, tv: 12),
                  semanticLabel: 'Site de ${cinema.name}',
                  onPressed: () => ref.read(externalLinksProvider).open(siteUri),
                  child: logo,
                ),
              SizedBox(width: layout.space(VxSpace.s)),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      cinema.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: VxText.title(layout.size(15, tv: 24)),
                    ),
                    SizedBox(height: layout.space(VxSpace.xxs) / 2),
                    Text(
                      where,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: VxText.body(layout.captionSize, color: VxColors.textSecondary),
                    ),
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: layout.space(VxSpace.s)),
          FocusTraversalGroup(
            policy: vxTraversalPolicy,
            child: Wrap(
              spacing: layout.size(8, tv: 12),
              runSpacing: layout.size(8, tv: 12),
              children: [for (final showtime in showtimes) ShowtimeChip(showtime: showtime)],
            ),
          ),
        ],
      ),
    );
  }
}
