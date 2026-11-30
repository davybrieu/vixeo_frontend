import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/design.dart';
import '../../core/device/layout.dart';
import '../../core/links.dart';
import '../../core/theme.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/focusable.dart';
import '../../core/widgets/page_header.dart';
import '../network/network.dart';
import '../network/review_screen.dart' show TitleReviewsScreen;
import '../network/title_comments_screen.dart' show TitleCommentsScreen;
import '../profiles/avatars.dart';
import '../social/profile_view.dart' show AccountTile, ProfileHeader;
import 'models.dart';
import 'where_to_watch.dart';

/// « Voir la bande-annonce »: the best trailer, straight in YouTube (developer's request,
/// 30/11/2026: no page nor window before the video). A message when nothing could open it.
Future<void> openTrailer(BuildContext context, WidgetRef ref, Trailer trailer) async {
  final messenger = ScaffoldMessenger.of(context);
  final uri = Uri.tryParse(trailer.url);
  final opened = uri != null && await ref.read(externalLinksProvider).open(uri);
  if (!opened) showVxSnackOn(messenger, 'Impossible d’ouvrir la bande-annonce.', icon: Icons.error_outline_rounded);
}

/// The rows under the summary of a title page: « Où regarder », « Voir la bande-annonce » (the
/// video itself), « Commentaires » (as on Twitter, title_comments_screen.dart), « Avis » and « Vu
/// par », each with a preview on the right.
class TitleShortcuts extends ConsumerWidget {
  const TitleShortcuts({super.key, required this.title});
  final TitleDetails title;

  String _location(String section) => '/title/${title.type.name}/${title.id}/$section?title=${Uri.encodeComponent(title.title)}';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = Layout.of(context);
    final social = ref.watch(titleSocialProvider((type: title.type, id: title.id))).value;
    final providers = ref.watch(watchProvidersProvider((title.type, title.id, 'FR')));
    final data = providers.asData?.value ?? const <String, dynamic>{};
    final providerList = [
      ...(data['flatrate'] as List? ?? const []),
      ...(data['free'] as List? ?? const []),
      ...(data['ads'] as List? ?? const []),
      ...(data['rent'] as List? ?? const []),
      ...(data['buy'] as List? ?? const []),
    ].whereType<Map<String, dynamic>>().take(4).toList();
    final friends = social?.friends.take(4).toList() ?? const [];
    final reviews = social?.reviewsCount ?? 0;
    final comments = social?.commentsCount ?? 0;
    final trailer = title.trailers.firstOrNull ?? title.trailer;

    Widget count(IconData icon, int value) => Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, color: VxColors.textSoft, size: 19),
      const SizedBox(width: 6),
      Text(formatCount(value), style: VxText.body(layout.captionSize, color: VxColors.textSecondary, weight: FontWeight.w700)),
    ]);

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: layout.gutter),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: VxColors.surface.withValues(alpha: 0.72),
          borderRadius: BorderRadius.circular(layout.size(16, tv: 22)),
          border: Border.all(color: VxColors.line),
        ),
        child: Column(children: [
          _ShortcutRow(label: 'Où regarder',
            preview: providers.isLoading
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : _ProviderIcons(items: providerList),
            onTap: () => context.push(_location('where-to-watch'))),
          // The video itself, no page nor window before it.
          if (trailer != null)
            _ShortcutRow(label: 'Voir la bande-annonce',
              preview: const Icon(Icons.smart_display_rounded, color: Color(0xFFFF3333), size: 25),
              trailing: Icons.open_in_new_rounded,
              onTap: () => openTrailer(context, ref, trailer)),
          _ShortcutRow(label: 'Commentaires',
            preview: count(Icons.forum_outlined, comments),
            onTap: () => context.push(TitleCommentsScreen.location(title.type, title.id, title: title.title))),
          _ShortcutRow(label: 'Avis',
            preview: count(Icons.rate_review_outlined, reviews),
            onTap: () => context.push(TitleReviewsScreen.location(title.type, title.id, title: title.title))),
          _ShortcutRow(label: 'Vu par',
            preview: Row(mainAxisSize: MainAxisSize.min, children: [
              if (friends.isEmpty)
                Text(social == null ? '—' : '0', style: VxText.body(layout.captionSize, color: VxColors.textSecondary))
              else
                for (final friend in friends)
                  Padding(padding: const EdgeInsets.only(left: 4), child: AvatarTile(
                    avatarId: friend.profile.avatar, photoUrl: friend.profile.photoUrl,
                    initial: ProfileHeader.initialOf(friend.profile.name),
                    size: layout.size(28, tv: 40), radius: layout.size(14, tv: 20))),
            ]),
            onTap: () => context.push(_location('watched-by'))),
        ]),
      ),
    );
  }
}

