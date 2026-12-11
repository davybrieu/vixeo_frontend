import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/design.dart';
import '../../core/device/layout.dart';
import '../../core/theme.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/focus_navigation.dart';
import '../../core/widgets/focusable.dart';
import '../catalog/paging.dart';
import '../catalog/models.dart';
import '../profiles/avatars.dart';
import '../social/find_friends.dart';
import '../social/profile_view.dart' show ProfileHeader;
import 'activity_story.dart';
import 'network.dart';
import 'widgets.dart';

// The social part of the home page (developer's request, 11/12/2026): the stories of the accounts
// followed, with « Retrouver » to find its friends, and the « Listes en tendance ». Neither on a TV
// nor without a username (no social network).

/// The size of the avatars of the stories.
double _storyAvatar(Layout layout) => layout.size(64, tv: 96);

/// The stories of the accounts followed that did something this week (`homeStoriesProvider`), like
/// Instagram: first « Retrouver » (« Retrouver mes amis »), then one avatar each, ringed in jade while
/// its latest action hasn't been shown on this device (`seenStoriesProvider`); a press opens its
/// « Activité » as stories.
class HomeStoriesRow extends ConsumerWidget {
  const HomeStoriesRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = Layout.of(context);
    final stories = ref.watch(homeStoriesProvider).value ?? const <StoryAccount>[];
    final avatar = _storyAvatar(layout);
    return FocusTraversalGroup(
      policy: vxTraversalPolicy,
      child: SizedBox(
        height: avatar + layout.size(44, tv: 64),
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: EdgeInsets.symmetric(horizontal: layout.gutter, vertical: layout.space(VxSpace.xs)),
          itemCount: stories.length + 1,
          separatorBuilder: (_, _) => SizedBox(width: layout.space(VxSpace.m)),
          itemBuilder: (context, i) => i == 0 ? const _FindFriendsBubble() : _StoryBubble(account: stories[i - 1]),
        ),
      ),
    );
  }
}

/// A round button and its name under it, as a story.
class _Bubble extends StatelessWidget {
  const _Bubble({required this.label, required this.semanticLabel, required this.onPressed, required this.child});

  final String label;
  final String semanticLabel;
  final VoidCallback onPressed;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final avatar = _storyAvatar(layout);
    return SizedBox(
      width: avatar + layout.size(8, tv: 12),
      child: VxFocusable(
        borderRadius: avatar,
        semanticLabel: semanticLabel,
        onPressed: onPressed,
        child: Column(
          children: [
            child,
            SizedBox(height: layout.space(VxSpace.xxs)),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: VxText.body(layout.size(11, tv: 17), color: VxColors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}

/// « Retrouver »: « Retrouver mes amis » (contacts of the phone, verified number).
class _FindFriendsBubble extends StatelessWidget {
  const _FindFriendsBubble();

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final avatar = _storyAvatar(layout);
    return _Bubble(
      label: 'Retrouver',
      semanticLabel: 'Retrouver mes amis',
      onPressed: () => context.push(FindFriendsScreen.location),
      child: Container(
        width: avatar,
        height: avatar,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: VxColors.surface,
          border: Border.all(color: VxColors.line, width: 1.5),
        ),
        child: Icon(Icons.person_add_alt_1_rounded, color: VxColors.accent, size: avatar * 0.42),
      ),
    );
  }
}

/// An account followed: its avatar in a ring (jade while there is something new), its name.
class _StoryBubble extends ConsumerWidget {
  const _StoryBubble({required this.account});

  final StoryAccount account;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = Layout.of(context);
    final profile = account.profile;
    final seen = ref.watch(seenStoriesProvider(profile.username)).value;
    final unseen = seen != null && !seen.contains(account.latestActivityId);
    final avatar = _storyAvatar(layout);
    final ring = layout.size(2.5, tv: 4);
    final name = profile.name.trim().isEmpty ? profile.username : profile.name;
    return _Bubble(
      label: name,
      semanticLabel: unseen ? 'Stories de $name, nouvelles' : 'Stories de $name',
      onPressed: () => openActivityStory(context, (
        username: profile.username,
        name: profile.name,
        avatarId: profile.avatar,
        photoUrl: profile.photoUrl,
        mine: profile.isSelf,
      )),
      child: Container(
        width: avatar,
        height: avatar,
        padding: EdgeInsets.all(ring),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: unseen ? VxColors.accentGradient : null,
          color: unseen ? null : VxColors.line,
        ),
        child: Container(
          padding: EdgeInsets.all(ring),
          decoration: const BoxDecoration(shape: BoxShape.circle, color: VxColors.background),
          child: AvatarTile(
            avatarId: profile.avatar,
            photoUrl: profile.photoUrl,
            initial: ProfileHeader.initialOf(profile.name),
            size: avatar - ring * 4,
            radius: (avatar - ring * 4) / 2,
          ),
        ),
      ),
    );
  }
}

/// « Listes en tendance » (`trendingListsProvider`): the lists of the network the most liked and
/// commented lately, a card each (their posters, title, author, J'aime); « Voir tout »: all of them.
/// Nothing while it loads, nor without any.
class TrendingListsRow extends ConsumerWidget {
  const TrendingListsRow({super.key});

