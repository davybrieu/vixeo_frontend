import 'dart:math' show max;
import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/design.dart';
import '../../core/device/layout.dart';
import '../../core/local_store.dart';
import '../../core/share.dart';
import '../../core/theme.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/focusable.dart';
import '../../core/widgets/menu.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/focus_navigation.dart';
import '../auth/session.dart';
import '../cinemas/film_cinemas.dart';
import '../library/actions.dart';
import '../network/actions.dart' show canRecommend, recommendToFriend;
import '../profiles/no_spoiler.dart';
import '../ratings/rating_view.dart';
import '../ratings/ratings_sheet.dart';
import '../search/filter_bar.dart';
import '../tmdb/rating_buttons.dart';
import '../tmdb/tmdb.dart';
import 'artwork.dart';
import 'artwork_screen.dart';
import 'catalog_repository.dart';
import 'list_screen.dart';
import 'description_screen.dart';
import 'models.dart';
import 'widgets.dart';
import 'title_shortcuts.dart';

/// Movie or TV show page.
class DetailsScreen extends ConsumerWidget {
  const DetailsScreen({super.key, required this.type, required this.id});

  final MediaType type;
  final int id;


  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final details = ref.watch(titleProvider((type, id)));
    final layout = Layout.of(context);

    return Scaffold(
      body: AsyncView(
        value: details,
        onRetry: () => ref.invalidate(titleProvider((type, id))),
        data: (title) => layout.isPhone ? _PhoneDetails(title: title) : _LargeDetails(title: title),
      ),
      // Errors (e.g. "pas disponible sur ce profil") still need a way back.
      floatingActionButtonLocation: FloatingActionButtonLocation.startTop,
      floatingActionButton: details.hasError ? const _BackButton() : null,
    );
  }
}

/// Whether the server gives something to play. Not yet: it serves no source for movies and shows, so
/// « Lecture » stays in its place but disabled (developer's request, 16/12/2026) instead of opening a
/// player that says « Aucune source disponible. ».
const playbackAvailable = false;

void _play(BuildContext context, TitleDetails title, {int? season, int? episode}) {
  final type = title.type == MediaType.movie ? 'movie' : 'tv';
  final path = '/play/$type/${title.id}';
  final query = (season != null && episode != null) ? '?season=$season&episode=$episode' : '';
  context.push('$path$query');
}

String _ageLabel(int age) => age == 0 ? 'Tous publics' : '$age+';

/// The year (a show: « 2011 – 2019 » once finished, « 2019 – » while running), then the length.
List<String> _meta(TitleDetails t) => [
  if (t.years != null) t.years!,
  if (t.type == MediaType.movie && t.runtime != null) formatRuntime(t.runtime),
  if (t.type == MediaType.tv && t.numberOfSeasons > 0) '${t.numberOfSeasons} saison${t.numberOfSeasons > 1 ? 's' : ''}',
];

class _BackButton extends StatelessWidget {
  const _BackButton();

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: VxFocusable(
        borderRadius: 22,
        semanticLabel: 'Retour',
        onPressed: () => context.canPop() ? context.pop() : context.go('/home'),
        child: Container(
          width: 44,
          height: 44,
          decoration: const BoxDecoration(color: Color(0x990C1B16), shape: BoxShape.circle),
          child: const Icon(Icons.arrow_back_rounded, color: VxColors.text),
        ),
      ),
    ),
  );
}

/// « Ajouter à une liste » (« À voir » first) / J'aime ❤ / Vu / Noter: the same round icon-only
/// button for each action. Each click confirms with an alert (« Ajouté à « À voir » »…). No
/// « Bande-annonce » (« Voir la bande-annonce » under the summary), no images (« Personnaliser »)
/// nor sending to a friend (« Partager »), both at the top right (developer's request, 30/11/2026).
class _Actions extends ConsumerWidget {
  const _Actions({required this.title, this.autofocus = false});

  final TitleDetails title;

  /// The first button takes the focus on arrival (large screens, while « Lecture » is disabled).
  final bool autofocus;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = Layout.of(context);
    final item = title.asItem;
    return Wrap(
      spacing: layout.isLarge ? layout.tv(20) : 14,
      runSpacing: 12,
      children: [
        FavoriteButton(item: item, autofocus: autofocus),
        LikedButton(item: item),
        if (title.type == MediaType.movie) WatchedButton(item: item),
        if (ref.watch(canRateProvider)) RateTitleButton(item: item),
      ],
    );
  }
}

/// The buttons at the top right of a title page: « Partager », then « Personnaliser »
/// (developer's request, 30/11/2026).
List<Widget> _topActions(TitleDetails title) => [
  if (canShareLinks) _ShareButton(title: title),
  _CustomizeButton(title: title),
];

