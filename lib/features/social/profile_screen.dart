import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/api_exception.dart';
import '../../core/design.dart';
import '../../core/device/layout.dart';
import '../../core/share.dart';
import '../../core/theme.dart';
import '../../core/widgets/card.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/menu.dart';
import '../../core/widgets/page_header.dart';
import '../auth/session.dart';
import '../catalog/models.dart';
import '../catalog/paging.dart';
import '../library/library.dart';
import '../library/my_list_screen.dart';
import '../messages/messages.dart' show conversationLocation, startConversation;
import '../network/actions.dart' show canRecommend, recommendToFriend, showMemberMenu;
import '../network/hidden_accounts_screen.dart';
import '../network/network.dart' show activityProvider, memberListsProvider, myListsProvider;
import '../network/profile_sections.dart';
import '../notifications/inbox.dart';
import '../profiles/covers.dart';
import '../profiles/profile_editor_screen.dart';
import '../profiles/settings_rows.dart';
import '../tmdb/reviews_screen.dart';
import '../tmdb/tmdb.dart';
import '../notifications/inbox_screen.dart';
import '../shell/app_shell.dart' show NavigationBadge, unreadLabel;
import 'find_friends.dart';
import 'follow_requests_screen.dart';
import 'profile_statistics.dart';
import 'profile_view.dart';
import 'social_repository.dart';