  static const location = '/lists/trending';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = Layout.of(context);
    final page = ref.watch(trendingListsProvider(1)).value;
    final lists = page?.items ?? const <SocialList>[];
    if (lists.isEmpty) return const SizedBox.shrink();
    final width = layout.size(196, tv: 300);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          'Listes en tendance',
          onSeeAll: () => context.push(location),
          count: page?.totalResults,
        ),
        FocusTraversalGroup(
          policy: vxTraversalPolicy,
          child: SizedBox(
            height: _TrendingListCard.heightOf(layout),
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.symmetric(horizontal: layout.gutter),
              itemCount: lists.length,
              separatorBuilder: (_, _) => SizedBox(width: layout.cardGap),
              itemBuilder: (context, i) => SizedBox(width: width, child: _TrendingListCard(list: lists[i])),
            ),
          ),
        ),
      ],
    );
  }
}

class _TrendingListCard extends StatelessWidget {
  const _TrendingListCard({required this.list});

  final SocialList list;

  static double _postersOf(Layout layout) => layout.size(104, tv: 160);
  static double heightOf(Layout layout) => _postersOf(layout) + layout.size(84, tv: 128);

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final author = list.author.name.trim().isEmpty ? '@${list.author.username}' : list.author.name;
    return VxFocusable(
      borderRadius: layout.size(VxRadius.card, tv: VxRadius.cardTv),
      semanticLabel: '${list.title}, ${list.summary}, de $author, ${list.likesCount} J’aime',
      onPressed: () => context.push(listLocation(list.id)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRect(
            child: SizedBox(
              height: _postersOf(layout),
              child: PosterMosaic(urls: list.cover, height: _postersOf(layout), seed: list.id),
            ),
          ),
          SizedBox(height: layout.space(VxSpace.xs)),
          Text(
            list.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: VxText.body(layout.size(13, tv: 20), weight: FontWeight.w700, height: 1.25),
          ),
          SizedBox(height: layout.space(VxSpace.xxs)),
          Text(
            '$author · ${list.summary}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: VxText.body(layout.size(11, tv: 17), color: VxColors.textSecondary),
          ),
          SizedBox(height: layout.space(VxSpace.xxs)),
          Row(
            children: [
              Icon(Icons.favorite_rounded, size: layout.size(13, tv: 20), color: VxColors.accent),
              SizedBox(width: layout.space(VxSpace.xxs)),
              Text(
                '${list.likesCount}',
                style: VxText.body(layout.size(11, tv: 17), color: VxColors.textSecondary),
              ),
              SizedBox(width: layout.space(VxSpace.s)),
              Icon(Icons.mode_comment_outlined, size: layout.size(13, tv: 20), color: VxColors.textSecondary),
              SizedBox(width: layout.space(VxSpace.xxs)),
              Text(
                '${list.commentsCount}',
                style: VxText.body(layout.size(11, tv: 17), color: VxColors.textSecondary),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// « Voir tout » of the « Listes en tendance » (`/lists/trending`): all of them, 20 at a time.
class TrendingListsScreen extends ConsumerWidget {
  const TrendingListsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = Layout.of(context);
    FutureProvider<Paged<SocialList>> page(int p) => trendingListsProvider(p);
    return PagedBuilder<SocialList>(
      page: page,
      builder: (context, pages, nearEnd) => LoadMoreOnScroll(
        onEnd: pages.complete ? null : () => nearEnd(pages.items.length, pages.items.length),
        child: NetworkPage(
          title: 'Listes en tendance',
          onRefresh: () async => ref.invalidate(trendingListsProvider),
          children: [
            if (pages.loaded == 0)
              NetworkLoading(error: pages.error, onRetry: () => ref.invalidate(page(1)))
            else if (pages.items.isEmpty)
              const EmptyState(
                icon: Icons.playlist_play_rounded,
                title: 'Aucune liste en tendance',
                message: 'Les listes les plus aimées et commentées des membres apparaîtront ici.',
              )
            else ...[
              for (final (i, list) in pages.items.indexed) ...[
                if (i > 0) SizedBox(height: layout.listGap),
                ListPost(list: list),
              ],
              PagedFooter(pages: pages, page: page),
            ],
          ],
        ),
      ),
    );
  }
}