/// « Partager » (developer's request, 30/11/2026; not on a TV): a drop-down to send the title's
/// link with the system's share sheet (« Partager via… », Android), to a friend in the messaging
/// (« Envoyer à un ami ») or to copy it (« Copier le lien »).
class _ShareButton extends ConsumerWidget {
  const _ShareButton({required this.title});

  final TitleDetails title;

  Future<void> _copy(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: title.link));
    if (context.mounted) showVxSnack(context, 'Lien copié', icon: Icons.link_rounded);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sharer = ref.watch(linkSharerProvider);
    return Builder(
      builder: (anchor) => VxHeaderAction(
        icon: Icons.share_outlined,
        label: 'Partager',
        onPressed: () => showVxMenu(
          anchor,
          label: 'Partager',
          items: [
            if (sharer.hasShareSheet)
              vxMenuItem(
                Icons.ios_share_rounded,
                'Partager via…',
                () => shareLink(ref, context, url: title.link, message: '${title.title} sur Vixeo', subject: title.title),
              ),
            if (canRecommend(ref))
              vxMenuItem(
                Icons.send_outlined,
                'Envoyer à un ami',
                () => recommendToFriend(context, (type: 'title', id: title.syncId, label: title.title)),
              ),
            vxMenuItem(Icons.link_rounded, 'Copier le lien', () => _copy(context)),
          ],
        ),
      ),
    );
  }
}

/// « Personnaliser » at the top right of a title page (the former « ⋮ »): opens « Affiches,
/// arrière-plans, logos » directly on its « Affiches » tab, no drop-down (developer's request,
/// 01/12/2026). Nothing for a guest.
class _CustomizeButton extends ConsumerWidget {
  const _CustomizeButton({required this.title});

  final TitleDetails title;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(sessionProvider.select((s) => s.profile == null))) return const SizedBox.shrink();
    return VxHeaderAction(
      icon: Icons.palette_outlined,
      label: 'Personnaliser',
      onPressed: () => context.push(ArtworkScreen.location(title.type, title.id, kind: ArtworkKind.poster)),
    );
  }
}

/// « Distribution » (the actors, their characters) or « Équipe technique » (everyone else, their
/// jobs in French: « Réalisation, Scénario »), two rows (developer's request, 25/11/2026), 20
/// people each; « Voir tout » opens everyone.
class _PeopleRow extends StatelessWidget {
  const _PeopleRow({required this.title, required this.crew});

  final TitleDetails title;
  final bool crew;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final people = crew ? title.crew : title.cast;
    final heading = crew ? 'Équipe technique' : 'Distribution';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          heading,
          onSeeAll: () => context.push(CreditsScreen.location(title.type, title.id, crew: crew)),
          count: crew ? title.crewCount : title.castCount,
        ),
        FocusTraversalGroup(
          policy: vxTraversalPolicy,
          child: SizedBox(
            height: PersonCard.heightOf(layout) + (layout.isLarge ? layout.tv(32) : 0),
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              // Room for the focus zoom on TV.
              padding: EdgeInsets.symmetric(horizontal: layout.gutter, vertical: layout.isLarge ? layout.tv(16) : 0),
              itemCount: people.length,
              separatorBuilder: (_, _) => SizedBox(width: layout.cardGap),
              itemBuilder: (_, i) => PersonCard(person: people[i], role: people[i].role),
            ),
          ),
        ),
      ],
    );
  }
}

Widget _episodeSpoiler(Widget child, bool enabled) =>
    enabled ? ImageFiltered(imageFilter: ImageFilter.blur(sigmaX: 7, sigmaY: 7), child: child) : child;

/// How the seasons of a show are chosen on its page (developer's request, 30/11/2026: a toggle):
/// their names (« Saison 1 », false) or their posters (true). Kept on the device.
final seasonPostersProvider = AsyncNotifierProvider<SeasonPostersSetting, bool>(SeasonPostersSetting.new);

class SeasonPostersSetting extends AsyncNotifier<bool> {
  static const key = 'vixeo.seasons.posters';

  @override
  Future<bool> build() async {
    try {
      return await ref.read(localStoreProvider).read(key) == '1';
    } catch (_) {
      return false;
    }
  }

  Future<void> set(bool posters) async {
    state = AsyncData(posters);
    try {
      await ref.read(localStoreProvider).write(key, posters ? '1' : null);
    } catch (_) {
      // Not kept: for this launch only.
    }
  }
}

/// Season picker + episodes: a horizontal row of large 16:9 cards. The seasons are chips with their
/// names or a row of their posters, chosen with the toggle on the right of « Épisodes ».
class _Episodes extends ConsumerStatefulWidget {
  const _Episodes({required this.title});

  final TitleDetails title;

  @override
  ConsumerState<_Episodes> createState() => _EpisodesState();
}

