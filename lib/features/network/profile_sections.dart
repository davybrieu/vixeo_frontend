import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/design.dart';
import '../../core/device/layout.dart';
import '../../core/theme.dart';
import '../../core/widgets/add_slot.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/focus_navigation.dart';
import '../catalog/models.dart';
import '../library/library.dart';
import '../social/profile_view.dart';
import '../social/social_repository.dart';
import 'actions.dart' show newListLocation;
import 'network.dart';
import 'widgets.dart';

// The parts of a profile page that belong to the social network (vixeo_backend/docs/social.md):
// the « Activité » and « Listes » tabs.

/// Where a profile's lists and year open: mine under `/profile`, a member's under
/// `/member/:username`.
String profileSectionLocation(String? username, String section, {Map<String, String>? query}) => Uri(
  path: username == null ? '/profile/$section' : '/member/${Uri.encodeComponent(username)}/$section',
  queryParameters: query,
).toString();

/// French months, January first.
const frenchMonths = [
  'janvier', 'février', 'mars', 'avril', 'mai', 'juin',
  'juillet', 'août', 'septembre', 'octobre', 'novembre', 'décembre',
];

/// « À voir » among the lists (developer's request, 23/11/2026: « Ma liste » merged into the
/// lists): the movies and series to watch later (the synced `favorite` group), always first, never
/// deleted, without a title or a description to choose. A card like the other lists (developer's
/// request, 15/12/2026): the backdrops of its first titles on a slant, « À voir », « 5 séries •
/// 1 film ». A press opens it ([location], a member's [memberLocation]).
class WatchlistCard extends ConsumerWidget {
  const WatchlistCard({super.key, this.username});

  /// A member's; null: mine.
  final String? username;

  static const name = 'À voir';

  static const location = '/lists/watchlist';

  static String memberLocation(String username) => '/member/${Uri.encodeComponent(username)}/watchlist';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = Layout.of(context);
    final member = username;
    final List<MediaItem>? titles;
    if (member == null) {
      titles = ref.watch(libraryProvider).value?.toWatch;
    } else {
      // The first page (20): the banner shows 3.
      titles = ref.watch(socialTitlesProvider((member, 1))).value?.items;
    }
    final all = titles ?? const <MediaItem>[];
    final images = [for (final title in all) ?(title.backdropUrl ?? title.posterUrl)].take(3).toList();
    // A member's: the first page only, so the total when the API gives it.
    final total = member == null ? all.length : ref.watch(socialProfileProvider(member)).value?.listCount;
    final complete = member == null || total == all.length;
    final summary = titles == null
        ? ''
        : complete
        ? listCount(
            showsCount: all.where((t) => t.type == MediaType.tv).length,
            moviesCount: all.where((t) => t.type == MediaType.movie).length,
          )
        : titleCount(total ?? all.length);
    return ListCardFrame(
      banner: SlantedImages(urls: images),
      leading: Icon(Icons.bookmark_rounded, size: layout.size(18, tv: 28), color: VxColors.accent),
      title: WatchlistCard.name,
      subtitle: summary,
      semanticLabel: '${WatchlistCard.name}, $summary',
      onPressed: () => context.push(member == null ? location : memberLocation(member)),
    );
  }
}

/// The lists of a profile page, like the other app's (developer's request, 15/12/2026): « Mes
/// listes » with their number and « Voir tout », then a row of cards that scrolls sideways:
/// « À voir » first (always there, never deleted), then the lists, the latest first. Mine: a dashed
/// « + » at the end creates one.
class ProfileListsSection extends ConsumerWidget {
  const ProfileListsSection({super.key, required this.username, this.mine = false});

  final String username;
  final bool mine;

  /// Lists shown in the row before « Voir tout ».
  static const shown = 10;

  /// A card's width: most of a phone's width, the next one showing.
  static double cardWidth(Layout layout) =>
      layout.isLarge ? layout.tv(480) : (layout.isPhone ? (layout.width - layout.gutter * 2) * 0.8 : 320.0);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = Layout.of(context);
    // The first page (20 lists): the row shows [shown].
    final lists = mine ? ref.watch(myListsProvider((null, 1))) : ref.watch(memberListsProvider((username, 1)));
    final title = mine ? 'Mes listes' : 'Ses listes';
    final page = lists.value;
    final value = page?.items;
    // A member without a list nor anything to watch (developer's request, 11/12/2026): no section.
    final memberWatchlist = mine ? null : ref.watch(socialTitlesProvider((username, 1))).value?.items;
    if (!mine && value != null && value.isEmpty && memberWatchlist != null && memberWatchlist.isEmpty) {
      return const SizedBox.shrink();
    }
    final width = cardWidth(layout);
    final height = ListCardFrame.heightFor(context, width);
    final showWatchlist = mine || (memberWatchlist?.isNotEmpty ?? true);
    final cards = <Widget>[
      if (showWatchlist) WatchlistCard(username: mine ? null : username),
      for (final list in (value ?? const <SocialList>[]).take(shown)) ListCard(list: list),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          title,
          onSeeAll: () => context.push(profileSectionLocation(mine ? null : username, 'lists')),
          count: page?.totalResults == null ? null : page!.totalResults! + (showWatchlist ? 1 : 0),
        ),
        if (value == null && lists.hasError)
          ProfileColumn(
            child: Text(
              'Impossible de charger les listes.',
              style: VxText.body(layout.bodySize, color: VxColors.textSecondary),
            ),
          )
        else
          FocusTraversalGroup(
            policy: vxTraversalPolicy,
            child: SizedBox(
              height: height,
              // Built at once (a dozen cards at most), like a row of posters.
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: EdgeInsets.symmetric(horizontal: layout.gutter),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                  for (final (i, card) in cards.indexed) ...[
                    if (i > 0) SizedBox(width: layout.cardGap),
                    SizedBox(width: width, child: card),
                  ],
                  if (value == null) ...[
                    SizedBox(width: layout.cardGap),
                    SizedBox(width: width, child: const Center(child: CircularProgressIndicator())),
                  ] else if (mine) ...[
                    SizedBox(width: layout.cardGap),
                    // No sentence (developer's request, 11/12/2026): a dashed « + » that creates a list.
                    Align(
                      alignment: Alignment.topLeft,
                      child: VxAddSlot(
                        label: 'Nouvelle liste',
                        width: width * 0.5,
                        height: width / ListCardFrame.aspectRatio,
                        onPressed: () => context.push(newListLocation()),
                      ),
                    ),
                  ],
                ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}
