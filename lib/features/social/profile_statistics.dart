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
import '../../core/widgets/tabs.dart';
import '../auth/session.dart';
import '../network/profile_sections.dart' show frenchMonths, profileSectionLocation;
import '../tmdb/tmdb.dart' show formatReviewScore;
import 'profile_view.dart';

/// A trait of a viewer (`personality` of `GET /social/profiles/{username}/statistics`): « Oiseau de
/// nuit 🦉 », and why.
class PersonalityTrait {
  const PersonalityTrait({required this.key, required this.name, required this.emoji, required this.description});

  factory PersonalityTrait.fromJson(Map<String, dynamic> json) => PersonalityTrait(
    key: json['key'] as String? ?? '',
    name: json['name'] as String? ?? '',
    emoji: json['emoji'] as String? ?? '',
    description: json['description'] as String? ?? '',
  );

  final String key;
  final String name;
  final String emoji;
  final String description;
}

/// What a profile watched, over a year or ever (vixeo_backend/docs/social.md, « Statistiques »).
class ProfileStatistics {
  const ProfileStatistics({
    this.year,
    this.figures = const {},
    this.averageRating,
    this.genres = const [],
    this.months = const [],
    this.weekdays = const [],
    this.hours = const [],
    this.decades = const [],
    this.ratings = const [],
    this.topShows = const [],
    this.bestRated = const [],
    this.personality,
    this.traits = const [],
  });

  factory ProfileStatistics.fromJson(Map<String, dynamic> json) {
    final figures = json['figures'] is Map ? json['figures'] as Map : const {};
    List<Map<String, dynamic>> maps(Object? value) => [
      for (final item in value is List ? value : const []) ?(item is Map<String, dynamic> ? item : null),
    ];
    List<int> ints(Object? value) => [for (final item in value is List ? value : const []) (item as num?)?.toInt() ?? 0];
    final personality = json['personality'] is Map<String, dynamic> ? json['personality'] as Map<String, dynamic> : null;
    return ProfileStatistics(
      year: (json['year'] as num?)?.toInt(),
      figures: {
        for (final entry in figures.entries)
          if (entry.value is int) '${entry.key}': entry.value as int,
      },
      averageRating: (figures['average_rating'] as num?)?.toDouble(),
      genres: [
        for (final genre in maps(json['genres']))
          (name: genre['name'] as String? ?? '', count: (genre['count'] as num?)?.toInt() ?? 0),
      ],
      months: [
        for (final month in maps(json['months']))
          (month: month['month'] as String? ?? '', count: (month['count'] as num?)?.toInt() ?? 0),
      ],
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
      bestRated: [
        for (final title in maps(json['best_rated']))
          (
            path: '/title/${title['type']}/${title['id']}',
            title: title['title'] as String? ?? '',
            posterUrl: title['poster_url'] as String?,
            detail: '★ ${formatReviewScore((title['value'] as num?)?.toDouble() ?? 0)}/5',
          ),
      ],
      personality: personality == null ? null : PersonalityTrait.fromJson(personality),
      traits: [for (final trait in maps(personality?['traits'])) PersonalityTrait.fromJson(trait)],
    );
  }

  /// Null: since ever.
  final int? year;

  /// `titles`, `movies`, `shows`, `episodes`, `minutes`, `rewatches`, `reviews`, `comments`,
  /// `liked`, `to_watch`, `active_days`, `longest_streak`.
  final Map<String, int> figures;

  /// On the API's scale (0.5 to 10): shown out of 5.
  final double? averageRating;
  final List<({String name, int count})> genres;

  /// `2026-03`, oldest first.
  final List<({String month, int count})> months;

  /// Monday first.
  final List<int> weekdays;

  /// 0 h to 23 h.
  final List<int> hours;
  final List<({int decade, int count})> decades;

  /// Reviews by point, 1 to 10 (half a star each).
  final List<int> ratings;
  final List<StatTitle> topShows;
  final List<StatTitle> bestRated;

  /// The main trait (null: too little watched yet), then the others.
  final PersonalityTrait? personality;
  final List<PersonalityTrait> traits;

  int figure(String key) => figures[key] ?? 0;

  bool get isEmpty => figure('titles') == 0 && figure('episodes') == 0 && figure('reviews') == 0;
}

/// A title of the statistics: where it opens, its name, poster and a line (« 42 épisodes »).
typedef StatTitle = ({String path, String title, String? posterUrl, String detail});

String _plural(int n, String one, String many) => '$n ${n > 1 ? many : one}';

