import 'package:flutter/rendering.dart';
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
import '../social/profile_view.dart' show AccountTile, FollowsYouBadge, ProfileHeader;
import '../tmdb/tmdb.dart' show formatReviewScore;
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
/// par », each with a preview on the right. Plain rows on the page (developer's request,
/// 30/11/2026, like Bingers): no background nor border, their text on the page margins (put the
/// widget in the page's column), a line between two rows.
class TitleShortcuts extends ConsumerWidget {
  const TitleShortcuts({super.key, required this.title});
  final TitleDetails title;

  String _location(String section) => '/title/${title.type.name}/${title.id}/$section?title=${Uri.encodeComponent(title.title)}';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = Layout.of(context);
    final social = ref.watch(titleSocialProvider((type: title.type, id: title.id))).value;
    final country = ref.watch(watchCountryProvider);
    final providers = ref.watch(watchProvidersProvider((title.type, title.id, country)));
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
    final inset = _ShortcutRow.insetOf(layout);

    Widget count(int value) => Text(
      formatCount(value),
      style: VxText.body(layout.bodySize, color: VxColors.textSecondary),
    );

    final rows = [
      _ShortcutRow(
        label: 'Où regarder',
        preview: providers.isLoading
            ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
            : _ProviderIcons(items: providerList),
        onTap: () => context.push(_location('where-to-watch')),
      ),
      // The video itself, no page nor window before it.
      if (trailer != null)
        _ShortcutRow(
          label: 'Voir la bande-annonce',
          preview: Icon(Icons.smart_display_rounded, color: VxColors.textSoft, size: layout.size(30, tv: 44)),
          arrow: false,
          onTap: () => openTrailer(context, ref, trailer),
        ),
      _ShortcutRow(
        label: 'Commentaires',
        preview: count(comments),
        onTap: () => context.push(TitleCommentsScreen.location(title.type, title.id, title: title.title)),
      ),
      _ShortcutRow(
        label: 'Avis',
        preview: count(reviews),
        onTap: () => context.push(TitleReviewsScreen.location(title.type, title.id, title: title.title)),
      ),
      _ShortcutRow(
        label: 'Vu par',
        preview: friends.isEmpty
            ? count(0)
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final friend in friends)
                    Padding(
                      padding: const EdgeInsets.only(left: 4),
                      child: AvatarTile(
                        avatarId: friend.profile.avatar,
                        photoUrl: friend.profile.photoUrl,
                        initial: ProfileHeader.initialOf(friend.profile.name),
                        size: layout.size(28, tv: 40),
                        radius: layout.size(14, tv: 20),
                      ),
                    ),
                ],
              ),
        onTap: () => context.push(_location('watched-by')),
      ),
    ];

    // Placed in the page's column (its margins already there): the rows' text lines up with the
    // summary above, their focus rings go [inset] past it on each side.
    return _Widened(
      by: inset,
      child: Column(
        children: [
          for (final (i, row) in rows.indexed) ...[
            // A line between two rows, none above the first one.
            if (i > 0)
              Padding(
                padding: EdgeInsets.symmetric(horizontal: inset),
                child: const Divider(height: 1, thickness: 1, color: VxColors.line),
              ),
            row,
          ],
        ],
      ),
    );
  }
}