class _ProviderIcons extends StatelessWidget {
  const _ProviderIcons({required this.items});
  final List<Map<String, dynamic>> items;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
    for (final item in items)
      Padding(padding: const EdgeInsets.only(left: 4), child: ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: SizedBox(width: 28, height: 28,
          child: NetImage(
            url: item['logo_url'] as String?,
            seed: item['provider_id'] as int? ?? 0,
            fallback: const Icon(Icons.tv_rounded, size: 20, color: VxColors.textMuted),
          ))),
      ),
  ]);
}

class _ShortcutRow extends StatelessWidget {
  const _ShortcutRow({
    required this.label,
    required this.preview,
    required this.onTap,
    this.trailing = Icons.chevron_right_rounded,
  });
  final String label;
  final Widget preview;
  final VoidCallback onTap;

  /// The arrow on the right; « open in another app » for the trailer.
  final IconData trailing;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    return VxFocusable(
      borderRadius: 12, onPressed: onTap, semanticLabel: label,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: layout.space(VxSpace.m), vertical: layout.space(VxSpace.s)),
        child: Row(children: [
          Expanded(child: Text(label, style: VxText.body(layout.bodySize, weight: FontWeight.w600))),
          preview,
          SizedBox(width: layout.space(VxSpace.s)),
          Icon(trailing, color: VxColors.textSoft, size: layout.size(trailing == Icons.chevron_right_rounded ? 22 : 18, tv: 30)),
        ]),
      ),
    );
  }
}

enum TitleInfoSection { providers, watchedBy }

class TitleInfoScreen extends ConsumerWidget {
  const TitleInfoScreen({super.key, required this.type, required this.id, required this.section});
  final MediaType type;
  final int id;
  final TitleInfoSection section;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final label = switch (section) {
      TitleInfoSection.providers => 'Où regarder',
      TitleInfoSection.watchedBy => 'Vu par',
    };
    final social = ref.watch(titleSocialProvider((type: type, id: id)));
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            VxPageHeader(title: label, back: true),
            Expanded(child: _body(context, social)),
          ],
        ),
      ),
    );
  }

  Widget _body(BuildContext context, AsyncValue<TitleSocial> social) => ListView(
    padding: pageContentPadding(context),
    children: [
      if (section == TitleInfoSection.providers) WhereToWatchSection(type: type, id: id),
      if (section == TitleInfoSection.watchedBy)
        AsyncView(
          value: social,
          data: (value) => value.friends.isEmpty
              ? const EmptyState(icon: Icons.visibility_outlined, title: 'Aucun abonnement ne l’a encore vu')
              : Column(
                  children: [
                    for (final friend in value.friends)
                      ListTile(
                        leading: AvatarTile(
                          avatarId: friend.profile.avatar,
                          photoUrl: friend.profile.photoUrl,
                          initial: ProfileHeader.initialOf(friend.profile.name),
                          size: 44,
                          radius: 22,
                        ),
                        title: Text(friend.profile.name),
                        subtitle: Text(friend.rating == null ? 'Vu' : 'Note : ${friend.rating}/10'),
                        onTap: () => context.push(AccountTile.location(friend.profile.username)),
                      ),
                  ],
                ),
        ),
    ],
  );
}
