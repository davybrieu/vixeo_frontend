import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/design.dart';
import '../../core/device/layout.dart';
import '../../core/theme.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/focusable.dart';
import '../../core/widgets/page_header.dart';
import '../search/filter_bar.dart' show FilterBar, FilterChipButton;
import 'weekly_releases.dart';

/// « Sorties » (tab, `/releases`): the movies, new series and episodes released in the world, one
/// week at a time (API `/catalog/releases`, docs/sorties.md of the API). At the top, the week
/// (« Semaine précédente », « Cette semaine », « Semaine suivante »), its days (a press goes to the
/// day) and the type; then each day and its releases. A press on a release opens its title page.
class WeeklyReleasesScreen extends ConsumerStatefulWidget {
  const WeeklyReleasesScreen({super.key});

  @override
  ConsumerState<WeeklyReleasesScreen> createState() => _WeeklyReleasesScreenState();
}

class _WeeklyReleasesScreenState extends ConsumerState<WeeklyReleasesScreen> {
  static const _types = [('all', 'Tout'), ('movie', 'Films'), ('tv', 'Séries'), ('episode', 'Épisodes')];
  static const _months = [
    'janvier', 'février', 'mars', 'avril', 'mai', 'juin', //
    'juillet', 'août', 'septembre', 'octobre', 'novembre', 'décembre',
  ];
  static const _weekdays = ['lundi', 'mardi', 'mercredi', 'jeudi', 'vendredi', 'samedi', 'dimanche'];

  late DateTime _weekStart = _monday(DateTime.now());
  String _type = 'all';
  final _dayKeys = <String, GlobalKey>{};

  /// Calendar days, not 24 h steps: a week that changes to or from summer time keeps its days.
  static DateTime _plusDays(DateTime date, int days) => DateTime(date.year, date.month, date.day + days);

  static DateTime _monday(DateTime date) => _plusDays(date, 1 - date.weekday);

  static String _key(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  static String _capitalized(String word) => '${word[0].toUpperCase()}${word.substring(1)}';

  /// « Lun 30 », on a day's chip.
  static String _short(DateTime date) => '${_capitalized(_weekdays[date.weekday - 1].substring(0, 3))} ${date.day}';

  /// « Lundi 30 novembre », above a day's releases.
  static String _long(DateTime date) =>
      '${_capitalized(_weekdays[date.weekday - 1])} ${date.day} ${_months[date.month - 1]}';

  String get _period {
    final end = _plusDays(_weekStart, 6);
    if (_weekStart.year != end.year) {
      return 'Du ${_weekStart.day} ${_months[_weekStart.month - 1]} ${_weekStart.year} '
          'au ${end.day} ${_months[end.month - 1]} ${end.year}';
    }
    if (_weekStart.month != end.month) {
      return 'Du ${_weekStart.day} ${_months[_weekStart.month - 1]} au ${end.day} ${_months[end.month - 1]} ${end.year}';
    }
    return 'Du ${_weekStart.day} au ${end.day} ${_months[end.month - 1]} ${end.year}';
  }

  void _changeWeek(int weeks) => setState(() => _weekStart = _plusDays(_weekStart, 7 * weeks));

  void _thisWeek() {
    final today = DateTime.now();
    setState(() => _weekStart = _monday(today));
    _scrollTo(today);
  }

  /// Scrolls the list to [day] (its title at the top), once it is built.
  void _scrollTo(DateTime day) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _dayKeys[_key(day)]?.currentContext;
      if (target == null || !target.mounted) return;
      Scrollable.ensureVisible(
        target,
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
        alignment: 0.02,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final range = (from: _weekStart, to: _plusDays(_weekStart, 6), type: _type);
    final releases = ref.watch(weeklyReleasesProvider(range));
    final today = _key(DateTime.now());
    final days = [for (var i = 0; i < 7; i++) _plusDays(_weekStart, i)];
    final thisWeek = days.any((day) => _key(day) == today);

    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          VxPageHeader(
            title: 'Sorties',
            actions: [
              VxHeaderAction(
                icon: Icons.chevron_left_rounded,
                label: 'Semaine précédente',
                onPressed: () => _changeWeek(-1),
              ),
              VxHeaderAction(
                icon: Icons.today_rounded,
                label: 'Cette semaine',
                active: thisWeek,
                onPressed: _thisWeek,
              ),
              VxHeaderAction(
                icon: Icons.chevron_right_rounded,
                label: 'Semaine suivante',
                onPressed: () => _changeWeek(1),
              ),
            ],
            filters: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: layout.gutter),
                  child: Text(_period, style: VxText.body(layout.bodySize, color: VxColors.textSecondary)),
                ),
                SizedBox(height: layout.space(VxSpace.xs)),
                FilterBar(
                  child: FilterBar.chips(layout, [
                    for (final day in days)
                      FilterChipButton(
                        label: _short(day),
                        semanticLabel: _key(day) == today ? '${_long(day)}, aujourd’hui' : _long(day),
                        selected: _key(day) == today,
                        onPressed: () => _scrollTo(day),
                      ),
                  ]),
                ),
                FilterBar(
                  child: FilterBar.chips(layout, [
                    for (final (type, label) in _types)
                      FilterChipButton(
                        label: label,
                        selected: _type == type,
                        onPressed: () => setState(() => _type = type),
                      ),
                  ]),
                ),
              ],
            ),
          ),
          Expanded(
            child: switch (releases) {
              AsyncValue(value: final items?) => RefreshIndicator(
                onRefresh: () => ref.refresh(weeklyReleasesProvider(range).future),
                child: _calendar(context, days, items),
              ),
              AsyncValue(:final error?) => ErrorPanel(
                error: error,
                onRetry: () => ref.invalidate(weeklyReleasesProvider(range)),
              ),
              _ => const Center(child: CircularProgressIndicator()),
            },
          ),
        ],
      ),
    );
  }

  Widget _calendar(BuildContext context, List<DateTime> days, List<WeeklyRelease> items) {
    final layout = Layout.of(context);
    if (items.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: pageContentPadding(context),
        children: const [
          EmptyState(
            icon: Icons.event_busy_rounded,
            title: 'Aucune sortie cette semaine',
            message: 'Les dates viennent de TMDb et peuvent encore changer.',
          ),
        ],
      );
    }
    final today = _key(DateTime.now());
    final byDay = <String, List<WeeklyRelease>>{};
    for (final item in items) {
      final date = item.releaseDate;
      if (date != null) byDay.putIfAbsent(_key(date), () => []).add(item);
    }
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: pageContentPadding(context),
      children: [
        for (final day in days) ...[
          _DayTitle(
            key: _dayKeys.putIfAbsent(_key(day), GlobalKey.new),
            label: _long(day),
            today: _key(day) == today,
            count: byDay[_key(day)]?.length ?? 0,
          ),
          SizedBox(height: layout.titleGap),
          if (byDay[_key(day)] == null)
            Text('Aucune sortie annoncée', style: VxText.body(layout.captionSize, color: VxColors.textMuted))
          else
            for (final (i, item) in byDay[_key(day)]!.indexed) ...[
              if (i > 0) SizedBox(height: layout.listGap),
              _ReleaseCard(item: item),
            ],
          SizedBox(height: layout.sectionGap),
        ],
        Text(
          'Calendrier mondial d’après les dates de TMDb : les épisodes et les sorties par pays ne sont pas '
          'toujours renseignés.',
          textAlign: TextAlign.center,
          style: VxText.body(layout.captionSize, color: VxColors.textMuted),
        ),
      ],
    );
  }
}