/// « Profil » (tab): the signed-in account's single profile (`ProfileView`). At the top right
/// « Partager le profil » (the drop-down of a title page), « Notifications » and « ⋮ » (« Modifier
/// mon profil », « Paramètres », « Comptes bloqués », « Comptes masqués », « Se déconnecter »); then
/// its avatar, name, @username, bio, following, followers and networks; then three tabs (developer's
/// request, 07/12/2026): « Profil » (my lists, my latest reviews, my J'aime and my titles watched,
/// one section under the other), « Activité » and « Statistiques » (figures and personality). The
/// arrow of a section opens it whole.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(sessionProvider).profile;
    if (profile == null) {
      return EmptyState(
        icon: Icons.person_outline_rounded,
        title: 'Profil indisponible',
        message: 'Le profil associé à ce compte est introuvable.',
      );
    }
    final username = profile.username?.trim() ?? '';
    final social = username.isEmpty ? null : ref.watch(socialProfileProvider(username)).value;

    // « À voir », « J'aime » ❤ and « Vus » from what this device keeps up to
    // date (a change shows at once).
    final library = ref.watch(libraryProvider);
    AsyncValue<List<MediaItem>> titles(List<MediaItem> Function(LibraryState state) of) => switch (library) {
      AsyncValue(:final value?) => withCatalogDetails(ref, of(value).take(profileGridShown).toList()),
      AsyncValue(:final error?) => AsyncError<List<MediaItem>>(error, StackTrace.empty),
      _ => const AsyncLoading<List<MediaItem>>(),
    };
    final liked = titles((state) => [for (final item in state.liked) ?item.asMediaItem]);
    final watched = titles((state) => state.watched);
    // « Mes avis »: the first page (20; the tab shows the latest ones) and how many there are.
    final reviewsPage = ref.watch(myReviewsProvider((type: null, order: RatedOrder.recent, page: 1)));
    // The number on « Notifications » (read again as the pages change: AppShell's _UnreadWatcher).
    final unread = ref.watch(unreadNotificationsProvider);
    final reviews = reviewsPage.whenData((page) => page.items);
    final layout = Layout.of(context);

    return ProfileView(
      // Mine, as this device keeps it (a change shows at once).
      cover: profile.cover != null
          ? ProfileCover(coverId: profile.cover, imageUrl: profile.coverUrl)
          : ProfileCover(coverId: social?.cover, imageUrl: social?.coverUrl),
      onRefresh: () async {
        if (username.isNotEmpty) {
          ref.invalidate(socialProfileProvider(username));
          ref.invalidate(activityProvider(username));
          ref.invalidate(myListsProvider);
        }
        ref.invalidate(myReviewsProvider);
        await ref.read(libraryProvider.notifier).refresh();
      },
      // « Partager le profil » (not on TV), « Notifications » with the number of unread ones
      // (developer's request, 25/11/2026: not in the navigation any more), then « ⋮ ». No button in
      // the header: the shown tab takes the focus on arrival (TV).
      focusTabs: true,
      actions: [
        if (social?.shareUrl case final url? when canShareLinks)
          ProfileShareButton(url: url, username: username, name: profile.name, mine: true),
        NavigationBadge(
          count: unread,
          size: layout.isLarge ? layout.tv(26) : 17,
          child: VxHeaderAction(
            icon: unread > 0 ? Icons.notifications_rounded : Icons.notifications_none_rounded,
            label: unread > 0 ? 'Notifications, ${unreadLabel(unread)}' : 'Notifications',
            onPressed: () => context.push(InboxScreen.location),
          ),
        ),
        Builder(
          builder: (anchor) => VxHeaderAction(
            icon: Icons.more_vert_rounded,
            label: 'Plus d’options',
            onPressed: () => _showMyMenu(anchor, ref, profile.id),
          ),
        ),
      ],
      header: ProfileHeader(
        name: profile.name,
        avatarId: profile.avatar,
        photoUrl: profile.photoUrl,
        username: username,
        isPrivate: profile.isPrivate,
        links: profile.socialLinks.isNotEmpty ? profile.socialLinks : social?.socialLinks ?? const [],
        bio: profile.bio ?? social?.bio,
        followers: social?.followersCount,
        following: social?.followingCount,
        onFollowers: () => context.push('/profile/social/followers'),
        onFollowing: () => context.push('/profile/social/following'),
      ),
      tabs: [
        // « Profil »: sections one under the other (developer's request, 07/12/2026: sections rather
        // than tabs), then « Activité » and « Statistiques ».
        (
          label: 'Profil',
          sections: [
            if (username.isEmpty)
              const ProfileColumn(child: WatchlistCard())
            else
              ProfileListsSection(username: username, mine: true),
            ProfileReviewsSection(
              title: 'Mes avis',
              reviews: reviews,
              mine: true,
              compact: true,
              emptyMessage: 'Notez un film, une série ou un épisode depuis sa fiche : votre avis apparaîtra ici.',
              onSeeAll: () => context.push('/reviews'),
              count: reviewsPage.value?.totalResults,
            ),
            ProfileTitlesSection(
              title: 'Mes J’aime',
              titles: liked,
              compact: true,
              emptyMessage: 'Aimez des films et des séries avec le cœur de leur fiche : ils apparaîtront ici.',
              onSeeAll: () => context.push('/profile/social/liked'),
              count: library.value?.liked.length,
            ),
            ProfileTitlesSection(
              title: 'Mes titres vus',
              titles: watched,
              compact: true,
              emptyMessage: 'Les films et les séries que vous marquez comme vus, ou que vous notez, apparaîtront ici.',
              onSeeAll: () => context.push('/profile/social/watched'),
              count: library.value?.watched.length,
            ),
          ],
        ),
        (
          label: 'Activité',
          sections: [
            if (username.isEmpty) _chooseUsername else ProfileActivitySection(username: username, mine: true),
          ],
        ),
        (
          label: 'Statistiques',
          sections: [
            if (username.isEmpty) _chooseUsername else ProfileStatisticsSection(username: username, mine: true),
          ],
        ),
      ],
    );
  }
}

/// My « Activité » and « Statistiques » without a username yet.
const _chooseUsername = EmptyState(
  icon: Icons.alternate_email_rounded,
  title: 'Choisissez un pseudo',
  message: 'Dans « ⋮ » → « Modifier mon profil » : votre activité, vos statistiques et votre page apparaîtront ici.',
);

/// « Partager le profil » (developer's request, 07/12/2026: the same as « Partager » of a title
/// page): a drop-down with « Partager via… » (Android's share sheet), « Envoyer à un ami » (a
/// message, the profile's card) and « Copier le lien ». Not on a TV.
class ProfileShareButton extends ConsumerWidget {
  const ProfileShareButton({
    super.key,
    required this.url,
    required this.username,
    required this.name,
    this.mine = false,
  });

  final String url;
  final String username;
  final String name;

  /// My own profile: « Retrouve-moi sur Vixeo ».
  final bool mine;