/// The logos of the first platforms of « Où regarder ».
class _ProviderIcons extends StatelessWidget {
  const _ProviderIcons({required this.items});
  final List<Map<String, dynamic>> items;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final size = layout.size(30, tv: 44);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final item in items)
          Padding(
            padding: const EdgeInsets.only(left: 6),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(size * 0.22),
              child: SizedBox(
                width: size,
                height: size,
                child: NetImage(
                  url: item['logo_url'] as String?,
                  seed: item['provider_id'] as int? ?? 0,
                  fallback: Icon(Icons.tv_rounded, size: size * 0.7, color: VxColors.textMuted),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// A row of [TitleShortcuts]: its label on the left, [preview] and an arrow on the right (no arrow
/// with [arrow] false: the trailer opens elsewhere).
class _ShortcutRow extends StatelessWidget {
  const _ShortcutRow({required this.label, required this.preview, required this.onTap, this.arrow = true});

  final String label;
  final Widget preview;
  final VoidCallback onTap;
  final bool arrow;

  /// From the focus ring to the text: the row goes this much past the page margins.
  static double insetOf(Layout layout) => layout.size(8, tv: 12);

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final inset = insetOf(layout);
    return VxFocusable(
      borderRadius: layout.size(12, tv: 16),
      onPressed: onTap,
      semanticLabel: label,
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: layout.size(60, tv: 88)),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: inset, vertical: layout.space(VxSpace.s)),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: VxText.body(layout.bodySize * 1.08, weight: FontWeight.w600),
                ),
              ),
              preview,
              if (arrow) ...[
                SizedBox(width: layout.space(VxSpace.s)),
                Icon(Icons.chevron_right_rounded, color: VxColors.textMuted, size: layout.size(22, tv: 32)),
              ],
            ],
          ),
        ),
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
    // « Vu par » only: « Où regarder » doesn't need it.
    final social = section == TitleInfoSection.watchedBy ? ref.watch(titleSocialProvider((type: type, id: id))) : null;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            VxPageHeader(
              title: label,
              back: true,
              // The country of « Où regarder »: its flag (developer's request, 30/11/2026).
              actions: [if (section == TitleInfoSection.providers) const WatchCountryButton()],
            ),
            Expanded(child: _body(context, social)),
          ],
        ),
      ),
    );
  }

  Widget _body(BuildContext context, AsyncValue<TitleSocial>? social) => ListView(
    padding: pageContentPadding(context),
    children: [
      if (section == TitleInfoSection.providers) WhereToWatchSection(type: type, id: id),
      if (social != null)
        AsyncView(
          value: social,
          data: (value) => value.friends.isEmpty
              ? const EmptyState(icon: Icons.visibility_outlined, title: 'Aucun abonnement ne l’a encore vu')
              : Column(
                  children: [
                    for (final friend in value.friends)
                      ListTile(
                        // On the page margins: no extra margin (developer's request, 01/12/2026).
                        contentPadding: EdgeInsets.zero,
                        leading: AvatarTile(
                          avatarId: friend.profile.avatar,
                          photoUrl: friend.profile.photoUrl,
                          initial: ProfileHeader.initialOf(friend.profile.name),
                          size: 44,
                          radius: 22,
                        ),
                        title: Text(friend.profile.name),
                        subtitle: Row(
                          children: [
                            Flexible(
                              child: Text(
                                friend.rating == null ? 'Vu' : 'Note : ${formatReviewScore(friend.rating!)}/5',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (friend.profile.followsYou) ...[const SizedBox(width: 8), const FollowsYouBadge()],
                          ],
                        ),
                        onTap: () => context.push(AccountTile.location(friend.profile.username)),
                      ),
                  ],
                ),
        ),
    ],
  );
}

/// Lays [child] out [by] wider on each side than the place it is given, keeping that place's width
/// and its child's height (an OverflowBox would take every height a scrolling page offers): the
/// rows' text on the page's margins, their focus rings beyond.
class _Widened extends SingleChildRenderObjectWidget {
  const _Widened({required this.by, super.child});

  final double by;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderWidened(by);

  @override
  void updateRenderObject(BuildContext context, _RenderWidened renderObject) => renderObject.by = by;
}

class _RenderWidened extends RenderShiftedBox {
  _RenderWidened(this._by) : super(null);

  double _by;

  set by(double value) {
    if (value == _by) return;
    _by = value;
    markNeedsLayout();
  }

  @override
  Size computeDryLayout(covariant BoxConstraints constraints) {
    final child = this.child;
    if (child == null || !constraints.hasBoundedWidth) {
      return constraints.constrain(child?.getDryLayout(constraints) ?? Size.zero);
    }
    final width = constraints.maxWidth + 2 * _by;
    final childSize = child.getDryLayout(constraints.copyWith(minWidth: width, maxWidth: width));
    return constraints.constrain(Size(constraints.maxWidth, childSize.height));
  }

  @override
  void performLayout() {
    final child = this.child;
    if (child == null || !constraints.hasBoundedWidth) {
      child?.layout(constraints, parentUsesSize: true);
      size = constraints.constrain(child?.size ?? Size.zero);
      return;
    }
    final width = constraints.maxWidth + 2 * _by;
    child.layout(constraints.copyWith(minWidth: width, maxWidth: width), parentUsesSize: true);
    (child.parentData! as BoxParentData).offset = Offset(-_by, 0);
    size = constraints.constrain(Size(constraints.maxWidth, child.size.height));
  }
}
