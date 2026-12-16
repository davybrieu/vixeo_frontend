import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/design.dart';
import '../../core/device/layout.dart';
import '../../core/theme.dart';
import '../../core/widgets/card.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/focus_navigation.dart';
import '../../core/widgets/focusable.dart';
import '../../core/widgets/choice.dart';
import '../../core/widgets/filter_menu.dart';
import '../../core/widgets/page_header.dart';
import '../auth/session.dart';
import '../catalog/models.dart' show formatCount;
import '../network/profile_sections.dart' show frenchMonths;
import '../tmdb/tmdb.dart' show formatReviewScore;
import 'profile_view.dart';

/// A style of a viewer (`styles` of the statistics, like Bingers): « Cinéphile 🎬 », why, and where
/// the profile stands among the viewers of Vixeo (« Top 3 % des utilisateurs de Vixeo »).
class ViewerStyle {
  const ViewerStyle({
    required this.key,
    required this.name,
    required this.emoji,
    required this.description,
    required this.topPercent,
  });

  factory ViewerStyle.fromJson(Map<String, dynamic> json) => ViewerStyle(
    key: json['key'] as String? ?? '',
    name: json['name'] as String? ?? '',
    emoji: json['emoji'] as String? ?? '',
    description: json['description'] as String? ?? '',
    topPercent: (json['top_percent'] as num?)?.toInt() ?? 100,
  );

  final String key;
  final String name;
  final String emoji;
  final String description;

  /// 1 to 100.
  final int topPercent;

  String get rankLabel => 'Top $topPercent % des utilisateurs de Vixeo';
}

/// What a profile watched over a period (vixeo_backend/docs/social.md, « Statistiques »).
class ProfileStatistics {
  const ProfileStatistics({
    this.year,
    this.period,
    this.type,
    this.figures = const {},
    this.averageRating,
    this.genres = const [],
    this.months = const [],
    this.timeline = const [],
    this.timelineByDay = false,
    this.weekdays = const [],
    this.hours = const [],
    this.decades = const [],
    this.ratings = const [],
    this.topShows = const [],
    this.styles = const [],
  });

  factory ProfileStatistics.fromJson(Map<String, dynamic> json) {
    final figures = json['figures'] is Map ? json['figures'] as Map : const {};
    List<Map<String, dynamic>> maps(Object? value) => [
      for (final item in value is List ? value : const []) ?(item is Map<String, dynamic> ? item : null),
    ];
    List<int> ints(Object? value) => [for (final item in value is List ? value : const []) (item as num?)?.toInt() ?? 0];
    final months = [
      for (final month in maps(json['months']))
        (month: month['month'] as String? ?? '', count: (month['count'] as num?)?.toInt() ?? 0),
    ];
    return ProfileStatistics(
      year: (json['year'] as num?)?.toInt(),
      period: json['period'] as String?,
      type: json['type'] as String?,
      figures: {
        for (final entry in figures.entries)
          if (entry.value is int) '${entry.key}': entry.value as int,
      },
      averageRating: (figures['average_rating'] as num?)?.toDouble(),
      genres: [
        for (final genre in maps(json['genres']))
          (name: genre['name'] as String? ?? '', count: (genre['count'] as num?)?.toInt() ?? 0),
      ],
      months: months,
      // An API from before 16/12/2026 has no timeline: its months.
      timeline: json['timeline'] is List
          ? [
              for (final point in maps(json['timeline']))
                (date: point['date'] as String? ?? '', count: (point['count'] as num?)?.toInt() ?? 0),
            ]
          : [for (final m in months) (date: m.month, count: m.count)],
      timelineByDay: json['timeline_unit'] == 'day',
      weekdays: ints(json['weekdays']),
      hours: ints(json['hours']),
      decades: [
        for (final decade in maps(json['decades']))
          (decade: (decade['decade'] as num?)?.toInt() ?? 0, count: (decade['count'] as num?)?.toInt() ?? 0),
      ],
      ratings: ints(json['ratings']),
      topShows: [
        for (final show in maps(json['top_shows']))
          (
            path: '/title/tv/${show['id']}',
            title: show['title'] as String? ?? '',
            posterUrl: show['poster_url'] as String?,
            detail: _plural((show['episodes'] as num?)?.toInt() ?? 0, 'épisode', 'épisodes'),
          ),
      ],
      styles: [for (final style in maps(json['styles'])) ViewerStyle.fromJson(style)],
    );
  }