/// The statistics of [username] for a year (null: since ever).
final profileStatisticsProvider = FutureProvider.autoDispose.family<ProfileStatistics, (String, int?)>((
  ref,
  key,
) async {
  final json = await ref
      .read(apiClientProvider)
      .get(
        '/social/profiles/${Uri.encodeComponent(key.$1)}/statistics',
        query: {if (key.$2 != null) 'year': key.$2},
      );
  return ProfileStatistics.fromJson(json['data'] is Map<String, dynamic> ? json['data'] as Map<String, dynamic> : json);
});

/// The « Statistiques » tab of a profile page (developer's request, 07/12/2026: « un système complet
/// de statistiques et de personnalité »): this year, last year or since ever; the personality the
/// figures give (main trait and the others), the figures (time watched, titles, episodes,
/// reviews…), then month by month, the genres, the days and hours, the decades, the ratings given,
/// the shows most watched and the titles rated best.
class ProfileStatisticsSection extends ConsumerStatefulWidget {
  const ProfileStatisticsSection({super.key, required this.username, this.mine = false});

  final String username;
  final bool mine;

  @override
  ConsumerState<ProfileStatisticsSection> createState() => _ProfileStatisticsSectionState();
}

class _ProfileStatisticsSectionState extends ConsumerState<ProfileStatisticsSection> {
  /// 0: this year, 1: last year, 2: since ever.
  int _period = 0;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final now = DateTime.now().year;
    final year = switch (_period) {
      0 => now,
      1 => now - 1,
      _ => null,
    };
    final value = ref.watch(profileStatisticsProvider((widget.username, year)));
    final gap = SizedBox(height: layout.sectionGap);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ProfileColumn(
          child: VxTabs(
            labels: ['$now', '${now - 1}', 'Depuis toujours'],
            selected: _period,
            onSelected: (i) => setState(() => _period = i),
          ),
        ),
        gap,
        switch (value) {
          AsyncValue(:final value?) when value.isEmpty => EmptyState(
            icon: Icons.insights_rounded,
            title: 'Pas encore de statistiques',
            message: widget.mine
                ? 'Marquez des films et des épisodes comme vus, ou importez votre historique depuis « Paramètres » : '
                      'vos statistiques et votre personnalité de spectateur apparaîtront ici.'
                : 'Ses statistiques apparaîtront quand il aura vu des films et des séries.',
            fill: false,
          ),
          AsyncValue(:final value?) => _Statistics(
            statistics: value,
            mine: widget.mine,
            yearReview: year == null
                ? null
                : () => context.push(
                    profileSectionLocation(widget.mine ? null : widget.username, 'year-review', query: {'year': '$year'}),
                  ),
          ),
          AsyncValue(hasError: true) => ProfileSectionMessage(
            title: 'Statistiques',
            message: 'Impossible de charger les statistiques.',
            action: VxButton(
              label: 'Réessayer',
              kind: VxButtonKind.secondary,
              dense: true,
              onPressed: () => ref.invalidate(profileStatisticsProvider((widget.username, year))),
            ),
          ),
          _ => SizedBox(height: layout.size(240, tv: 400), child: const Center(child: CircularProgressIndicator())),
        },
      ],
    );
  }
}

class _Statistics extends StatelessWidget {
  const _Statistics({required this.statistics, required this.mine, this.yearReview});