  Future<void> _copy(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: url));
    if (context.mounted) showVxSnack(context, 'Lien copié', icon: Icons.link_rounded);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sharer = ref.watch(linkSharerProvider);
    final message = mine ? 'Retrouve-moi sur Vixeo : $name (@$username)' : 'Le profil de $name (@$username) sur Vixeo';
    return Builder(
      builder: (anchor) => VxHeaderAction(
        icon: Icons.share_outlined,
        label: 'Partager le profil',
        onPressed: () => showVxMenu(
          anchor,
          label: 'Partager le profil',
          items: [
            if (sharer.hasShareSheet)
              vxMenuItem(
                Icons.ios_share_rounded,
                'Partager via…',
                () => shareLink(ref, context, url: url, message: message, subject: 'Vixeo'),
              ),
            if (canRecommend(ref))
              vxMenuItem(
                Icons.send_outlined,
                'Envoyer à un ami',
                () => recommendToFriend(context, (type: 'profile', id: username, label: name)),
              ),
            vxMenuItem(Icons.link_rounded, 'Copier le lien', () => _copy(context)),
          ],
        ),
      ),
    );
  }
}

/// « ⋮ » of my page: a drop-down under the button ([anchor]: the button's context).
Future<void> _showMyMenu(BuildContext anchor, WidgetRef ref, int profileId) {
  final phone = Layout.of(anchor).isPhone;
  return showVxMenu(
    anchor,
    label: 'Plus d’options',
    items: [
      vxMenuItem(
        Icons.edit_outlined,
        'Modifier mon profil',
        () => anchor.push(ProfileEditorScreen.editLocation(profileId)),
      ),
      // A phone opens « Paramètres » over the page; elsewhere it is a destination of the rail.
      vxMenuItem(
        Icons.settings_outlined,
        'Paramètres',
        () => phone ? anchor.push('/settings') : anchor.go('/settings'),
      ),
      vxMenuItem(Icons.block_rounded, 'Comptes bloqués', () => anchor.push(HiddenAccountsScreen.blockedLocation)),
      vxMenuItem(
        Icons.visibility_off_outlined,
        'Comptes masqués',
        () => anchor.push(HiddenAccountsScreen.mutedLocation),
      ),
      vxMenuItem(
        Icons.logout_rounded,
        'Se déconnecter',
        () => ref.read(sessionProvider.notifier).logout(),
        danger: true,
      ),
    ],
  );
}

/// A member's page (`/member/:username`): the same page as mine (`ProfileView`), with the same tabs
/// (« Profil », « Activité », « Statistiques »), « Envoyer un message » just left of « Suivre » and, at
/// the top right, « Partager le profil » and « ⋮ ». My own page opened from a list has no button in
/// its header.
class PublicProfileScreen extends ConsumerWidget {
  const PublicProfileScreen({super.key, required this.username});

  final String username;

  /// Where a member's titles, reviews or accounts open: `a-voir`, `aimes`, `vus`, `personnes`,
  /// `avis`, `abonnes`, `abonnements`.
  String _section(String section) => '/member/${Uri.encodeComponent(username)}/$section';