  /// A past year, else null.
  final int? year;

  /// `week`, `month`, `year`, `all` (null: a past [year]).
  final String? period;

  /// `movie`, `tv`; null: both.
  final String? type;

  /// `titles`, `movies`, `shows`, `episodes`, `minutes`, `rewatches`, `reviews`, `comments`,
  /// `liked`, `to_watch`, `active_days`, `longest_streak`.
  final Map<String, int> figures;

  /// On the API's scale (0.5 to 10): shown out of 5.
  final double? averageRating;
  final List<({String name, int count})> genres;

  /// `2026-03`, oldest first.
  final List<({String month, int count})> months;

  /// The period day by day (`2026-12-14`: this week, this month) or month by month (`2026-03`).
  final List<({String date, int count})> timeline;
  final bool timelineByDay;

  /// Monday first.
  final List<int> weekdays;

  /// 0 h to 23 h.
  final List<int> hours;
  final List<({int decade, int count})> decades;

  /// Reviews by point, 1 to 10 (half a star each).
  final List<int> ratings;
  final List<StatTitle> topShows;

  /// The viewer's styles, the best placed first (none: too little watched yet).
  final List<ViewerStyle> styles;

  int figure(String key) => figures[key] ?? 0;

  bool get isEmpty => figure('titles') == 0 && figure('episodes') == 0 && figure('reviews') == 0;
}

/// A title of the statistics: where it opens, its name, poster and a line (« 42 épisodes »).
typedef StatTitle = ({String path, String title, String? posterUrl, String detail});

String _plural(int n, String one, String many) => '$n ${n > 1 ? many : one}';

/// Which statistics: whose ([username]), over which [period] (`week`, `month`, `year`, `all`, or a
/// past year written `2025`), of which [type] (`movie`, `tv`; null: both).
typedef StatsQuery = ({String username, String period, String? type});

/// The periods offered (developer's request, 16/12/2026: « par semaine, mois… »), then the past years.
List<(String, String)> statsPeriods() {
  final now = DateTime.now().year;
  return [
    ('all', 'Depuis toujours'),
    ('week', 'Cette semaine'),
    ('month', 'Ce mois-ci'),
    ('year', 'Cette année'),
    for (var y = now - 1; y > now - 5; y--) ('$y', 'En $y'),
  ];
}

String statsPeriodLabel(String period) =>
    statsPeriods().firstWhere((p) => p.$1 == period, orElse: () => ('all', 'Depuis toujours')).$2;

/// « Films et séries » (null), « Films », « Séries ».
const statsTypes = <(String?, String)>[(null, 'Films et séries'), ('movie', 'Films'), ('tv', 'Séries')];

String statsTypeLabel(String? type) => statsTypes.firstWhere((t) => t.$1 == type).$2;

/// The statistics of a [StatsQuery].
final profileStatisticsProvider = FutureProvider.autoDispose.family<ProfileStatistics, StatsQuery>((ref, key) async {
  final year = int.tryParse(key.period);
  final json = await ref
      .read(apiClientProvider)
      .get(
        '/social/profiles/${Uri.encodeComponent(key.username)}/statistics',
        query: {
          if (year != null) 'year': year else if (key.period != 'all') 'period': key.period,
          'type': ?key.type,
        },
      );
  return ProfileStatistics.fromJson(json['data'] is Map<String, dynamic> ? json['data'] as Map<String, dynamic> : json);
});

/// Where a profile's statistics page is: `/profile/statistics` (mine) or
/// `/member/max/statistics`.
String statisticsLocation({String? member}) =>
    member == null ? StatisticsScreen.location : '/member/${Uri.encodeComponent(member)}/statistics';