  final ProfileStatistics statistics;
  final bool mine;
  final VoidCallback? yearReview;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final stats = statistics;
    final gap = SizedBox(height: layout.sectionGap);
    final time = watchTimeLabel(stats.figure('minutes'));
    final average = stats.averageRating;
    final figures = <_Figure>[
      (label: 'Temps de visionnage', value: time.shown, spoken: time.spoken, icon: Icons.schedule_rounded),
      _count('Films', stats.figure('movies'), Icons.movie_outlined),
      _count('Séries', stats.figure('shows'), Icons.tv_rounded),
      _count('Épisodes', stats.figure('episodes'), Icons.video_library_outlined),
      _count('Avis', stats.figure('reviews'), Icons.rate_review_outlined),
      (
        label: 'Note moyenne',
        value: average == null ? '–' : '${formatReviewScore(average, average: true)}/5',
        spoken: average == null ? 'aucune' : '${formatReviewScore(average, average: true)} sur 5',
        icon: Icons.star_outline_rounded,
      ),
      _count('Jours actifs', stats.figure('active_days'), Icons.calendar_month_outlined),
      _count('Jours de suite', stats.figure('longest_streak'), Icons.local_fire_department_outlined),
      _count('Revus', stats.figure('rewatches'), Icons.replay_rounded),
      _count('J’aime', stats.figure('liked'), Icons.favorite_border_rounded),
    ];
    final days = ['Lun', 'Mar', 'Mer', 'Jeu', 'Ven', 'Sam', 'Dim'];
    final longDays = ['lundi', 'mardi', 'mercredi', 'jeudi', 'vendredi', 'samedi', 'dimanche'];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (stats.personality case final main?) ...[
          ProfileColumn(child: _PersonalityCard(main: main, traits: stats.traits, mine: mine)),
          gap,
        ],
        const SectionHeader('En chiffres'),
        ProfileColumn(child: _Figures(figures: figures)),
        if (yearReview != null) ...[
          SizedBox(height: layout.space(VxSpace.m)),
          ProfileColumn(
            child: VxButton(
              label: mine ? 'Mon bilan ${stats.year}' : 'Son bilan ${stats.year}',
              icon: Icons.auto_awesome_rounded,
              kind: VxButtonKind.secondary,
              dense: true,
              onPressed: yearReview,
            ),
          ),
        ],
        if (stats.months.any((m) => m.count > 0)) ...[
          gap,
          const SectionHeader('Mois par mois'),
          ProfileColumn(
            child: _Columns(
              values: [for (final m in stats.months) m.count],
              labels: [for (final m in stats.months) _monthShort(m.month)],
              spoken: [for (final m in stats.months) _monthLong(m.month)],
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
          const SectionHeader('Mes notes'),
          ProfileColumn(
            child: _Columns(
              values: stats.ratings,
              labels: [for (var i = 1; i <= 10; i++) i.isEven ? '${i ~/ 2}★' : ''],
              spoken: [for (var i = 1; i <= 10; i++) '${formatReviewScore(i.toDouble())} étoiles'],
              unit: ('avis', 'avis'),
            ),
          ),
        ],
        if (stats.topShows.isNotEmpty) ...[
          gap,
          const SectionHeader('Séries les plus regardées'),
          _TitleRow(titles: stats.topShows),
        ],
        if (stats.bestRated.isNotEmpty) ...[
          gap,
          SectionHeader(mine ? 'Mes mieux notés' : 'Ses mieux notés'),
          _TitleRow(titles: stats.bestRated),
        ],
      ],
    );
  }

  static _Figure _count(String label, int value, IconData icon) =>
      (label: label, value: '$value', spoken: '$value', icon: icon);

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
}

typedef _Figure = ({String label, String value, String spoken, IconData icon});

/// The personality of a viewer: its main trait large, then the others.
class _PersonalityCard extends StatelessWidget {
  const _PersonalityCard({required this.main, required this.traits, required this.mine});

  final PersonalityTrait main;
  final List<PersonalityTrait> traits;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final radius = layout.size(VxRadius.card, tv: VxRadius.cardTv);
    return Semantics(
      container: true,
      label: '${mine ? 'Votre personnalité' : 'Sa personnalité'} : ${main.name}. ${main.description}',
      child: Container(
        padding: EdgeInsets.all(layout.space(VxSpace.m)),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [VxColors.accent.withValues(alpha: 0.22), VxColors.surfaceHigh],
          ),
          border: Border.all(color: VxColors.accent.withValues(alpha: 0.35)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExcludeSemantics(
              child: Row(
                children: [
                  Text(main.emoji, style: TextStyle(fontSize: layout.size(44, tv: 72))),
                  SizedBox(width: layout.space(VxSpace.s)),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          (mine ? 'Votre personnalité' : 'Sa personnalité').toUpperCase(),
                          style: VxText.body(
                            layout.size(11, tv: 18),
                            weight: FontWeight.w700,
                            color: VxColors.accent,
                          ).copyWith(letterSpacing: 0.6),
                        ),
                        SizedBox(height: layout.space(VxSpace.xxs)),
                        Text(main.name, style: VxText.title(layout.size(22, tv: 38))),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: layout.space(VxSpace.s)),
            ExcludeSemantics(
              child: Text(main.description, style: VxText.body(layout.bodySize, color: VxColors.textSoft)),
            ),
            if (traits.isNotEmpty) ...[
              SizedBox(height: layout.space(VxSpace.m)),
              for (final (i, trait) in traits.indexed) ...[
                if (i > 0) SizedBox(height: layout.space(VxSpace.s)),
                Semantics(
                  label: '${trait.name} : ${trait.description}',
                  excludeSemantics: true,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(trait.emoji, style: TextStyle(fontSize: layout.size(22, tv: 36))),
                      SizedBox(width: layout.space(VxSpace.s)),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(trait.name, style: VxText.title(layout.size(15, tv: 26))),
                            Text(
                              trait.description,
                              style: VxText.body(layout.captionSize, color: VxColors.textSecondary),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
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
