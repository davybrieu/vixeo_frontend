import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/design.dart';
import '../../core/device/layout.dart';
import '../../core/theme.dart';
import '../../core/widgets/add_slot.dart';
import '../../core/widgets/card.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/focusable.dart';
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
/// deleted, without a title or a description to choose. A press opens it ([location], a member's
/// [memberLocation]).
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
    final int? count;
    if (member == null) {
      titles = ref.watch(libraryProvider).value?.toWatch;
      count = titles?.length;
    } else {
      // The first page (20): the mosaic shows 4.
      titles = ref.watch(socialTitlesProvider((member, 1))).value?.items;
      count = ref.watch(socialProfileProvider(member)).value?.listCount ?? titles?.length;
    }
    final covers = [
      for (final title in titles ?? const <MediaItem>[]) ?title.posterUrl,
    ].take(4).toList();
    final summary = count == null ? '' : titleCount(count);
    return VxCard(
      padding: EdgeInsets.all(layout.space(VxSpace.m)),
      child: VxFocusable(
        borderRadius: layout.size(VxRadius.card, tv: VxRadius.cardTv),
        semanticLabel: '${WatchlistCard.name}, $summary',
        onPressed: () => context.push(member == null ? location : memberLocation(member)),
        child: Row(
          children: [
            PosterMosaic(urls: covers, height: layout.size(96, tv: 150)),
            SizedBox(width: layout.space(VxSpace.m)),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.bookmark_rounded, size: layout.size(18, tv: 28), color: VxColors.accent),
                      SizedBox(width: layout.space(VxSpace.xxs)),
                      Flexible(
                        child: Text(
                          WatchlistCard.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: VxText.body(layout.bodySize, weight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                  if (summary.isNotEmpty)
                    Text(summary, style: VxText.body(layout.captionSize, color: VxColors.textSecondary)),
                  SizedBox(height: layout.space(VxSpace.xxs)),
                  Text(
                    member == null ? 'Les films et séries à regarder plus tard.' : 'Ses films et séries à regarder.',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: VxText.body(layout.captionSize, color: VxColors.textSoft),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, size: layout.size(22, tv: 34), color: VxColors.textMuted),
          ],
        ),
      ),
    );
  }
}

/// The « Listes » tab: « À voir » first (always there, never deleted), then the profile's lists,
/// the latest first. Mine: « Nouvelle liste ».
class ProfileListsSection extends ConsumerWidget {
  const ProfileListsSection({super.key, required this.username, this.mine = false});

  final String username;
  final bool mine;

  /// Lists shown in the tab before « Voir tout ».
  static const shown = 5;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = Layout.of(context);
    // The first page (20 lists): the tab shows 5.
    final lists = mine ? ref.watch(myListsProvider((null, 1))) : ref.watch(memberListsProvider((username, 1)));
    final title = mine ? 'Mes listes' : 'Ses listes';
    final page = lists.value;
    final value = page?.items;
    // A member without a list nor anything to watch (developer's request, 11/12/2026): no section.
    final memberWatchlist = mine ? null : ref.watch(socialTitlesProvider((username, 1))).value?.items;
    if (!mine && value != null && value.isEmpty && memberWatchlist != null && memberWatchlist.isEmpty) {
      return const SizedBox.shrink();
    }
    final noList = value != null && value.isEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          title,
          onSeeAll: (value?.length ?? 0) > shown || (page?.hasMore ?? false)
              ? () => context.push(profileSectionLocation(mine ? null : username, 'lists'))
              : null,
          count: page?.totalResults,
        ),
        ProfileColumn(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Mine with lists: « Nouvelle liste »; without one, the dashed « + » below.
              if (mine && !noList) ...[
                Align(
                  alignment: Alignment.centerLeft,
                  child: VxButton(
                    label: 'Nouvelle liste',
                    icon: Icons.playlist_add_rounded,
                    kind: VxButtonKind.secondary,
                    dense: true,
                    onPressed: () => context.push(newListLocation()),
                  ),
                ),
                SizedBox(height: layout.space(VxSpace.m)),
              ],
              // A member's « À voir »: only when it has something.
              if (mine || (memberWatchlist?.isNotEmpty ?? true)) WatchlistCard(username: mine ? null : username),
              if (value == null)
                Padding(
                  padding: EdgeInsets.only(top: layout.listGap),
                  child: lists.hasError
                      ? Text(
                          'Impossible de charger les listes.',
                          style: VxText.body(layout.bodySize, color: VxColors.textSecondary),
                        )
                      : SizedBox(
                          height: layout.size(120, tv: 200),
                          child: const Center(child: CircularProgressIndicator()),
                        ),
                )
              else if (noList && mine)
                // No sentence (developer's request, 11/12/2026): a dashed « + » that creates a list.
                Padding(
                  padding: EdgeInsets.only(top: layout.listGap),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: VxAddSlot.poster(
                      context,
                      label: 'Nouvelle liste',
                      onPressed: () => context.push(newListLocation()),
                    ),
                  ),
                )
              else
                for (final list in value.take(shown)) ...[
                  SizedBox(height: layout.listGap),
                  ListPost(list: list, showAuthor: false),
                ],
            ],
          ),
        ),
      ],
    );
  }
}