  /// Opens the conversation with the member (a request when there was none).
  Future<void> _write(BuildContext context, WidgetRef ref, String username) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final id = await startConversation(ref, username);
      if (context.mounted) await context.push(conversationLocation(id));
    } on ApiException catch (e) {
      showVxSnackOn(messenger, e.message, icon: Icons.error_outline_rounded);
    } catch (_) {
      showVxSnackOn(messenger, 'Impossible d’écrire à ce membre.', icon: Icons.error_outline_rounded);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(socialProfileProvider(username));
    final social = profile.value;

    if (social == null) {
      return Scaffold(
        body: SafeArea(
          child: profile.hasError
              ? EmptyState(
                  icon: Icons.person_off_outlined,
                  title: 'Profil introuvable',
                  message: 'Ce profil n’existe pas ou n’est pas public.',
                  action: VxButton(
                    label: 'Retour',
                    autofocus: true,
                    onPressed: () => context.canPop() ? context.pop() : context.go('/home'),
                  ),
                )
              : const Center(child: CircularProgressIndicator()),
        ),
      );
    }

    // A private account the active profile doesn't follow: only its header (like Twitter).
    final canView = social.canView || social.isSelf;

    return Scaffold(
      body: ProfileView(
        cover: ProfileCover(coverId: social.cover, imageUrl: social.coverUrl),
        back: true,
        onRefresh: () async {
          ref.invalidate(memberListsProvider);
          ref.invalidate(activityProvider(username));
          ref.invalidate(socialTitlesProvider);
          ref.invalidate(socialWatchedProvider);
          ref.invalidate(socialLikedProvider);
          ref.invalidate(socialReviewsProvider);
          ref.invalidate(socialProfileProvider(username));
          await ref.read(socialProfileProvider(username).future);
        },
        // « Partager le profil » (not on TV), then « ⋮ »: mute, block, report.
        focusTabs: social.isSelf,
        actions: [
          if (social.shareUrl case final url? when canShareLinks)
            ProfileShareButton(url: url, username: social.username, name: social.name, mine: social.isSelf),
          if (!social.isSelf && socialAvailable(ref.watch(sessionProvider)))
            Builder(
              builder: (anchor) => VxHeaderAction(
                icon: Icons.more_vert_rounded,
                label: 'Options du profil de @${social.username}',
                onPressed: () => showMemberMenu(anchor, ref, social),
              ),
            ),
        ],
        header: ProfileHeader(
          name: social.name,
          avatarId: social.avatar,
          photoUrl: social.photoUrl,
          username: social.username,
          isPrivate: social.isPrivate,
          followsYou: social.followsYou,
          compatibility: social.isSelf ? null : social.compatibility,
          links: social.socialLinks,
          bio: social.bio,
          followers: social.followersCount,
          following: social.followingCount,
          onFollowers: canView ? () => context.push(_section('followers')) : null,
          onFollowing: canView ? () => context.push(_section('following')) : null,
          // « Envoyer un message » just left of the follow button (developer's request, 07/12/2026).
          action: social.isSelf
              ? null
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (socialAvailable(ref.watch(sessionProvider))) ...[
                      VxIconAction(
                        icon: Icons.chat_bubble_outline_rounded,
                        label: 'Envoyer un message à @${social.username}',
                        dense: true,
                        onPressed: () => _write(context, ref, social.username),
                      ),
                      SizedBox(width: Layout.of(context).space(VxSpace.xs)),
                    ],
                    Flexible(child: _FollowButton(profile: social)),
                  ],
                ),
        ),
        tabs: social.isBlocked
            ? [
                (
                  label: 'Profil',
                  sections: [
                    EmptyState(
                      icon: Icons.block_rounded,
                      title: 'Compte bloqué',
                      message:
                          'Vous avez bloqué @${social.username} : vous ne voyez plus ses publications et il ne voit plus '
                          'les vôtres. « … » en haut de la page pour le débloquer.',
                    ),
                  ],
                ),
              ]
            : canView
            ? _tabs(context, ref)
            : [
                (label: 'Profil', sections: [_PrivateAccount(profile: social)]),
              ],
      ),
    );
  }

  /// « Profil » (their lists, reviews, likes and titles watched, one section under the other),
  /// « Activité » and « Statistiques ».
  List<ProfileTab> _tabs(BuildContext context, WidgetRef ref) {
    // The first page of each (20 items): the rest is behind « Voir tout ».
    final likedPage = ref.watch(socialLikedProvider((username, 1)));
    final watchedPage = ref.watch(socialWatchedProvider((username, 1)));
    final reviewsPage = ref.watch(socialReviewsProvider((username, 1)));
    final liked = likedPage.whenData((page) => page.items);
    final watched = watchedPage.whenData((page) => page.items);
    final reviews = reviewsPage.whenData((page) => page.items);
    AsyncValue<List<MediaItem>> titles(AsyncValue<List<MediaItem>> value) => switch (value.value) {
      final list? => withCatalogDetails(ref, list.take(profileTitlesShown).toList()),
      null when value.hasError => AsyncError<List<MediaItem>>(value.error!, StackTrace.empty),
      null => const AsyncLoading<List<MediaItem>>(),
    };
    return [
      (
        label: 'Profil',
        sections: [
          ProfileListsSection(username: username),
          ProfileReviewsSection(
            title: 'Ses avis',
            reviews: reviews,
            mine: false,
            compact: true,
            emptyMessage: 'Ses notes et ses commentaires apparaîtront ici.',
            onSeeAll: () => context.push(_section('reviews')),
            count: reviewsPage.value?.totalResults,
          ),
          ProfileTitlesSection(
            title: 'Ses J’aime',
            titles: titles(liked),
            compact: true,
            emptyMessage: 'Les films et les séries qu’il aime apparaîtront ici.',
            onSeeAll: () => context.push(_section('liked')),
            count: likedPage.value?.totalResults,
          ),
          ProfileTitlesSection(
            title: 'Ses titres vus',
            titles: titles(watched),
            compact: true,
            emptyMessage: 'Les films et les séries qu’il a vus apparaîtront ici.',
            onSeeAll: () => context.push(_section('watched')),
            count: watchedPage.value?.totalResults,
          ),
        ],
      ),
      (label: 'Activité', sections: [ProfileActivitySection(username: username)]),
      (label: 'Statistiques', sections: [ProfileStatisticsSection(username: username)]),
    ];
  }
}

