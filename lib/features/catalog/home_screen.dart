import 'dart:async';
import 'dart:math' show min;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/design.dart';
import '../../core/device/layout.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/focus_navigation.dart';
import '../../core/widgets/page_header.dart';
import '../auth/session.dart';
import '../cinemas/cinemas.dart';
import '../library/library.dart';
import '../network/home_social.dart';
import '../network/network.dart' show homeStoriesProvider, trendingListsProvider;
import '../notifications/inbox.dart' show socialAvailable;
import '../profiles/row_preferences.dart';
import '../search/search_filters.dart' show SearchFilters;
import 'catalog_repository.dart';
import 'hero.dart';
import 'list_screen.dart';
import 'models.dart';
import 'widgets.dart';

/// Home: featured titles, "Continuer à regarder", themed rows.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final home = ref.watch(homeProvider);
    final resume = ref.watch(libraryProvider).value?.continueWatching ?? const <ProfileItem>[];
    final layout = Layout.of(context);
    // The rows the profile chose to show, in its order (« Paramètres » → « Rangées de l’accueil »).
    final rowPreferences = ref.watch(homeRowPreferencesProvider).value ?? RowPreferences.none;

    Future<void> refresh() async {
      ref.invalidate(homeProvider);
      ref.invalidate(titleListProvider((MediaType.tv, friendsWatchedList, 1, const SearchFilters())));
      ref.invalidate(titleListProvider((MediaType.movie, friendsWatchedList, 1, const SearchFilters())));
      ref.invalidate(friendsWatchedProvider);
      ref.invalidate(devicePositionProvider);
      ref.invalidate(homeStoriesProvider);
      ref.invalidate(trendingListsProvider);
      await Future.wait([ref.read(homeProvider.future), ref.read(libraryProvider.notifier).refresh()]);
    }

    // The rows are arranged in « Paramètres » → « Rangées de l’accueil » (developer's request,
    // 30/11/2026: no button on the home page).
    return AsyncView(
      value: home,
      onRetry: () => ref.invalidate(homeProvider),
      data: (data) {
        if (data.sections.isEmpty && data.featured.isEmpty) {
          return const EmptyState(
            icon: Icons.movie_filter_outlined,
            title: 'Rien à afficher pour l’instant',
            message: 'Le catalogue est vide pour ce profil.',
          );
        }
        // « Films vus par tes amis » then « Séries vues par tes amis » at the top, before the
        // trending movies (developer's request, 07/12/2026), once known (the home never waits).
        final friends = [
          for (final type in const [MediaType.movie, MediaType.tv]) ?ref.watch(friendsWatchedProvider(type)).value,
        ];
        // « Au cinéma près de chez vous » next, when the device's position is allowed (developer's
        // request, 09/12/2026).
        final cinemas = ref.watch(cinemasNearbyRowProvider).value;
        final sections = [...friends, ?cinemas, ...data.sections];
        final shown = Home(
          featured: data.featured,
          sections: rowPreferences.visible(sections, (section) => section.key),
        );
        // The stories of the accounts followed and the « Listes en tendance » (developer's request,
        // 11/12/2026): with the social network, not on a TV. The lists come after the rows of the
        // friends and of the cinema (after the first row without them).
        final social = socialAvailable(ref.watch(sessionProvider)) && !DeviceInfo.isTv;
        final socialKeys = {for (final section in [...friends, ?cinemas]) section.key};
        final socialRows = shown.sections.where((section) => socialKeys.contains(section.key)).length;
        final trendingAt = social ? min(socialRows == 0 ? 1 : socialRows, shown.sections.length) : null;
        return layout.isPhone
            ? RefreshIndicator(
                onRefresh: refresh,
                child: _PhoneHome(home: shown, resume: resume, stories: social, trendingAt: trendingAt),
              )
            : _LargeHome(home: shown, resume: resume, stories: social, trendingAt: trendingAt);
      },
    );
  }
}

/// « Voir tout » of a row: the whole list, in a grid (also for the films at the cinema nearby,
/// developer's request, 10/12/2026: like every other row, not « Sorties »).
void _seeAll(BuildContext context, Section section) =>
    context.push(TitleListScreen.location(section.type, section.list, section.title));

// ───────────────────────────── Phone ─────────────────────────────

class _PhoneHome extends StatelessWidget {
  const _PhoneHome({required this.home, required this.resume, this.stories = false, this.trendingAt});

  final Home home;
  final List<ProfileItem> resume;

  /// The stories of the accounts followed, under the carousel.
  final bool stories;

  /// Where the « Listes en tendance » go among the rows (null: nowhere).
  final int? trendingAt;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final gap = SizedBox(height: layout.sectionGap);
    return ListView(
      // The last row ends above the tab bar.
      padding: EdgeInsets.only(bottom: pageBottomPadding(context)),
      children: [
        if (home.featured.isNotEmpty) FeaturedCarousel(items: home.featured),
        if (stories) ...[SizedBox(height: layout.space(VxSpace.s)), const HomeStoriesRow()],
        if (resume.isNotEmpty) ...[
          gap,
          const SectionHeader('Continuer à regarder'),
          SizedBox(
            height: 124 + 56,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.symmetric(horizontal: layout.gutter),
              itemCount: resume.length,
              separatorBuilder: (_, _) => SizedBox(width: layout.cardGap),
              itemBuilder: (_, i) => ResumeCard(item: resume[i], width: 220),
            ),
          ),
        ],
        for (final (index, section) in home.sections.indexed) ...[
          if (index == trendingAt) const _TrendingLists(),
          gap,
          _HomeRow(
            section: section,
            // The round arrow on the right of the title: the whole list.
            onSeeAll: () => _seeAll(context, section),
          ),
        ],
        if (trendingAt == home.sections.length) const _TrendingLists(),
      ],
    );
  }
}