class _EpisodesState extends ConsumerState<_Episodes> {
  late int _season = widget.title.seasons.firstOrNull?.number ?? 1;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final s = layout.isLarge ? layout.scale * 2 : 1.0;
    final season = ref.watch(seasonProvider((widget.title.id, _season)));
    final noSpoiler = ref.watch(noSpoilerProvider);
    // The profile's reviews of the season's episodes (« Ma note »), for a signed-in profile.
    final canRate = ref.watch(canRateProvider);
    final myRatings = canRate
        ? ref.watch(seasonRatingsProvider((widget.title.id, _season))).value ?? const <int, MyRating>{}
        : const <int, MyRating>{};
    // Room for the focus zoom on TV.
    final vPad = layout.isLarge ? layout.tv(16) : 0.0;
    final rowHeight = _EpisodeCard.heightOf(context) + vPad * 2;
    final posters = ref.watch(seasonPostersProvider).value ?? false;
    final seasons = widget.title.seasons;
    final posterWidth = _SeasonPoster.widthOf(layout);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // « Épisodes », and on the right the toggle « Texte » / « Affiches » of the seasons.
        Padding(
          padding: EdgeInsets.fromLTRB(layout.gutter, 0, layout.gutter, layout.titleGap),
          child: Row(
            children: [
              Expanded(child: Text('Épisodes', style: VxText.title(layout.isLarge ? layout.tv(30) : 18))),
              _SeasonViewToggle(
                posters: posters,
                scale: s,
                onChanged: (value) => ref.read(seasonPostersProvider.notifier).set(value),
              ),
            ],
          ),
        ),
        FocusTraversalGroup(
          policy: vxTraversalPolicy,
          child: SizedBox(
            height: posters ? _SeasonPoster.heightOf(context, posterWidth) + vPad * 2 : _SeasonChip.heightOf(context, s),
            child: ListView.separated(
              // The other view starts at its beginning.
              key: ValueKey(posters),
              scrollDirection: Axis.horizontal,
              clipBehavior: posters ? Clip.none : Clip.hardEdge,
              padding: EdgeInsets.symmetric(horizontal: layout.gutter, vertical: posters ? vPad : 0),
              itemCount: seasons.length,
              separatorBuilder: (_, _) => SizedBox(width: posters ? layout.cardGap : FilterBar.gapOf(layout)),
              itemBuilder: (_, i) {
                final item = seasons[i];
                final selected = item.number == _season;
                if (posters) {
                  return _SeasonPoster(
                    season: item,
                    selected: selected,
                    width: posterWidth,
                    seed: widget.title.id,
                    onPressed: () => setState(() => _season = item.number),
                  );
                }
                return _SeasonChip(
                  season: item,
                  selected: selected,
                  scale: s,
                  onPressed: () => setState(() => _season = item.number),
                );
              },
            ),
          ),
        ),
        // Chips, then their content: as under a page header's filters (less the room for the zoom).
        SizedBox(height: layout.space(VxSpace.m) - vPad),
        // The row keeps its height while a season loads: the sections below don't move.
        SizedBox(
          height: rowHeight,
          child: AsyncView(
            value: season,
            onRetry: () => ref.invalidate(seasonProvider((widget.title.id, _season))),
            loading: const Center(child: CircularProgressIndicator()),
            data: (data) => FocusTraversalGroup(
              policy: vxTraversalPolicy,
              child: ListView.separated(
                // Another season starts at its first episode.
                key: ValueKey(_season),
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                padding: EdgeInsets.symmetric(horizontal: layout.gutter, vertical: vPad),
                itemCount: data.episodes.length,
                separatorBuilder: (_, _) => SizedBox(width: layout.cardGap),
                itemBuilder: (context, i) {
                  final e = data.episodes[i];
                  return _EpisodeCard(
                    episode: e,
                    showId: widget.title.id,
                    noSpoiler: noSpoiler,
                    myRating: myRatings[e.number],
                    onPressed: () => _play(context, widget.title, season: _season, episode: e.number),
                    // On the image, top right: the star that rates the episode.
                    rateButton: canRate
                        ? RateEpisodeButton(
                            target: RatingTarget.episode(widget.title.id, _season, e.number),
                            showName: widget.title.title,
                            episode: e,
                            value: myRatings[e.number],
                            imageUrl: widget.title.backdropUrl,
                          )
                        : null,
                  );
                },
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// A season in the « Texte » view: its name and, under it in smaller type, its number of
/// episodes (« 10 épisodes »); the chosen one in green.
class _SeasonChip extends StatelessWidget {
  const _SeasonChip({required this.season, required this.selected, required this.scale, required this.onPressed});

  final SeasonSummary season;
  final bool selected;
  final double scale;
  final VoidCallback onPressed;

  static const _nameSize = 14.0;
  static const _countSize = 11.5;

  /// Its two lines (following the system's text size, each rounded up as the text is laid out),
  /// its margins and its border: every chip the same.
  static double heightOf(BuildContext context, double s) {
    final scaler = MediaQuery.textScalerOf(context);
    double line(double size) => (scaler.scale(VxText.size(size * s)) * 1.25).ceilToDouble();
    return 16 * s + line(_nameSize) + 2 * s + line(_countSize) + 2;
  }

  @override
  Widget build(BuildContext context) {
    final s = scale;
    final episodes = season.episodeCount;
    final count = episodes > 0 ? '$episodes épisode${episodes > 1 ? 's' : ''}' : null;
    return VxFocusable(
      borderRadius: 16 * s,
      semanticLabel: [season.label, ?count, if (selected) 'choisie'].join(', '),
      onPressed: onPressed,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 16 * s, vertical: 8 * s),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? VxColors.accent.withValues(alpha: 0.14) : Colors.transparent,
          border: selected ? null : Border.all(color: VxColors.lineStrong),
          borderRadius: BorderRadius.circular(16 * s),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              season.label,
              style: VxText.body(
                _nameSize * s,
                weight: FontWeight.w600,
                color: selected ? VxColors.accent : VxColors.text,
                height: 1.25,
              ),
            ),
            if (count != null) ...[
              SizedBox(height: 2 * s),
              Text(
                count,
                style: VxText.body(
                  _countSize * s,
                  color: selected ? VxColors.accent.withValues(alpha: 0.8) : VxColors.textSecondary,
                  height: 1.25,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// « Texte » / « Affiches »: how the seasons are shown, on the right of « Épisodes ».
class _SeasonViewToggle extends StatelessWidget {
  const _SeasonViewToggle({required this.posters, required this.scale, required this.onChanged});

  final bool posters;
  final double scale;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final s = scale;
    return Container(
      padding: EdgeInsets.all(3 * s),
      decoration: BoxDecoration(color: VxColors.surfaceHigh, borderRadius: BorderRadius.circular(18 * s)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (value, icon, label) in [
            (false, Icons.short_text_rounded, 'Texte'),
            (true, Icons.photo_library_outlined, 'Affiches'),
          ])
            VxFocusable(
              borderRadius: 15 * s,
              semanticLabel: 'Saisons : $label${value == posters ? ', choisi' : ''}',
              onPressed: () => onChanged(value),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: EdgeInsets.symmetric(horizontal: 10 * s, vertical: 5 * s),
                decoration: BoxDecoration(
                  color: value == posters ? VxColors.accent.withValues(alpha: 0.18) : Colors.transparent,
                  borderRadius: BorderRadius.circular(15 * s),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 16 * s, color: value == posters ? VxColors.accent : VxColors.textSecondary),
                    SizedBox(width: 5 * s),
                    Text(
                      label,
                      style: VxText.body(
                        12.5 * s,
                        weight: FontWeight.w600,
                        color: value == posters ? VxColors.accent : VxColors.textSecondary,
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

/// A season as a poster (2:3) with its name and its number of episodes under it; the chosen one
/// has a green ring. Without a poster from TMDb, a tone of the show.
class _SeasonPoster extends StatelessWidget {
  const _SeasonPoster({
    required this.season,
    required this.selected,
    required this.width,
    required this.seed,
    required this.onPressed,
  });

  final SeasonSummary season;
  final bool selected;
  final double width;
  final int seed;
  final VoidCallback onPressed;

  static double _scaleOf(Layout layout) => layout.isLarge ? layout.scale * 2 : 1.0;

  static double widthOf(Layout layout) => layout.isLarge ? layout.tv(170) : (layout.isPhone ? 96.0 : 112.0);

  /// The poster, then its two lines (following the system's text size).
  static double heightOf(BuildContext context, double width) {
    final s = _scaleOf(Layout.of(context));
    final scaler = MediaQuery.textScalerOf(context);
    return width * 1.5 +
        6 * s +
        scaler.scale(VxText.size(13 * s)) * 1.3 +
        scaler.scale(VxText.size(12 * s)) * 1.3;
  }

  @override
  Widget build(BuildContext context) {
    final s = _scaleOf(Layout.of(context));
    final radius = VxRadius.poster * s;
    final ring = 2.5 * s;
    final episodes = season.episodeCount;
    return VxFocusable(
      borderRadius: radius,
      focusScale: 1.04,
      semanticLabel: [
        season.label,
        if (episodes > 0) '$episodes épisode${episodes > 1 ? 's' : ''}',
        if (selected) 'choisie',
      ].join(', '),
      onPressed: onPressed,
      child: SizedBox(
        width: width,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: width,
              height: width * 1.5,
              padding: EdgeInsets.all(ring),
              decoration: BoxDecoration(
                color: selected ? VxColors.accent : Colors.transparent,
                borderRadius: BorderRadius.circular(radius),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(radius - ring),
                child: NetImage(url: season.posterUrl, seed: seed + season.number),
              ),
            ),
            SizedBox(height: 6 * s),
            Text(
              season.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: VxText.body(
                13 * s,
                weight: FontWeight.w600,
                color: selected ? VxColors.accent : VxColors.text,
                height: 1.3,
              ),
            ),
            Text(
              episodes > 0 ? '$episodes épisode${episodes > 1 ? 's' : ''}' : ' ',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: VxText.body(12 * s, color: VxColors.textSecondary, height: 1.3),
            ),
          ],
        ),
      ),
    );
  }
}

/// An episode in the row: a large 16:9 image with the "Épisode 3" badge (then « Ma note : 4/5 »)
/// at the top left, the star that rates it at the top right ([rateButton]) and, at the bottom of
/// the image over a dark gradient, the name, the overview (2 lines at most) and, on the last line,
/// the runtime and just to its right the episode's rating with its site's logo (IMDb's, else
/// TMDb's) on the left, the air date on the right. A tap on the rating, or a long press / the menu
/// key on the card, shows both ratings with their votes (« Notes »). Pressing the card plays the
/// episode. No spoil: no runtime, date nor rating.
class _EpisodeCard extends StatelessWidget {
  const _EpisodeCard({
    required this.episode,
    required this.showId,
    required this.noSpoiler,
    required this.onPressed,
    this.myRating,
    this.rateButton,
  });

  final Episode episode;

  /// The show (the episode's page on TMDb, from « Notes »).
  final int showId;
  final bool noSpoiler;
  final VoidCallback onPressed;

  /// The profile's review (« Ma note : 4/5 » next to the badge), null when not rated.
  final MyRating? myRating;
  final Widget? rateButton;

  /// Lines of the overview, at most: the image stays visible above the texts.
  static const overviewLines = 2;

  static double _scaleOf(Layout layout) => layout.isLarge ? layout.scale * 2 : 1.0;

  static double widthOf(Layout layout) => layout.isLarge ? layout.tv(520) : (layout.isPhone ? 300.0 : 340.0);

  static double _insetOf(double s) => 8 * s;

  // Line heights follow the text size chosen in the system settings, so the card never overflows.
  static double _titleHeight(BuildContext context, double s) =>
      MediaQuery.textScalerOf(context).scale(VxText.size(15 * s)) * 1.3;
  static double _overviewHeight(BuildContext context, double s) =>
      MediaQuery.textScalerOf(context).scale(VxText.size(13 * s)) * 1.4 * overviewLines;
  static double _factsHeight(BuildContext context, double s) =>
      MediaQuery.textScalerOf(context).scale(VxText.size(12 * s)) * 1.6;
  static double _badgeHeight(BuildContext context, double s) =>
      MediaQuery.textScalerOf(context).scale(VxText.size(12 * s)) * 1.3 + 6 * s;

  /// Height of a card: the row is a horizontal list, which needs it before building its cards.
  /// 16:9, taller only if the badges and the texts don't fit (large system text size).
  static double heightOf(BuildContext context) {
    final layout = Layout.of(context);
    final s = _scaleOf(layout);
    final inset = _insetOf(s);
    // Top: the badge and the rating star; bottom: the texts.
    final top = inset + max(_badgeHeight(context, s), VxIconAction.sizeOf(layout, dense: true)) + 8 * s;
    final texts =
        _titleHeight(context, s) + 4 * s + _overviewHeight(context, s) + 6 * s + _factsHeight(context, s) + 10 * s;
    return max(widthOf(layout) * 9 / 16, top + texts);
  }

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final s = _scaleOf(layout);
    final e = episode;
    final width = widthOf(layout);
    final radius = VxRadius.poster * s;
    final inset = _insetOf(s);
    final caption = VxText.body(12 * s, color: VxColors.textSoft, height: 1.2);
    final image = NetImage(url: e.stillUrl, seed: e.id);
    final overview = e.overview?.trim() ?? '';
    final rating = noSpoiler ? null : e.ratings.shown;
    final showFacts = !noSpoiler && (e.runtime != null || rating != null || e.airDate != null);
    // IMDb and TMDb only: the other sites don't rate episodes.
    void showRatings() => showAllRatings(
      context,
      ratings: e.ratings,
      name: 'Épisode ${e.number} · ${e.name}',
      tmdbUrl: 'https://www.themoviedb.org/tv/$showId/season/${e.seasonNumber}/episode/${e.number}',
    );

    return SizedBox(
      width: width,
      child: Stack(
        // The focus ring and zoom of the card go past its edges.
        clipBehavior: Clip.none,
        children: [
          VxFocusable(
            borderRadius: radius,
            focusScale: 1.03,
            semanticLabel: [
              'Épisode ${e.number}, ${e.name}',
              if (rating != null) 'note ${rating.$1.label} ${formatRating(rating.$2.value)} sur 10',
            ].join(', '),
            onPressed: onPressed,
            onLongPress: rating == null ? null : showRatings,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(radius),
              child: SizedBox(
                width: width,
                height: heightOf(context),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    noSpoiler
                        ? ImageFiltered(imageFilter: ImageFilter.blur(sigmaX: 10, sigmaY: 10), child: image)
                        : image,
                    // Top left: "Épisode 3", then « Ma note : 4/5 » (the star is on the right).
                    Positioned(
                      left: inset,
                      top: inset,
                      right: inset + VxIconAction.sizeOf(layout, dense: true) + 6 * s,
                      child: Wrap(
                        spacing: 6 * s,
                        runSpacing: 4 * s,
                        children: [
                          _ImageBadge('Épisode ${e.number}', scale: s),
                          if (myRating != null)
                            _ImageBadge('Ma note : ${formatReviewScore(myRating!.value)}/5', scale: s, accent: true),
                        ],
                      ),
                    ),
                    // Bottom: the texts, over a gradient that darkens the image under them.
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: DecoratedBox(
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Color(0x000C1B16), Color(0xB80C1B16), Color(0xEB0C1B16)],
                            stops: [0, 0.35, 1],
                          ),
                        ),
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(12 * s, 32 * s, 12 * s, 10 * s),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _episodeSpoiler(
                                Text(
                                  e.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: VxText.body(15 * s, weight: FontWeight.w600, height: 1.3).copyWith(
                                    shadows: const [Shadow(color: Color(0x99000000), blurRadius: 6)],
                                  ),
                                ),
                                noSpoiler,
                              ),
                              if (overview.isNotEmpty) ...[
                                SizedBox(height: 4 * s),
                                _episodeSpoiler(
                                  Text(
                                    overview,
                                    maxLines: overviewLines,
                                    overflow: TextOverflow.ellipsis,
                                    style: VxText.body(13 * s, color: VxColors.textSoft, height: 1.4),
                                  ),
                                  noSpoiler,
                                ),
                              ],
                              if (showFacts) ...[
                                SizedBox(height: 6 * s),
                                SizedBox(
                                  height: _factsHeight(context, s),
                                  child: Row(
                                    children: [
                                      // Left: runtime, then just to its right the episode's rating with its
                                      // site's logo (shrunk rather than cut). A tap on the rating: « Notes ».
                                      Expanded(
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          alignment: Alignment.centerLeft,
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              if (e.runtime != null) Text(formatRuntime(e.runtime), style: caption),
                                              if (e.runtime != null && rating != null) SizedBox(width: 10 * s),
                                              if (rating != null)
                                                GestureDetector(
                                                  behavior: HitTestBehavior.opaque,
                                                  onTap: showRatings,
                                                  child: ExcludeSemantics(
                                                    child: RatingLabel(
                                                      site: rating.$1,
                                                      value: rating.$2.value,
                                                      fontSize: 12 * s,
                                                      color: VxColors.textSoft,
                                                    ),
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ),
                                      ),
                                      // Right: first broadcast.
                                      if (e.airDate != null) ...[
                                        SizedBox(width: 10 * s),
                                        Text(formatFrenchDate(e.airDate!), maxLines: 1, style: caption),
                                      ],
                                    ],
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (rateButton != null)
            Positioned(
              right: inset,
              top: inset,
              // Dark disc: the star stays readable on a bright image.
              child: DecoratedBox(
                decoration: const BoxDecoration(color: Color(0xB30C1B16), shape: BoxShape.circle),
                child: rateButton,
              ),
            ),
        ],
      ),
    );
  }
}

/// Label on an episode image ("Épisode 3", « Ma note : 4/5 »): dark, readable on any image.
class _ImageBadge extends StatelessWidget {
  const _ImageBadge(this.label, {required this.scale, this.accent = false});

  final String label;
  final double scale;
  final bool accent;

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.symmetric(horizontal: 8 * scale, vertical: 3 * scale),
    decoration: BoxDecoration(color: const Color(0xCC0C1B16), borderRadius: BorderRadius.circular(6 * scale)),
    child: Text(
      label,
      style: VxText.body(
        12 * scale,
        weight: FontWeight.w600,
        color: accent ? VxColors.accent : VxColors.text,
        height: 1.3,
      ),
    ),
  );
}

// ───────────────────────────── Phone ─────────────────────────────

class _PhoneDetails extends StatefulWidget {
  const _PhoneDetails({required this.title});

  final TitleDetails title;

  @override
  State<_PhoneDetails> createState() => _PhoneDetailsState();
}

class _PhoneDetailsState extends State<_PhoneDetails> {
  @override
  Widget build(BuildContext context) {
    final t = widget.title;
    final logo = TitleLogo.sizeFor(
      t.logoUrl,
      t.logoAspectRatio,
      maxWidth: MediaQuery.sizeOf(context).width * 0.72,
      maxHeight: 96,
    );
    final layout = Layout.of(context);
    final list = ListView(
      padding: EdgeInsets.only(bottom: pageBottomPadding(context)),
      children: [
        Stack(
          children: [
            SizedBox(
              height: 340,
              width: double.infinity,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  NetImage(url: t.background('w1280'), seed: t.id),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0x730C1B16), Colors.transparent, Color(0xB30C1B16), VxColors.background],
                        stops: [0, 0.3, 0.75, 1],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              // The title overlaps the bottom of the backdrop; a logo sits on it.
              padding: EdgeInsets.fromLTRB(layout.gutter, logo == null ? 276 : 330 - logo.height, layout.gutter, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TitleLogo(
                    name: t.title,
                    logoUrl: t.logoUrl,
                    size: logo,
                    // Never cut after one line (lot 1 of the design review, 16/12/2026).
                    maxLines: 2,
                    shrinkToFit: true,
                    style: VxText.title(32, weight: FontWeight.w800),
                  ),
                  const SizedBox(height: 10),
                  // IMDb's rating, else TMDb's: a press shows both with their votes.
                  Wrap(
                    spacing: 10,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (!t.ratings.isEmpty) RatingButton(ratings: t.ratings, name: t.title, title: (type: t.type, id: t.id)),
                      // A show's status (« En cours », « Terminée »…), before its years.
                      if (t.statusLabel != null) VxBadge(t.statusLabel!),
                      for (final m in _meta(t)) Text(m, style: VxText.body(14, color: VxColors.textSoft)),
                      if (t.ageRating != null) VxBadge(_ageLabel(t.ageRating!), outlined: true),
                    ],
                  ),
                  if (t.genres.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      t.genres.map((g) => g.name).join(' · '),
                      style: VxText.body(14, color: VxColors.textSecondary),
                    ),
                  ],
                  const SizedBox(height: VxSpace.m),
                  VxButton(
                    label: 'Lecture',
                    icon: Icons.play_arrow_rounded,
                    expand: true,
                    onPressed: playbackAvailable ? () => _play(context, t) : null,
                  ),
                  const SizedBox(height: 16),
                  _Actions(title: t),
                  if (t.overview != null) ...[
                    const SizedBox(height: 16),
                    DescriptionLink(title: t.title, description: t.overview!),
                  ],
                  const SizedBox(height: 14),
                  TitleShortcuts(title: t),
                ],
              ),
            ),
            // « Partager » and « Personnaliser » at the top right of the backdrop, scrolling with it
            // (developer's request, 09/12/2026).
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: VxFloatingBar(back: false, actions: _topActions(t)),
            ),
          ],
        ),
        ..._lowerSections(context, layout, t),
      ],
    );
    // Back stays at the top while the page scrolls under it.
    return Stack(
      children: [
        list,
        const Positioned(top: 0, left: 0, right: 0, child: VxFloatingBar()),
      ],
    );
  }
}

/// Episodes, people and recommendations, a section gap apart (24, TV 36). People and
/// recommendations have « Voir tout » (the round arrow of their title), like the home rows.
List<Widget> _lowerSections(BuildContext context, Layout layout, TitleDetails t) {
  final gap = SizedBox(height: layout.sectionGap);
  return [
    if (t.type == MediaType.tv && t.seasons.isNotEmpty) ...[gap, _Episodes(title: t)],
    // The cinemas near the device showing the film (developer's request, 09/12/2026): nothing
    // without the device's position or a showtime today.
    if (t.type == MediaType.movie) FilmCinemasSection(title: t, gap: layout.sectionGap),
    if (t.cast.isNotEmpty) ...[gap, _PeopleRow(title: t, crew: false)],
    if (t.crew.isNotEmpty) ...[gap, _PeopleRow(title: t, crew: true)],
    if (t.recommended.isNotEmpty) ...[
      gap,
      PosterRow(
        title: 'Vous pourriez aussi aimer',
        items: t.recommended,
        onSeeAll: () => context.push(RecommendationsScreen.location(t.type, t.id)),
        count: t.recommendedCount,
      ),
    ],
  ];
}

// ───────────────────────────── TV / large ─────────────────────────────

class _LargeDetails extends StatelessWidget {
  const _LargeDetails({required this.title});

  final TitleDetails title;

  @override
  Widget build(BuildContext context) {
    final t = title;
    final layout = Layout.of(context);
    final size = MediaQuery.sizeOf(context);

    return Stack(
      children: [
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          height: size.height,
          child: Stack(
            fit: StackFit.expand,
            children: [
              NetImage(url: t.background('original'), seed: t.id),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [VxColors.background, Color(0xE60C1B16), Color(0x400C1B16), Color(0x1A0C1B16)],
                    stops: [0, 0.38, 0.7, 1],
                  ),
                ),
              ),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.transparent, VxColors.background],
                    stops: [0.55, 1],
                  ),
                ),
              ),
            ],
          ),
        ),
        ListView(
          padding: EdgeInsets.only(bottom: pageBottomPadding(context)),
          children: [
            // Room for « Retour », which stays at the top (below).
            SizedBox(height: layout.tv(64) + _LargeBack.heightOf(layout)),
            Padding(
              // Same left edge as the sections below (« Distribution », rows).
              padding: EdgeInsets.fromLTRB(layout.gutter, layout.tv(60), layout.gutter, 0),
              child: SizedBox(
                width: layout.tv(1100),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TitleLogo(
                      name: t.title,
                      logoUrl: t.logoUrl,
                      size: TitleLogo.sizeFor(
                        t.logoUrl,
                        t.logoAspectRatio,
                        maxWidth: layout.tv(760),
                        maxHeight: layout.tv(220),
                      ),
                      maxLines: 2,
                      shrinkToFit: true,
                      style: VxText.title(layout.tv(100), weight: FontWeight.w800),
                    ),
                    SizedBox(height: layout.tv(22)),
                    Wrap(
                      spacing: layout.tv(18),
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (!t.ratings.isEmpty)
                          RatingButton(
                            ratings: t.ratings,
                            name: t.title,
                            title: (type: t.type, id: t.id),
                            fontSize: layout.tv(22),
                          ),
                        if (t.statusLabel != null) VxBadge(t.statusLabel!, fontSize: layout.tv(18)),
                        for (final m in _meta(t)) Text(m, style: VxText.body(layout.tv(22), color: VxColors.textSoft)),
                        if (t.genres.isNotEmpty)
                          Text(
                            t.genres.map((g) => g.name).join(' · '),
                            style: VxText.body(layout.tv(22), color: VxColors.textSoft),
                          ),
                        if (t.ageRating != null)
                          VxBadge(_ageLabel(t.ageRating!), outlined: true, fontSize: layout.tv(18)),
                      ],
                    ),
                    // The actions right under the facts, as on a phone: the title, what it is, what to
                    // do, then the rest (lot 1 of the design review, 16/12/2026).
                    SizedBox(height: layout.tv(32)),
                    Row(
                      children: [
                        VxButton(
                          label: 'Lecture',
                          icon: Icons.play_arrow_rounded,
                          autofocus: playbackAvailable,
                          onPressed: playbackAvailable ? () => _play(context, t) : null,
                        ),
                        SizedBox(width: layout.tv(24)),
                        _Actions(title: t, autofocus: !playbackAvailable),
                      ],
                    ),
                    if (t.overview != null) ...[
                      SizedBox(height: layout.tv(32)),
                      SizedBox(
                        width: layout.tv(820),
                        child: DescriptionLink(title: t.title, description: t.overview!),
                      ),
                    ],
                    SizedBox(height: layout.tv(18)),
                    TitleShortcuts(title: t),
                  ],
                ),
              ),
            ),
            ..._lowerSections(context, layout, t),
          ],
        ),
        // What scrolls under « Retour » fades out instead of being written over (TV: the focus
        // scrolls the page). Pointers go through.
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: layout.tv(64) + _LargeBack.heightOf(layout) + layout.tv(40),
          child: const IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [VxColors.background, Color(0xD90C1B16), Color(0x000C1B16)],
                  stops: [0, 0.6, 1],
                ),
              ),
            ),
          ),
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: VxFloatingBar(
            leading: const _LargeBack(),
            actions: _topActions(t),
            safeArea: false,
            padding: EdgeInsets.fromLTRB(layout.gutter, layout.tv(64), layout.gutter, 0),
          ),
        ),
      ],
    );
  }
}

/// « Retour » with its word, at the top left of a large title page.
class _LargeBack extends StatelessWidget {
  const _LargeBack();

  static double heightOf(Layout layout) => layout.tv(10) * 2 + VxText.size(layout.tv(19)) * 1.4;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    return VxFocusable(
      borderRadius: layout.tv(24),
      semanticLabel: 'Retour',
      onPressed: () => context.canPop() ? context.pop() : context.go('/home'),
      child: Container(
        height: heightOf(layout),
        padding: EdgeInsets.symmetric(horizontal: layout.tv(18)),
        decoration: BoxDecoration(color: const Color(0x8C0C1B16), borderRadius: BorderRadius.circular(layout.tv(24))),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.arrow_back_rounded, size: layout.tv(24), color: VxColors.textSoft),
            SizedBox(width: layout.tv(8)),
            Text('Retour', style: VxText.body(layout.tv(19), color: VxColors.textSoft)),
          ],
        ),
      ),
    );
  }
}