/// In place of the sections of a private account the active profile doesn't follow (yet).
class _PrivateAccount extends StatelessWidget {
  const _PrivateAccount({required this.profile});

  final SocialProfile profile;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final requested = profile.followStatus == FollowStatus.requested;
    return ProfileColumn(
      child: VxCard(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.lock_outline_rounded, size: layout.size(28, tv: 44), color: VxColors.textSoft),
            SizedBox(width: layout.space(VxSpace.s)),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Ce compte est privé', style: VxText.title(layout.size(17, tv: 28))),
                  SizedBox(height: layout.space(VxSpace.xxs)),
                  Text(
                    requested
                        ? 'Votre demande d’abonnement est envoyée : son activité, ses listes, ses avis et ses '
                              'J’aime s’afficheront quand @${profile.username} l’aura acceptée.'
                        : 'Suivez @${profile.username} pour voir son activité, ses listes, ses avis, ses J’aime et '
                              'les titres qu’il a vus.',
                    style: VxText.body(layout.bodySize, color: VxColors.textSecondary),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// « Suivre », « Demande envoyée » (a private account hasn't accepted yet: a press withdraws the
/// request) or « Ne plus suivre » (signed in); the sign-in prompt is only a fallback for a missing session.
class _FollowButton extends ConsumerStatefulWidget {
  const _FollowButton({required this.profile});

  final SocialProfile profile;

  @override
  ConsumerState<_FollowButton> createState() => _FollowButtonState();
}

class _FollowButtonState extends ConsumerState<_FollowButton> {
  bool _busy = false;

  /// Unfollowing is asked first (like Twitter); a private account hides its lists again.
  Future<bool> _confirmUnfollow() async {
    final profile = widget.profile;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Ne plus suivre @${profile.username} ?'),
        content: Text(
          profile.isPrivate
              ? 'Ce compte est privé : pour revoir son activité, ses listes et ses avis, il faudra de nouveau '
                    'demander à le suivre.'
              : 'Ses avis, ses listes et ses titres vus n’apparaîtront plus dans votre fil d’actualité.',
          style: VxText.body(15, color: VxColors.textSoft),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
          VxButton(label: 'Ne plus suivre', autofocus: true, onPressed: () => Navigator.pop(context, true)),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _toggle() async {
    final profile = widget.profile;
    final status = profile.followStatus;
    if (status == FollowStatus.following && !await _confirmUnfollow()) return;
    if (!mounted) return;
    final repository = ref.read(socialRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final String message;
      if (status == FollowStatus.none) {
        final now = await repository.follow(profile.username);
        message = now == FollowStatus.requested
            ? 'Demande d’abonnement envoyée à @${profile.username}'
            : 'Vous suivez @${profile.username}';
      } else {
        await repository.unfollow(profile.username);
        message = status == FollowStatus.requested
            ? 'Demande d’abonnement annulée'
            : 'Vous ne suivez plus @${profile.username}';
      }
      if (!mounted) return;
      // Its counters, and its lists (shown or hidden for a private account).
      ref
        ..invalidate(socialTitlesProvider)
        ..invalidate(socialLikedProvider)
        ..invalidate(socialWatchedProvider)
        ..invalidate(socialReviewsProvider);
      ref.invalidate(socialProfileProvider(profile.username));
      showVxSnackOn(messenger, message);
    } on ApiException catch (e) {
      showVxSnackOn(messenger, e.message, icon: Icons.error_outline_rounded);
    } catch (_) {
      showVxSnackOn(messenger, 'Impossible de modifier l’abonnement.', icon: Icons.error_outline_rounded);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final signedIn = ref.watch(sessionProvider.select((s) => s.isSignedIn));
    if (!signedIn) {
      return VxButton(
        label: 'Se connecter pour suivre',
        dense: true,
        autofocus: true,
        onPressed: () => context.go(
          '/sign-in?redirect=${Uri.encodeComponent(AccountTile.location(widget.profile.username))}',
        ),
      );
    }
    // Like Twitter (developer's request, 07/12/2026): « Suivre », « Suivre en retour » (they follow
    // me), « Abonné » (a press unfollows, after a confirmation), « Demande envoyée ».
    final profile = widget.profile;
    final (label, icon, kind) = switch (profile.followStatus) {
      FollowStatus.following => ('Abonné', Icons.check_rounded, VxButtonKind.outline),
      FollowStatus.requested => ('Demande envoyée', Icons.schedule_rounded, VxButtonKind.outline),
      FollowStatus.none when profile.followsYou => (
        'Suivre en retour',
        Icons.person_add_alt_1_rounded,
        VxButtonKind.primary,
      ),
      FollowStatus.none => ('Suivre', Icons.person_add_alt_1_rounded, VxButtonKind.primary),
    };
    return VxButton(label: label, icon: icon, kind: kind, dense: true, autofocus: true, loading: _busy, onPressed: _toggle);
  }
}

/// The whole « À voir », J'aime, titles watched, reviews, followers or followed
/// profiles of a member (`/member/:username/watchlist`…) or of the active profile
/// (`/profile/social/liked`…; mine « À voir » is `/lists/watchlist`, my reviews `/reviews`). The titles
/// and the reviews are the pages of « À voir » and « Mes avis » (`MyListScreen`, `ReviewsScreen`:
/// search, filters, order); followers and followed profiles: back button, title and the members
/// (`AccountTile`). Another section: « Page
/// introuvable » (no former address is kept).
class SocialCollectionScreen extends ConsumerWidget {
  const SocialCollectionScreen({super.key, required this.section, this.username});

  /// `a-voir` (a member's), `aimes`, `vus`, `personnes`, `avis` (a member's), `abonnes`,
  /// `abonnements`.
  final String section;

  /// Null: the active profile.
  final String? username;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = Layout.of(context);
    final active = ref.watch(sessionProvider).profile;
    final handle = username ?? active?.username;
    final mine = handle == null || handle == active?.username;
    final kind = switch (section) {
      'reviews' when !mine => _Kind.reviews,
      'watchlist' when !mine => _Kind.toWatch,
      'liked' => _Kind.liked,
      'watched' => _Kind.watched,
      'followers' => _Kind.followers,
      'following' => _Kind.following,
      _ => null,
    };
    switch (kind) {
      case null:
        return const Scaffold(
          body: EmptyState(icon: Icons.explore_off_outlined, title: 'Page introuvable'),
        );
      case _Kind.toWatch:
        return MyListScreen(username: handle);
      case _Kind.liked:
        return MyListScreen(username: mine ? null : handle, collection: TitleCollection.liked);
      case _Kind.watched:
        return MyListScreen(username: mine ? null : handle, collection: TitleCollection.watched);
      case _Kind.reviews:
        return ReviewsScreen(username: handle);
      case _Kind.followers || _Kind.following:
        break;
    }
    final followers = kind == _Kind.followers;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // At the top right, the other list (developer's request, 01/12/2026): « Abonnés » and
            // « Abonnements », the one shown in green; a press replaces the page.
            VxPageHeader(
              title: followers ? 'Abonnés' : 'Abonnements',
              back: true,
              actions: [
                for (final (section, icon, label) in [
                  ('followers', Icons.people_alt_outlined, 'Abonnés'),
                  ('following', Icons.person_add_alt_1_outlined, 'Abonnements'),
                ])
                  VxHeaderAction(
                    icon: icon,
                    label: label,
                    active: (section == 'followers') == followers,
                    onPressed: (section == 'followers') == followers
                        ? null
                        : () => context.pushReplacement(
                            mine ? '/profile/social/$section' : profileSectionLocation(handle, section),
                          ),
                  ),
              ],
            ),
            // Mine: « Retrouver mes amis » and « Inviter des amis » over my following, « Mes demandes
            // d’abonnement » over my followers (developer's request, 07/12/2026).
            if (mine && handle != null && handle.isNotEmpty) _MyConnectionsActions(username: handle, followers: followers),
            Expanded(
              child: handle == null || handle.isEmpty
                  ? const EmptyState(icon: Icons.person_outline_rounded, title: 'Pseudo indisponible')
                  // 20 at a time, the next ones as the list scrolls.
                  : PagedBuilder<SocialProfile>(
                      page: (page) =>
                          socialConnectionsProvider((username: handle, followers: followers, page: page)),
                      builder: (context, pages, nearEnd) => _Paged(
                        pages: pages,
                        page: (page) =>
                            socialConnectionsProvider((username: handle, followers: followers, page: page)),
                        empty: followers ? 'Aucun abonné pour l’instant.' : 'Aucun abonnement pour l’instant.',
                        builder: (profiles, footer) => ListView.separated(
                          padding: pageContentPadding(context),
                          itemCount: profiles.length + 1,
                          separatorBuilder: (_, _) => SizedBox(height: layout.listGap),
                          itemBuilder: (_, i) {
                            if (i == profiles.length) return footer;
                            nearEnd(i, profiles.length);
                            // The list already has the page margins: no column of its own (no
                            // extra margin, developer's request, 01/12/2026).
                            return AccountTile(profile: profiles[i], autofocus: i == 0);
                          },
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

enum _Kind { toWatch, liked, watched, reviews, followers, following }

/// Over my « Abonnements »: « Retrouver mes amis » (my phone's contacts) and « Inviter des amis »
/// (my profile's link, to share); over my « Abonnés »: « Mes demandes d’abonnement » and how many
/// wait.
class _MyConnectionsActions extends ConsumerWidget {
  const _MyConnectionsActions({required this.username, required this.followers});

  final String username;
  final bool followers;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = Layout.of(context);
    final List<Widget> tiles;
    if (followers) {
      final waiting = ref.watch(followRequestsProvider).value?.length;
      tiles = [
        SettingsTile(
          icon: Icons.person_add_alt_rounded,
          color: SettingsColors.blue,
          title: 'Mes demandes d’abonnement',
          value: waiting == null || waiting == 0 ? null : '$waiting',
          semanticLabel: waiting == null || waiting == 0
              ? 'Mes demandes d’abonnement'
              : 'Mes demandes d’abonnement, $waiting en attente',
          onPressed: () => context.push(FollowRequestsScreen.location),
        ),
      ];
    } else {
      final url = ref.watch(socialProfileProvider(username)).value?.shareUrl ??
          'https://vixeo.app/member/${Uri.encodeComponent(username)}';
      tiles = [
        SettingsTile(
          icon: Icons.contacts_rounded,
          color: SettingsColors.green,
          title: 'Retrouver mes amis',
          subtitle: 'Parmi les contacts de votre téléphone',
          onPressed: () => context.push(FindFriendsScreen.location),
        ),
        if (canShareLinks)
          SettingsTile(
            icon: Icons.ios_share_rounded,
            color: SettingsColors.purple,
            title: 'Inviter des amis',
            subtitle: 'Envoyez-leur le lien de votre profil',
            onPressed: () => shareLink(
              ref,
              context,
              url: url,
              message: 'Rejoins-moi sur Vixeo pour partager nos films et nos séries : @$username',
              subject: 'Vixeo',
            ),
          ),
      ];
    }
    return Padding(
      padding: EdgeInsets.fromLTRB(layout.gutter, layout.space(VxSpace.xs), layout.gutter, 0),
      child: SettingsGroup(children: tiles),
    );
  }
}

/// The pages read of a list ([pages]): loading, failed, empty, or [builder] with the items and the
/// footer to put under them (next page coming, « Réessayer »).
class _Paged<T> extends StatelessWidget {
  const _Paged({required this.pages, required this.page, required this.empty, required this.builder});

  final PagedItems<T> pages;
  final FutureProvider<Paged<T>> Function(int page) page;
  final String empty;
  final Widget Function(List<T> items, Widget footer) builder;

  @override
  Widget build(BuildContext context) {
    if (pages.error != null) {
      return const EmptyState(icon: Icons.error_outline_rounded, title: 'Impossible de charger cette page');
    }
    if (pages.loaded == 0) return const Center(child: CircularProgressIndicator());
    if (pages.items.isEmpty && pages.complete) return EmptyState(icon: Icons.inbox_outlined, title: empty);
    return builder(pages.items, PagedFooter(pages: pages, page: page));
  }
}