/// The statistics on a profile page (developer's request, 16/12/2026: « mettre en avant son temps
/// de visionnage et le nombre de films séries vus ainsi que son trait de personnalité », no
/// « Statistiques » tab any more): one card, under the header, since ever: the time watched in
/// large, the films, shows and episodes, then the viewer's first style (« 🎬 Cinéphile · Top 3 % »).
/// A press opens the whole statistics ([StatisticsScreen]). A member who watched nothing: no card.
class ProfileStatsCard extends ConsumerWidget {
  const ProfileStatsCard({super.key, required this.username, this.mine = false, this.autofocus = false});

  final String username;
  final bool mine;

  /// Takes the focus on arrival (TV, my page: its header has no button).
  final bool autofocus;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = Layout.of(context);
    final value = ref.watch(profileStatisticsProvider((username: username, period: 'all', type: null)));
    final stats = value.value;
    if (stats == null && value.hasError) return const SizedBox.shrink();
    if (stats != null && stats.isEmpty && !mine) return const SizedBox.shrink();
    final location = statisticsLocation(member: mine ? null : username);
    final radius = layout.size(VxRadius.card, tv: VxRadius.cardTv);
    final pad = layout.space(VxSpace.s);
    final time = watchTimeLabel(stats?.figure('minutes') ?? 0);
    final style = stats?.styles.firstOrNull;
    final counts = <({String value, String label, String spoken})>[
      for (final (key, one, many) in [('movies', 'film', 'films'), ('shows', 'série', 'séries'), ('episodes', 'épisode', 'épisodes')])
        (
          value: formatCount(stats?.figure(key) ?? 0),
          label: (stats?.figure(key) ?? 0) > 1 ? many : one,
          spoken: _plural(stats?.figure(key) ?? 0, one, many),
        ),
    ];
    final spoken = stats == null
        ? 'Statistiques'
        : [
            'Statistiques : ${time.spoken} de visionnage',
            counts.map((c) => c.spoken).join(', '),
            if (style != null) '${style.name}, top ${style.topPercent} %',
            'Voir toutes les statistiques',
          ].join('. ');
    return ProfileColumn(
      child: VxFocusable(
        onPressed: () => context.push(location),
        autofocus: autofocus,
        borderRadius: radius,
        focusScale: 1.02,
        semanticLabel: spoken,
        child: Container(
          padding: EdgeInsets.all(pad),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(radius),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [VxColors.accent.withValues(alpha: 0.16), VxColors.surface],
            ),
            border: Border.all(color: VxColors.accent.withValues(alpha: 0.22)),
          ),
          child: AnimatedOpacity(
            // Its place is kept while it loads: nothing under it moves.
            opacity: stats == null ? 0.4 : 1,
            duration: const Duration(milliseconds: 200),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'STATISTIQUES',
                        style: VxText.body(
                          layout.size(12, tv: 20),
                          weight: FontWeight.w600,
                          color: VxColors.textSecondary,
                        ).copyWith(letterSpacing: 0.8),
                      ),
                    ),
                    Text(
                      'Tout voir',
                      style: VxText.body(layout.size(13, tv: 21), weight: FontWeight.w600, color: VxColors.accent),
                    ),
                    Icon(Icons.chevron_right_rounded, size: layout.size(20, tv: 32), color: VxColors.accent),
                  ],
                ),
                SizedBox(height: layout.space(VxSpace.xs)),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(time.shown, maxLines: 1, style: VxText.title(layout.size(32, tv: 54)).copyWith(height: 1.1)),
                ),
                Text(
                  'de visionnage',
                  style: VxText.body(layout.size(13, tv: 21), color: VxColors.textSecondary),
                ),
                SizedBox(height: pad),
                Row(
                  children: [
                    for (final (i, count) in counts.indexed) ...[
                      if (i > 0) SizedBox(width: pad),
                      Expanded(child: _InlineFigure(value: count.value, label: count.label)),
                    ],
                  ],
                ),
                if (style != null) ...[
                  SizedBox(height: pad),
                  Container(height: 1, color: VxColors.line),
                  SizedBox(height: layout.space(VxSpace.xs)),
                  Row(
                    children: [
                      Text(style.emoji, style: TextStyle(fontSize: layout.size(20, tv: 34))),
                      SizedBox(width: layout.space(VxSpace.xs)),
                      Flexible(
                        child: Text(
                          style.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: VxText.body(layout.size(15, tv: 24), weight: FontWeight.w700),
                        ),
                      ),
                      SizedBox(width: layout.space(VxSpace.xs)),
                      Text(
                        'Top ${style.topPercent} %',
                        style: VxText.body(layout.size(13, tv: 21), weight: FontWeight.w700, color: VxColors.accent),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// « 20 » over « films », in the card of the profile.
class _InlineFigure extends StatelessWidget {
  const _InlineFigure({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(value, maxLines: 1, style: VxText.title(layout.size(20, tv: 34))),
        ),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: VxText.body(layout.size(12, tv: 20), color: VxColors.textSecondary),
        ),
      ],
    );
  }
}

/// A profile's whole statistics (developer's request, 16/12/2026, like Bingers: their own page,
/// opened by [ProfileStatsCard]; `/profile/statistics`, `/member/max/statistics`): « Filtrer » at the
/// top right (« Période » : depuis toujours by default, cette semaine, ce mois-ci, cette année, a past
/// year; « Contenu » : films et séries by default, films, séries); then the time watched and the
/// films, shows and episodes of the period, the viewer's styles, the other figures, the period day by
/// day or month by month, the genres, the days and hours, the decades, the ratings and the shows
/// most watched.
class StatisticsScreen extends ConsumerStatefulWidget {
  const StatisticsScreen({super.key, this.username});

  /// `/profile/statistics`: mine.
  static const location = '/profile/statistics';

  /// A member's; null: mine.
  final String? username;

  @override
  ConsumerState<StatisticsScreen> createState() => _StatisticsScreenState();
}

class _StatisticsScreenState extends ConsumerState<StatisticsScreen> {
  String _period = 'all';
  String? _type;

  bool get _filtered => _period != 'all' || _type != null;

  Future<void> _filter() => showFilterMenu(
    context,
    items: () => [
      FilterMenuItem('Période', statsPeriodLabel(_period), () async {
        final choice = await showVxChoice<String>(
          context,
          title: 'Période',
          options: statsPeriods(),
          selected: _period,
        );
        if (choice != null && mounted) setState(() => _period = choice.$1 ?? 'all');
      }),
      FilterMenuItem('Contenu', statsTypeLabel(_type), () async {
        final choice = await showVxChoice<String?>(context, title: 'Contenu', options: statsTypes, selected: _type);
        if (choice != null && mounted) setState(() => _type = choice.$1);
      }),
    ],
    onReset: () => _filtered
        ? () => setState(() {
            _period = 'all';
            _type = null;
          })
        : null,
  );

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final session = ref.watch(sessionProvider);
    final mine = widget.username == null || widget.username == session.profile?.username;
    final username = widget.username ?? session.profile?.username ?? '';
    final query = (username: username, period: _period, type: _type);
    final value = ref.watch(profileStatisticsProvider(query));
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            VxPageHeader(
              title: mine ? 'Mes statistiques' : 'Statistiques',
              back: true,
              actions: [FilterAction(active: _filtered, onPressed: _filter)],
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: () => ref.refresh(profileStatisticsProvider(query).future),
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: EdgeInsets.only(top: layout.space(VxSpace.xs), bottom: pageBottomPadding(context)),
                  children: [
                    switch (value) {
                      AsyncValue(:final value?) when value.isEmpty => EmptyState(
                        icon: Icons.insights_rounded,
                        title: 'Pas encore de statistiques',
                        message: _filtered
                            ? 'Rien de vu sur cette période. Changez de période ou de contenu avec « Filtrer ».'
                            : mine
                            ? 'Marquez des films et des épisodes comme vus, ou importez votre historique depuis '
                                  '« Paramètres » : vos statistiques et vos styles de spectateur apparaîtront ici.'
                            : 'Ses statistiques apparaîtront quand il aura vu des films et des séries.',
                      ),
                      AsyncValue(:final value?) => _Statistics(
                        statistics: value,
                        mine: mine,
                        periodLabel: statsPeriodLabel(_period),
                        type: _type,
                      ),
                      AsyncValue(hasError: true) => EmptyState(
                        icon: Icons.cloud_off_rounded,
                        title: 'Impossible de charger les statistiques',
                        action: VxButton(
                          label: 'Réessayer',
                          kind: VxButtonKind.secondary,
                          onPressed: () => ref.invalidate(profileStatisticsProvider(query)),
                        ),
                      ),
                      _ => SizedBox(
                        height: layout.size(320, tv: 500),
                        child: const Center(child: CircularProgressIndicator()),
                      ),
                    },
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Statistics extends StatelessWidget {
  const _Statistics({required this.statistics, required this.mine, required this.periodLabel, required this.type});

  final ProfileStatistics statistics;
  final bool mine;
  final String periodLabel;
  final String? type;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final stats = statistics;
    final gap = SizedBox(height: layout.sectionGap);
    final average = stats.averageRating;
    final figures = <_Figure>[
      _count('Avis', stats.figure('reviews'), Icons.rate_review_outlined),
      (
        label: 'Note moyenne',
        value: average == null ? '–' : '${formatReviewScore(average, average: true)}/5',
        spoken: average == null ? 'aucune' : '${formatReviewScore(average, average: true)} sur 5',
        icon: Icons.star_outline_rounded,
      ),
      _count('Revus', stats.figure('rewatches'), Icons.replay_rounded),
      _count('J’aime', stats.figure('liked'), Icons.favorite_border_rounded),
    ];
    final days = ['Lun', 'Mar', 'Mer', 'Jeu', 'Ven', 'Sam', 'Dim'];
    final longDays = ['lundi', 'mardi', 'mercredi', 'jeudi', 'vendredi', 'samedi', 'dimanche'];
    final timeline = stats.timeline;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ProfileColumn(
          child: _Overview(statistics: stats, caption: [periodLabel, if (type != null) statsTypeLabel(type)].join(' · ')),
        ),
        // Like Bingers: the styles, each with where it stands among the viewers of Vixeo.
        if (stats.styles.isNotEmpty) ...[
          gap,
          SectionHeader(mine ? 'Mes styles' : 'Ses styles'),
          ProfileColumn(
            child: Column(
              children: [
                for (final (i, style) in stats.styles.indexed) ...[
                  if (i > 0) SizedBox(height: layout.listGap),
                  _StyleCard(style: style, first: i == 0),
                ],
              ],
            ),
          ),
        ],
        gap,
        const SectionHeader('En chiffres'),
        ProfileColumn(child: _Figures(figures: figures)),
        if (timeline.any((t) => t.count > 0)) ...[
          gap,
          SectionHeader(stats.timelineByDay ? 'Jour par jour' : 'Mois par mois'),
          ProfileColumn(
            child: _Columns(
              values: [for (final t in timeline) t.count],
              labels: [
                for (final (i, t) in timeline.indexed)
                  stats.timelineByDay
                      ? (timeline.length <= 7 ? days[i % 7] : _dayLabel(t.date, i, timeline.length))
                      : _monthShort(t.date),
              ],
              spoken: [for (final t in timeline) stats.timelineByDay ? _dayLong(t.date) : _monthLong(t.date)],
              unit: ('visionnage', 'visionnages'),
            ),
          ),
        ],
        if (stats.genres.isNotEmpty) ...[
          gap,
          const SectionHeader('Genres préférés'),
          ProfileColumn(
            child: _Bars(entries: [for (final g in stats.genres.take(8)) (label: g.name, value: g.count)]),
          ),
        ],
        if (stats.weekdays.length == 7 && stats.weekdays.any((d) => d > 0)) ...[
          gap,
          const SectionHeader('Jours de la semaine'),
          ProfileColumn(
            child: _Columns(values: stats.weekdays, labels: days, spoken: longDays, unit: ('visionnage', 'visionnages')),
          ),
        ],
        if (stats.hours.length == 24 && stats.hours.any((h) => h > 0)) ...[
          gap,
          const SectionHeader('Heures de la journée'),
          ProfileColumn(
            child: _Columns(
              values: stats.hours,
              labels: [for (var h = 0; h < 24; h++) h % 6 == 0 ? '$h h' : ''],
              spoken: [for (var h = 0; h < 24; h++) '$h heures'],
              unit: ('visionnage', 'visionnages'),
            ),
          ),
        ],
        if (stats.decades.isNotEmpty) ...[
          gap,
          const SectionHeader('Par décennie'),
          ProfileColumn(
            child: _Bars(entries: [for (final d in stats.decades) (label: 'Années ${d.decade}', value: d.count)]),
          ),
        ],
        if (stats.ratings.length == 10 && stats.ratings.any((r) => r > 0)) ...[
          gap,
          SectionHeader(mine ? 'Mes notes' : 'Ses notes'),
          ProfileColumn(
            child: _Columns(
              values: stats.ratings,
              labels: [for (var i = 1; i <= 10; i++) i.isEven ? '${i ~/ 2}★' : ''],
              spoken: [for (var i = 1; i <= 10; i++) '${formatReviewScore(i.toDouble())} étoiles'],
              unit: ('avis', 'avis'),
            ),
          ),
        ],
        if (stats.topShows.isNotEmpty && type != 'movie') ...[
          gap,
          const SectionHeader('Séries les plus regardées'),
          _TitleRow(titles: stats.topShows),
        ],
      ],
    );
  }

  static _Figure _count(String label, int value, IconData icon) =>
      (label: label, value: formatCount(value), spoken: '$value', icon: icon);

  static String _monthShort(String month) {
    final index = int.tryParse(month.split('-').last) ?? 0;
    if (index < 1 || index > 12) return month;
    final name = frenchMonths[index - 1];
    return name.length <= 4 ? name : '${name.substring(0, 3)}.';
  }

  static String _monthLong(String month) {
    final parts = month.split('-');
    final index = int.tryParse(parts.last) ?? 0;
    if (index < 1 || index > 12) return month;
    return '${frenchMonths[index - 1]} ${parts.first}';
  }

  /// The days of a month: 1, 5, 10, 15… written, the others left blank.
  static String _dayLabel(String date, int index, int length) {
    final day = index + 1;
    return day == 1 || day % 5 == 0 ? '$day' : '';
  }

  static String _dayLong(String date) {
    final parsed = DateTime.tryParse(date);
    if (parsed == null) return date;
    return '${parsed.day} ${frenchMonths[parsed.month - 1]}';
  }
}

/// The top of the statistics page: the time watched over the period in large (its [caption]: « Cette
/// semaine · Films »), then the films, shows and episodes (only those of the content chosen).
class _Overview extends StatelessWidget {
  const _Overview({required this.statistics, required this.caption});

  final ProfileStatistics statistics;
  final String caption;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final stats = statistics;
    final time = watchTimeLabel(stats.figure('minutes'));
    final radius = layout.size(VxRadius.card, tv: VxRadius.cardTv);
    final pad = layout.space(VxSpace.s);
    final counts = [
      if (stats.type != 'tv') ('movies', 'film', 'films'),
      if (stats.type != 'movie') ...[('shows', 'série', 'séries'), ('episodes', 'épisode', 'épisodes')],
    ];
    return Semantics(
      container: true,
      label: [
        '$caption : ${time.spoken} de visionnage',
        for (final (key, one, many) in counts) _plural(stats.figure(key), one, many),
      ].join(', '),
      excludeSemantics: true,
      child: Container(
        padding: EdgeInsets.all(pad),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [VxColors.accent.withValues(alpha: 0.18), VxColors.surface],
          ),
          border: Border.all(color: VxColors.accent.withValues(alpha: 0.22)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              caption.toUpperCase(),
              style: VxText.body(
                layout.size(12, tv: 20),
                weight: FontWeight.w600,
                color: VxColors.textSecondary,
              ).copyWith(letterSpacing: 0.8),
            ),
            SizedBox(height: layout.space(VxSpace.xs)),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(time.shown, maxLines: 1, style: VxText.title(layout.size(40, tv: 64)).copyWith(height: 1.1)),
            ),
            Text('de visionnage', style: VxText.body(layout.size(14, tv: 22), color: VxColors.textSecondary)),
            SizedBox(height: pad),
            Row(
              children: [
                for (final (i, (key, one, many)) in counts.indexed) ...[
                  if (i > 0) SizedBox(width: pad),
                  Expanded(
                    child: _InlineFigure(value: formatCount(stats.figure(key)), label: stats.figure(key) > 1 ? many : one),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

typedef _Figure = ({String label, String value, String spoken, IconData icon});

/// A style of the viewer: its emoji, its name, why, and « Top 3 % des utilisateurs de Vixeo » (in the
/// jade gradient for the best placed one).
class _StyleCard extends StatelessWidget {
  const _StyleCard({required this.style, required this.first});

  final ViewerStyle style;
  final bool first;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final radius = layout.size(VxRadius.card, tv: VxRadius.cardTv);
    return Semantics(
      container: true,
      label: '${style.name}, ${style.rankLabel}. ${style.description}',
      excludeSemantics: true,
      child: Container(
        padding: EdgeInsets.all(layout.space(VxSpace.s)),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          gradient: first
              ? LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [VxColors.accent.withValues(alpha: 0.22), VxColors.surfaceHigh],
                )
              : null,
          color: first ? null : VxColors.surface,
          border: Border.all(color: first ? VxColors.accent.withValues(alpha: 0.35) : VxColors.line),
        ),
        child: Row(
          children: [
            Container(
              width: layout.size(52, tv: 84),
              height: layout.size(52, tv: 84),
              alignment: Alignment.center,
              decoration: const BoxDecoration(color: VxColors.surfaceHigh, shape: BoxShape.circle),
              child: Text(style.emoji, style: TextStyle(fontSize: layout.size(26, tv: 42))),
            ),
            SizedBox(width: layout.space(VxSpace.s)),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(style.name, style: VxText.title(layout.size(17, tv: 28))),
                  SizedBox(height: layout.space(VxSpace.xxs)),
                  Text(
                    style.rankLabel,
                    style: VxText.body(layout.captionSize, weight: FontWeight.w700, color: VxColors.accent),
                  ),
                  SizedBox(height: layout.space(VxSpace.xxs)),
                  Text(style.description, style: VxText.body(layout.captionSize, color: VxColors.textSecondary)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The figures, two (TV: five) to a line.
class _Figures extends StatelessWidget {
  const _Figures({required this.figures});

  final List<_Figure> figures;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final gap = layout.space(VxSpace.xs);
    final perLine = layout.isPhone ? 2 : (layout.isLarge ? 5 : 3);
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = (constraints.maxWidth - gap * (perLine - 1)) / perLine;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final figure in figures)
              SizedBox(width: width, child: _FigureCard(figure: figure)),
          ],
        );
      },
    );
  }
}

class _FigureCard extends StatelessWidget {
  const _FigureCard({required this.figure});

  final _Figure figure;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    return Semantics(
      container: true,
      label: '${figure.label} : ${figure.spoken}',
      excludeSemantics: true,
      child: VxCard(
        padding: EdgeInsets.all(layout.space(VxSpace.s)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(figure.icon, size: layout.size(18, tv: 30), color: VxColors.accent),
            SizedBox(height: layout.space(VxSpace.xs)),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(figure.value, maxLines: 1, style: VxText.title(layout.size(20, tv: 36))),
            ),
            SizedBox(height: layout.space(VxSpace.xxs)),
            Text(
              figure.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: VxText.body(layout.captionSize, color: VxColors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}

/// Horizontal bars: a name, its bar (the largest fills the line) and its number.
class _Bars extends StatelessWidget {
  const _Bars({required this.entries});

  final List<({String label, int value})> entries;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final most = entries.fold<int>(1, (max, e) => math.max(max, e.value));
    final height = layout.size(10, tv: 16);
    return Column(
      children: [
        for (final (i, entry) in entries.indexed) ...[
          if (i > 0) SizedBox(height: layout.space(VxSpace.xs)),
          Semantics(
            label: '${entry.label} : ${entry.value}',
            excludeSemantics: true,
            child: Row(
              children: [
                SizedBox(
                  width: layout.size(120, tv: 220),
                  child: Text(
                    entry.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: VxText.body(layout.captionSize, color: VxColors.textSoft),
                  ),
                ),
                SizedBox(width: layout.space(VxSpace.xs)),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(height / 2),
                    child: Stack(
                      children: [
                        Container(height: height, color: VxColors.surfaceHigh),
                        FractionallySizedBox(
                          widthFactor: entry.value / most,
                          child: Container(
                            height: height,
                            decoration: const BoxDecoration(gradient: VxColors.accentGradientHorizontal),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SizedBox(width: layout.space(VxSpace.xs)),
                SizedBox(
                  width: layout.size(36, tv: 60),
                  child: Text(
                    '${entry.value}',
                    textAlign: TextAlign.right,
                    style: VxText.body(layout.captionSize, weight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// Vertical bars side by side, their [labels] under them (the most frequent in the accent color).
class _Columns extends StatelessWidget {
  const _Columns({required this.values, required this.labels, required this.spoken, required this.unit});

  final List<int> values;
  final List<String> labels;
  final List<String> spoken;
  final (String, String) unit;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final most = values.fold<int>(1, math.max);
    final height = layout.size(110, tv: 180);
    final gap = values.length > 12 ? 2.0 : layout.space(VxSpace.xxs);
    return SizedBox(
      height: height + layout.size(22, tv: 34),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final (i, value) in values.indexed) ...[
            if (i > 0) SizedBox(width: gap),
            Expanded(
              child: Semantics(
                label: '${spoken[i]} : $value ${value > 1 ? unit.$2 : unit.$1}',
                excludeSemantics: true,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Container(
                      height: math.max(2, height * value / most),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.vertical(top: Radius.circular(layout.size(4, tv: 6))),
                        color: value == most && value > 0 ? VxColors.accent : VxColors.accent.withValues(alpha: 0.35),
                      ),
                    ),
                    SizedBox(height: layout.size(6, tv: 10)),
                    SizedBox(
                      height: layout.size(16, tv: 24),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          labels[i],
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.visible,
                          style: VxText.body(layout.size(11, tv: 18), color: VxColors.textSecondary),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Titles in a row: poster, name and a line; a press opens the title.
class _TitleRow extends StatelessWidget {
  const _TitleRow({required this.titles});

  final List<StatTitle> titles;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final width = layout.size(110, tv: 180);
    final poster = width * 1.5;
    return FocusTraversalGroup(
      policy: vxTraversalPolicy,
      child: SizedBox(
        height: poster + layout.size(52, tv: 84) + (layout.isLarge ? layout.tv(16) * 2 : 0),
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          padding: EdgeInsets.symmetric(horizontal: layout.gutter, vertical: layout.isLarge ? layout.tv(16) : 0),
          itemCount: titles.length,
          separatorBuilder: (_, _) => SizedBox(width: layout.cardGap),
          itemBuilder: (context, i) {
            final title = titles[i];
            return VxFocusable(
              semanticLabel: '${title.title}, ${title.detail}',
              borderRadius: VxRadius.poster,
              onPressed: () => context.push(title.path),
              child: SizedBox(
                width: width,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(VxRadius.poster),
                      child: SizedBox(
                        width: width,
                        height: poster,
                        child: NetImage(url: title.posterUrl, seed: i, fallback: Center(child: Text(title.title))),
                      ),
                    ),
                    SizedBox(height: layout.space(VxSpace.xxs)),
                    Text(
                      title.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: VxText.body(layout.captionSize, weight: FontWeight.w600),
                    ),
                    Text(
                      title.detail,
                      maxLines: 1,
                      style: VxText.body(layout.size(12, tv: 20), color: VxColors.accent),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