/// « Listes en tendance », with its gap only once it has lists.
class _TrendingLists extends ConsumerWidget {
  const _TrendingLists({this.gapBelow = false});

  /// The gap after it (large screens) rather than before it (phone).
  final bool gapBelow;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shown = ref.watch(trendingListsProvider(1)).value?.items.isNotEmpty ?? false;
    if (!shown) return const SizedBox.shrink();
    final gap = Layout.of(context).sectionGap;
    return Padding(
      padding: gapBelow ? EdgeInsets.only(bottom: gap) : EdgeInsets.only(top: gap),
      child: const TrendingListsRow(),
    );
  }
}

// ───────────────────────────── TV / large ─────────────────────────────

class _LargeHome extends StatefulWidget {
  const _LargeHome({required this.home, required this.resume, this.stories = false, this.trendingAt});

  final Home home;
  final List<ProfileItem> resume;
  final bool stories;
  final int? trendingAt;

  @override
  State<_LargeHome> createState() => _LargeHomeState();
}

class _LargeHomeState extends State<_LargeHome> {
  /// On arrival, the first card of the first row, which also has the focus ("Continuer à
  /// regarder" if any, else the first list).
  late final _hero = HeroSelection(
    widget.resume.firstOrNull?.asMediaItem ??
        widget.home.sections.firstOrNull?.items.firstOrNull ??
        widget.home.featured.firstOrNull,
  );

  @override
  void dispose() {
    _hero.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);

    // The info panel stays on top; only the rows scroll under it, so the
    // focused title's name and overview are always visible (TV pattern).
    return Stack(
      children: [
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          height: layout.tv(760),
          child: ValueListenableBuilder(
            valueListenable: _hero.item,
            builder: (_, item, _) => AnimatedSwitcher(
              duration: const Duration(milliseconds: 350),
              child: HeroBackdrop(key: ValueKey(item?.id), item: item),
            ),
          ),
        ),
        Column(
          children: [
            SizedBox(
              height: layout.tv(500),
              child: ValueListenableBuilder(
                valueListenable: _hero.item,
                builder: (_, item, _) => item == null ? const SizedBox() : HeroText(item: item),
              ),
            ),
            Expanded(
              child: ListView(
                padding: EdgeInsets.only(bottom: pageBottomPadding(context)),
                children: [
                  if (widget.stories) ...[const HomeStoriesRow(), SizedBox(height: layout.space(VxSpace.s))],
                  if (widget.resume.isNotEmpty) ...[
                    const SectionHeader('Continuer à regarder'),
                    FocusTraversalGroup(
                      policy: vxTraversalPolicy,
                      child: SizedBox(
                        height: layout.tv(216 + 32),
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          clipBehavior: Clip.none,
                          padding: EdgeInsets.symmetric(horizontal: layout.gutter, vertical: layout.tv(16)),
                          itemCount: widget.resume.length,
                          separatorBuilder: (_, _) => SizedBox(width: layout.cardGap),
                          itemBuilder: (_, i) => ResumeCard(
                            item: widget.resume[i],
                            width: layout.tv(384),
                            autofocus: i == 0,
                            onFocused: () => _hero.select(widget.resume[i].asMediaItem),
                            onHovered: () => _hero.hover(widget.resume[i].asMediaItem),
                          ),
                        ),
                      ),
                    ),
                    SizedBox(height: layout.sectionGap),
                  ],
                  for (final (index, section) in widget.home.sections.indexed) ...[
                    if (index == widget.trendingAt) const _TrendingLists(gapBelow: true),
                    _HomeRow(
                      section: section,
                      onSeeAll: () => _seeAll(context, section),
                      onFocused: _hero.select,
                      onHovered: _hero.hover,
                      // Nothing to resume: the first card of the first list takes the focus.
                      autofocusFirst: index == 0 && widget.resume.isEmpty,
                    ),
                    if (index < widget.home.sections.length - 1) SizedBox(height: layout.sectionGap),
                  ],
                  if (widget.trendingAt == widget.home.sections.length) const _TrendingLists(),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// A row of the home page. The API gives some rows "light" (trends of the day, platforms,
/// networks, studios, languages): their titles come without logo nor summary (length, genres, age
/// rating). Once such a row is built (as it nears the screen), the titles that lack them are asked
/// in one request (`/catalog/titles`, `titlesByIdProvider`): the cards get their logo and the TV
/// hero shows everything at once, as for the other rows. Never one title page per card.
class _HomeRow extends ConsumerWidget {
  const _HomeRow({
    required this.section,
    required this.onSeeAll,
    this.onFocused,
    this.onHovered,
    this.autofocusFirst = false,
  });

  final Section section;
  final VoidCallback onSeeAll;
  final void Function(MediaItem item)? onFocused;
  final void Function(MediaItem item)? onHovered;
  final bool autofocusFirst;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    var items = section.items;
    final missing = [
      for (final item in items)
        if (item.summary == null) (type: item.type, id: item.id),
    ];
    if (missing.isNotEmpty) {
      // Until it answers (or if it fails), the row shows what the home gave.
      final known = ref.watch(titlesByIdProvider(titlesKey(missing))).value;
      if (known != null) {
        items = [for (final item in items) item.withDetails(known[(type: item.type, id: item.id)])];
      }
    }
    return PosterRow(
      title: section.title,
      items: items,
      onSeeAll: onSeeAll,
      count: section.total,
      extras: section.extras,
      onFocused: onFocused,
      onHovered: onHovered,
      autofocusFirst: autofocusFirst,
    );
  }
}