/// A day's title: « Lundi 30 novembre », « AUJOURD’HUI » and its number of releases.
class _DayTitle extends StatelessWidget {
  const _DayTitle({super.key, required this.label, required this.today, required this.count});

  final String label;
  final bool today;
  final int count;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    return Row(
      children: [
        Expanded(child: Text(label, style: VxText.title(layout.sectionTitleSize))),
        if (today) VxBadge('AUJOURD’HUI', accent: true, fontSize: layout.size(11, tv: 16)),
        if (count > 0) ...[
          SizedBox(width: layout.space(VxSpace.xs)),
          Text('$count', style: VxText.body(layout.captionSize, color: VxColors.textSecondary)),
        ],
      ],
    );
  }
}

/// A release: its poster, its kind (« FILM », « NOUVELLE SÉRIE », « ÉPISODE »), its title, the
/// episode or the kind of release, the country and the beginning of its summary. A press opens
/// the title page.
class _ReleaseCard extends StatelessWidget {
  const _ReleaseCard({required this.item});

  final WeeklyRelease item;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final subtitle = item.isEpisode
        ? '${item.episodeCode} · ${item.episodeName ?? 'Épisode'}'
        : item.releaseType ?? item.categoryLabel;
    final country = item.countryCode ?? '';
    final radius = layout.size(VxRadius.card, tv: VxRadius.cardTv);
    final posterWidth = layout.size(76, tv: 120);

    return VxFocusable(
      borderRadius: radius,
      focusScale: 1.02,
      semanticLabel: '${item.categoryLabel} : ${item.title}, $subtitle',
      onPressed: item.tmdbId > 0 ? () => context.push('/title/${item.navigationType}/${item.tmdbId}') : null,
      child: Container(
        padding: EdgeInsets.all(layout.size(10, tv: 16)),
        decoration: BoxDecoration(
          color: VxColors.surface,
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(color: VxColors.surfaceHigh),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(VxRadius.poster),
              child: SizedBox(
                width: posterWidth,
                height: posterWidth * 1.5,
                child: NetImage(url: item.posterUrl, seed: item.tmdbId),
              ),
            ),
            SizedBox(width: layout.space(VxSpace.s)),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.categoryLabel.toUpperCase(),
                    style: VxText.body(layout.size(11, tv: 16), weight: FontWeight.w700, color: VxColors.accent),
                  ),
                  SizedBox(height: layout.space(VxSpace.xxs)),
                  Text(
                    item.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: VxText.title(layout.size(16, tv: 26)),
                  ),
                  SizedBox(height: layout.space(VxSpace.xxs)),
                  Text(
                    [subtitle, if (country.isNotEmpty) country].join(' · '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: VxText.body(layout.captionSize, color: VxColors.textSecondary),
                  ),
                  if (item.overview != null && item.overview!.isNotEmpty) ...[
                    SizedBox(height: layout.space(VxSpace.xxs)),
                    Text(
                      item.overview!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: VxText.body(layout.captionSize, color: VxColors.textSoft),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
