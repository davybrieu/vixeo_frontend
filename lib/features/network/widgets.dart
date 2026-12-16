import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/api_exception.dart';
import '../../core/design.dart';
import '../../core/device/layout.dart';
import '../../core/theme.dart';
import '../../core/widgets/card.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/focusable.dart';
import '../../core/widgets/page_header.dart';
import '../catalog/models.dart';
import '../catalog/widgets.dart' show titlePath;
import '../library/actions.dart' show toggleLiked;
import '../library/library.dart';
import '../notifications/inbox.dart' show timeAgo;
import '../profiles/avatars.dart';
import '../social/profile_view.dart' show AccountTile, ProfileHeader;
import '../social/review_likes.dart';
import '../social/social_repository.dart';
import '../tmdb/rating_form.dart' show StarRow;
import '../tmdb/tmdb.dart';
import 'actions.dart';
import 'network.dart';

// The cards of the social network (vixeo_backend/docs/social.md): a review, a list, a title
// watched or liked. The same in the feed, on a title page, on a member's page; a press opens the review,
// the list or the title. Every interactive part goes through VxFocusable (remote).

/// Where a review opens: its page, with its comments.
String reviewLocation(int id) => '/reviews/$id';

/// Where a list opens.
String listLocation(int id) => '/lists/$id';

/// A poster, rounded, at a given width (2:3).
class PosterThumb extends StatelessWidget {
  const PosterThumb({super.key, required this.url, required this.width, this.seed = 0});

  final String? url;
  final double width;
  final int seed;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(width * 0.08),
    child: SizedBox(
      width: width,
      height: width * 1.5,
      child: NetImage(url: url, seed: seed),
    ),
  );
}

/// The covers of a list: its first 4 posters side by side (a dark tile without any).
class PosterMosaic extends StatelessWidget {
  const PosterMosaic({super.key, required this.urls, required this.height, this.seed = 0});

  final List<String> urls;
  final double height;
  final int seed;

  @override
  Widget build(BuildContext context) {
    final width = height / 1.5;
    if (urls.isEmpty) {
      return Container(
        width: width * 2,
        height: height,
        decoration: BoxDecoration(color: VxColors.surface, borderRadius: BorderRadius.circular(width * 0.08)),
        child: Icon(Icons.playlist_play_rounded, color: VxColors.textMuted, size: height * 0.4),
      );
    }
    // The posters overlap a little, the first one on top.
    final step = width * 0.55;
    return SizedBox(
      width: width + step * (urls.length - 1),
      height: height,
      child: Stack(
        children: [
          for (final (i, url) in urls.indexed.toList().reversed)
            Positioned(
              left: step * i,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(width * 0.08),
                  boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 8)],
                ),
                child: PosterThumb(url: url, width: width, seed: seed + i),
              ),
            ),
        ],
      ),
    );
  }
}

/// A text that reveals the story: hidden behind « Afficher » until the reader asks.
class SpoilerText extends StatelessWidget {
  const SpoilerText({super.key, required this.text, required this.spoilers, this.maxLines, this.style});

  final String text;
  final bool spoilers;
  final int? maxLines;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    return SpoilerBlur(
      covered: spoilers,
      child: Text(
        text,
        maxLines: maxLines,
        overflow: maxLines == null ? null : TextOverflow.ellipsis,
        style: style ?? VxText.body(layout.bodySize, color: VxColors.textSoft),
      ),
    );
  }
}

/// A comment, an avis or a note with spoilers (developer's request, 10/12/2026): [child] blurred,
/// « Spoiler · Afficher » over it; a tap (OK on TV) shows it, for good. Not read by screen readers
/// nor pressable while blurred. Without [revealable] (a row that opens the comment), no tap: the
/// blur only. [covered] false: [child] as it is.
class SpoilerBlur extends StatefulWidget {
  const SpoilerBlur({super.key, required this.covered, required this.child, this.revealable = true});

  final bool covered;
  final Widget child;
  final bool revealable;

  @override
  State<SpoilerBlur> createState() => _SpoilerBlurState();
}

class _SpoilerBlurState extends State<SpoilerBlur> {
  bool _revealed = false;

  @override
  Widget build(BuildContext context) {
    if (!widget.covered || _revealed) return widget.child;
    final layout = Layout.of(context);
    final radius = layout.size(VxRadius.button, tv: VxRadius.buttonTv);
    final label = Container(
      padding: EdgeInsets.symmetric(horizontal: layout.space(VxSpace.s), vertical: layout.space(VxSpace.xxs)),
      decoration: BoxDecoration(color: VxColors.scrim, borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.visibility_off_outlined, size: layout.size(16, tv: 24), color: VxColors.text),
          SizedBox(width: layout.space(VxSpace.xs)),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(text: 'Spoiler', style: VxText.body(layout.captionSize, color: VxColors.text)),
                if (widget.revealable)
                  TextSpan(
                    text: ' · Afficher',
                    style: VxText.body(layout.captionSize, color: VxColors.accent, weight: FontWeight.w700),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
    final blurred = ConstrainedBox(
      constraints: BoxConstraints(minHeight: layout.size(40, tv: 60), minWidth: double.infinity),
      child: Stack(
        alignment: Alignment.center,
        children: [
          ExcludeSemantics(
            child: IgnorePointer(
              child: ExcludeFocus(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(radius),
                  child: ImageFiltered(
                    imageFilter: ImageFilter.blur(sigmaX: 7, sigmaY: 7, tileMode: TileMode.decal),
                    child: widget.child,
                  ),
                ),
              ),
            ),
          ),
          label,
        ],
      ),
    );
    if (!widget.revealable) return Semantics(label: 'Contient des spoilers', child: ExcludeSemantics(child: blurred));
    return VxFocusable(
      borderRadius: radius,
      semanticLabel: 'Contient des spoilers. Afficher',
      onPressed: () => setState(() => _revealed = true),
      child: blurred,
    );
  }
}

/// A member, small: avatar, name, « @pseudo · il y a 5 min ». A press opens their page.
class MemberLine extends StatelessWidget {
  const MemberLine({super.key, required this.profile, this.at, this.trailing});

  final SocialProfile profile;
  final DateTime? at;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final avatar = layout.size(36, tv: 56);
    final name = profile.name.trim().isEmpty ? '@${profile.username}' : profile.name;
    final when = at == null ? null : timeAgo(at!, DateTime.now());
    return Row(
      children: [
        Expanded(
          child: VxFocusable(
            borderRadius: layout.size(VxRadius.button, tv: VxRadius.buttonTv),
            semanticLabel: '$name, @${profile.username}${when == null ? '' : ', $when'}',
            onPressed: () => context.push(AccountTile.location(profile.username)),
            child: Row(
              children: [
                AvatarTile(
                  avatarId: profile.avatar,
                  photoUrl: profile.photoUrl,
                  initial: ProfileHeader.initialOf(profile.name),
                  size: avatar,
                  radius: avatar / 2,
                ),
                SizedBox(width: layout.space(VxSpace.xs)),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: VxText.body(layout.bodySize, weight: FontWeight.w700, height: 1.2),
                      ),
                      Text(
                        when == null ? '@${profile.username}' : '@${profile.username} · $when',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: VxText.body(layout.captionSize, color: VxColors.textSecondary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        ?trailing,
      ],
    );
  }
}

/// An icon and a number (comments…), pressable.
class CountAction extends StatelessWidget {
  const CountAction({
    super.key,
    required this.icon,
    required this.count,
    required this.label,
    this.onPressed,
    this.color,
    this.showZero = false,
  });

  final IconData icon;
  final int count;
  final String label;
  final VoidCallback? onPressed;
  final Color? color;

  /// « 0 » written too (the J'aime, replies and views of a comment, developer's request,
  /// 09/12/2026); otherwise a count of 0 shows the icon alone.
  final bool showZero;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    return VxFocusable(
      borderRadius: layout.size(VxRadius.button, tv: VxRadius.buttonTv),
      semanticLabel: label,
      onPressed: onPressed,
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: layout.size(40, tv: 60), minWidth: layout.size(40, tv: 60)),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: layout.space(VxSpace.xs)),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: layout.size(20, tv: 30), color: color ?? VxColors.textSecondary),
              if (count > 0 || showZero) ...[
                SizedBox(width: layout.space(VxSpace.xxs)),
                Text('$count', style: VxText.body(layout.captionSize, color: color ?? VxColors.textSecondary)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// The « … » of a card: a menu (report, send to a friend…).
class MoreButton extends StatelessWidget {
  const MoreButton({super.key, required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => CountAction(icon: Icons.more_horiz_rounded, count: 0, label: label, onPressed: onPressed);
}

/// A review as a publication (feed, title page, member page): author, title, stars, comment
/// (behind « Afficher » with spoilers), likes and comments. A press opens its page.
class ReviewPost extends ConsumerWidget {
  const ReviewPost({super.key, required this.review, this.at, this.showTitle = true, this.flat = false});

  final SocialReview review;
  final DateTime? at;

  /// The title reviewed (not on its own page).
  final bool showTitle;
  final bool flat;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = Layout.of(context);
    final item = review.item;
    final comment = item.comment?.trim() ?? '';
    return VxCard(
      flat: flat,
      padding: EdgeInsets.all(layout.space(VxSpace.m)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          MemberLine(
            profile: review.author,
            at: at ?? item.ratedAt,
            trailing: MoreButton(label: 'Options de l’avis', onPressed: () => showReviewMenu(context, ref, review)),
          ),
          SizedBox(height: layout.space(VxSpace.s)),
          VxFocusable(
            borderRadius: layout.size(VxRadius.card, tv: VxRadius.cardTv),
            semanticLabel:
                '${review.author.name} : ${item.label}, ${formatReviewScore(item.value)} sur 5${comment.isEmpty ? '' : '. Ouvrir l’avis'}',
            onPressed: () => context.push(reviewLocation(review.id)),
            // In the format of a list's publication (developer's request, 16/12/2026): the title's
            // large image, its name, then the stars and the comment.
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (showTitle) ...[
                  AspectRatio(
                    aspectRatio: ListCardFrame.aspectRatio,
                    child: SlantedImages(urls: [?(item.backdropUrl ?? item.posterUrl)], seed: item.id),
                  ),
                  SizedBox(height: layout.space(VxSpace.s)),
                  Text(
                    item.label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: VxText.body(layout.size(17, tv: 26), weight: FontWeight.w600),
                  ),
                  Text(item.subtitle, style: VxText.body(layout.captionSize, color: VxColors.textSecondary)),
                  SizedBox(height: layout.space(VxSpace.xxs)),
                ],
                Row(
                  children: [
                    StarRow(value: item.value, size: layout.size(16, tv: 26)),
                    SizedBox(width: layout.space(VxSpace.xs)),
                    Text(
                      '${formatReviewScore(item.value)}/5',
                      style: VxText.body(layout.captionSize, weight: FontWeight.w700, color: VxColors.accent),
                    ),
                  ],
                ),
                if (comment.isNotEmpty) ...[
                  SizedBox(height: layout.space(VxSpace.xs)),
                  SpoilerText(text: comment, spoilers: review.spoilers, maxLines: 6),
                ],
              ],
            ),
          ),
          SizedBox(height: layout.space(VxSpace.xs)),
          Row(
            mainAxisAlignment: MainAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!review.isMine && item.reviewId != null) ReviewLikeButton(review: item),
              if (review.isMine)
                CountAction(
                  icon: Icons.favorite_border_rounded,
                  count: item.likesCount,
                  label: '${item.likesCount} J’aime',
                ),
              CountAction(
                icon: Icons.mode_comment_outlined,
                count: review.commentsCount,
                label: review.commentsCount == 0
                    ? 'Commenter'
                    : '${review.commentsCount} ${review.commentsCount > 1 ? 'commentaires' : 'commentaire'}',
                onPressed: () => context.push(reviewLocation(review.id)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// A band between two slanted lines (null: the edge), a thin [gap] on each side: the images of a
/// list's banner, side by side on a slant.
class SlantClipper extends CustomClipper<Path> {
  const SlantClipper({required this.left, required this.right, required this.slant, required this.gap});

  final double? left;
  final double? right;
  final double slant;
  final double gap;

  @override
  Path getClip(Size size) {
    final l = left;
    final r = right;
    return Path()
      ..moveTo(l == null ? 0 : l + slant + gap, 0)
      ..lineTo(r == null ? size.width : r + slant - gap, 0)
      ..lineTo(r == null ? size.width : r - slant - gap, size.height)
      ..lineTo(l == null ? 0 : l - slant + gap, size.height)
      ..close();
  }

  @override
  bool shouldReclip(SlantClipper old) => old.left != left || old.right != right || old.slant != slant;
}

/// Images side by side, cut on a slant ([SlantClipper]), in rounded corners: the automatic banner
/// of a list (developer's request, 15/12/2026, like another app's lists). One image: alone; none:
/// a dark tile with a list icon.
class SlantedImages extends StatelessWidget {
  const SlantedImages({super.key, required this.urls, this.seed = 0, this.radius});

  final List<String> urls;
  final int seed;
  final double? radius;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final images = urls.take(3).toList();
    final Widget content;
    if (images.isEmpty) {
      content = ColoredBox(
        color: VxColors.surface,
        child: Center(
          child: Icon(Icons.playlist_play_rounded, size: layout.size(40, tv: 64), color: VxColors.textMuted),
        ),
      );
    } else if (images.length == 1) {
      content = NetImage(url: images.first, seed: seed);
    } else {
      content = LayoutBuilder(
        builder: (_, constraints) {
          final part = constraints.maxWidth / images.length;
          final slant = constraints.maxHeight * 0.1;
          return Stack(
            children: [
              for (final (i, url) in images.indexed)
                Positioned.fill(
                  child: ClipPath(
                    clipper: SlantClipper(
                      left: i == 0 ? null : part * i,
                      right: i == images.length - 1 ? null : part * (i + 1),
                      slant: slant,
                      gap: 1.5,
                    ),
                    child: NetImage(url: url, seed: seed + i),
                  ),
                ),
            ],
          );
        },
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius ?? layout.size(VxRadius.card, tv: VxRadius.cardTv)),
      child: content,
    );
  }
}

/// The banner of a list: the image chosen ([SocialList.bannerUrl]), or automatic, the backdrops
/// of its first 3 titles on a slant.
class ListBanner extends StatelessWidget {
  const ListBanner({super.key, required this.list, this.radius});

  final SocialList list;
  final double? radius;

  @override
  Widget build(BuildContext context) => SlantedImages(
    urls: list.bannerUrl != null ? [list.bannerUrl!] : list.backdrops.isNotEmpty ? list.backdrops : list.cover,
    seed: list.id,
    radius: radius,
  );
}

/// A list like the other app's (developer's request, 15/12/2026): its banner, then its name and
/// « 5 séries • 1 film » under it; [author] adds « de Léa ». A press opens it.
class ListCard extends StatelessWidget {
  const ListCard({super.key, required this.list, this.author = false});

  final SocialList list;
  final bool author;

  @override
  Widget build(BuildContext context) {
    final by = list.author.name.trim().isEmpty ? '@${list.author.username}' : list.author.name;
    return ListCardFrame(
      banner: ListBanner(list: list),
      title: list.title,
      subtitle: author ? '$by · ${list.summary}' : list.summary,
      semanticLabel: '${list.title}, ${list.summary}${author ? ', de $by' : ''}',
      onPressed: () => context.push(listLocation(list.id)),
    );
  }
}

/// The frame of a list card: a banner (about 16:9), a name and a line under it.
class ListCardFrame extends StatelessWidget {
  const ListCardFrame({
    super.key,
    required this.banner,
    required this.title,
    required this.subtitle,
    required this.onPressed,
    this.semanticLabel,
    this.leading,
  });

  final Widget banner;
  final String title;
  final String subtitle;
  final VoidCallback onPressed;
  final String? semanticLabel;

  /// Before the name (the bookmark of « À voir »).
  final Widget? leading;

  /// The banner's width over its height.
  static const aspectRatio = 1.8;

  /// Its height for a [width]: the banner, the name and the line.
  static double heightFor(BuildContext context, double width) {
    final layout = Layout.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    return width / aspectRatio +
        layout.space(VxSpace.s) +
        scaler.scale(VxText.size(layout.size(17, tv: 26))) * 1.3 +
        scaler.scale(VxText.size(layout.size(14, tv: 21))) * 1.4 +
        layout.size(4, tv: 6);
  }

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final radius = layout.size(VxRadius.card, tv: VxRadius.cardTv);
    return VxFocusable(
      borderRadius: radius,
      semanticLabel: semanticLabel ?? '$title, $subtitle',
      onPressed: onPressed,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          AspectRatio(aspectRatio: aspectRatio, child: banner),
          SizedBox(height: layout.space(VxSpace.s)),
          Row(
            children: [
              if (leading != null) ...[leading!, SizedBox(width: layout.space(VxSpace.xxs))],
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: VxText.body(layout.size(17, tv: 26), weight: FontWeight.w600, height: 1.3),
                ),
              ),
            ],
          ),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: VxText.body(layout.size(14, tv: 21), color: VxColors.textSecondary, height: 1.4),
          ),
        ],
      ),
    );
  }
}

/// A list as a publication: its covers, its title and author, likes and comments. A
/// press opens it.
class ListPost extends ConsumerWidget {
  const ListPost({super.key, required this.list, this.at, this.showAuthor = true, this.flat = false});

  final SocialList list;
  final DateTime? at;
  final bool showAuthor;
  final bool flat;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = Layout.of(context);
    return VxCard(
      flat: flat,
      padding: EdgeInsets.all(layout.space(VxSpace.m)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (showAuthor) ...[
            MemberLine(
              profile: list.author,
              at: at ?? list.updatedAt,
              trailing: MoreButton(label: 'Options de la liste', onPressed: () => showListMenu(context, ref, list)),
            ),
            SizedBox(height: layout.space(VxSpace.s)),
          ],
          VxFocusable(
            borderRadius: layout.size(VxRadius.card, tv: VxRadius.cardTv),
            semanticLabel: '${list.title}, ${list.summary}, de ${list.author.name}',
            onPressed: () => context.push(listLocation(list.id)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Its banner, like the list cards (developer's request, 15/12/2026).
                AspectRatio(aspectRatio: ListCardFrame.aspectRatio, child: ListBanner(list: list)),
                SizedBox(height: layout.space(VxSpace.s)),
                Text(
                  list.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: VxText.body(layout.size(17, tv: 26), weight: FontWeight.w600),
                ),
                Text(list.summary, style: VxText.body(layout.captionSize, color: VxColors.textSecondary)),
                if ((list.description ?? '').trim().isNotEmpty) ...[
                  SizedBox(height: layout.space(VxSpace.xxs)),
                  Text(
                    list.description!.trim(),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: VxText.body(layout.captionSize, color: VxColors.textSoft),
                  ),
                ],
              ],
            ),
          ),
          SizedBox(height: layout.space(VxSpace.xs)),
          Row(
            mainAxisAlignment: MainAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              ListLikeButton(list: list),
              CountAction(
                icon: Icons.mode_comment_outlined,
                count: list.commentsCount,
                label: list.commentsCount == 0
                    ? 'Commenter'
                    : '${list.commentsCount} ${list.commentsCount > 1 ? 'commentaires' : 'commentaire'}',
                onPressed: () => context.push(listLocation(list.id)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// A title watched or liked by followed members, in the format of a list's publication
/// (developer's request, 16/12/2026: « le même format que le premier »): the member and the date
/// at the top, the title's large image, its name, « Aimé · Film · 10 déc. 2026 » (« Vu par Léa et
/// Max… » when several), then my heart and the comments of the title. A press opens the title.
class TitlePost extends StatelessWidget {
  const TitlePost({super.key, required this.item, this.flat = false});

  final FeedTitle item;
  final bool flat;

  /// « Aimé », « Vu », « Revu », « 3 épisodes vus », then « par Léa et Max » when several.
  String get action {
    final verb = switch (item) {
      FeedLiked() => 'Aimé',
      FeedWatched(:final episodesCount) when episodesCount > 1 && item.profilesCount == 1 => '$episodesCount épisodes vus',
      FeedWatched(:final rewatch) => rewatch ? 'Revu' : 'Vu',
    };
    return item.profilesCount > 1 || item.profiles.length > 1 ? '$verb par ${item.who}' : verb;
  }

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final title = item.title;
    final liked = item is FeedLiked;
    final details = [
      action,
      title.type == MediaType.movie ? 'Film' : 'Série',
      ?title.released,
    ].join(' · ');
    final image = title.backdrop('w780') ?? title.poster('w780');
    final author = item.profiles.firstOrNull;
    return VxCard(
      flat: flat,
      padding: EdgeInsets.all(layout.space(VxSpace.m)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (author != null) ...[
            MemberLine(
              profile: author,
              at: item.createdAt,
              trailing: Padding(
                padding: EdgeInsets.symmetric(horizontal: layout.space(VxSpace.xs)),
                child: Icon(
                  liked ? Icons.favorite_rounded : Icons.visibility_outlined,
                  size: layout.size(22, tv: 34),
                  color: liked ? VxColors.accent : VxColors.textMuted,
                ),
              ),
            ),
            SizedBox(height: layout.space(VxSpace.s)),
          ],
          VxFocusable(
            borderRadius: layout.size(VxRadius.card, tv: VxRadius.cardTv),
            semanticLabel: '${item.sentence} ${title.title}, $details',
            onPressed: () => context.push(titlePath(title.type, title.id)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AspectRatio(
                  aspectRatio: ListCardFrame.aspectRatio,
                  child: SlantedImages(urls: [?image], seed: title.id),
                ),
                SizedBox(height: layout.space(VxSpace.s)),
                Text(
                  title.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: VxText.body(layout.size(17, tv: 26), weight: FontWeight.w600),
                ),
                Text(
                  details,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: VxText.body(layout.captionSize, color: VxColors.textSecondary),
                ),
              ],
            ),
          ),
          SizedBox(height: layout.space(VxSpace.xs)),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _TitleLikeAction(item: title),
              CountAction(
                icon: Icons.mode_comment_outlined,
                count: 0,
                label: 'Commentaires et avis',
                onPressed: () => context.push(
                  Uri(
                    path: '/title/${title.type.name}/${title.id}/comments',
                    queryParameters: {'title': title.title},
                  ).toString(),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// My heart on a title of the feed (my « J'aime », like the heart of its page).
class _TitleLikeAction extends ConsumerWidget {
  const _TitleLikeAction({required this.item});

  final MediaItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final liked = ref.watch(libraryProvider).value?.forItem(item)?.isLiked ?? false;
    return CountAction(
      icon: liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
      count: 0,
      color: liked ? VxColors.accent : null,
      label: liked ? 'Je n’aime plus ${item.title}' : 'J’aime ${item.title}',
      onPressed: () => toggleLiked(context, item),
    );
  }
}

/// The heart of a list (not one's own): liked at once, put back if the API refuses.
class ListLikeButton extends ConsumerStatefulWidget {
  const ListLikeButton({super.key, required this.list, this.onChanged});

  final SocialList list;
  final ValueChanged<SocialList>? onChanged;

  @override
  ConsumerState<ListLikeButton> createState() => _ListLikeButtonState();
}

class _ListLikeButtonState extends ConsumerState<ListLikeButton> {
  late bool _liked = widget.list.liked;
  late int _count = widget.list.likesCount;
  bool _busy = false;

  @override
  void didUpdateWidget(ListLikeButton old) {
    super.didUpdateWidget(old);
    if (old.list.liked != widget.list.liked || old.list.likesCount != widget.list.likesCount) {
      _liked = widget.list.liked;
      _count = widget.list.likesCount;
    }
  }

  Future<void> _toggle() async {
    if (_busy) return;
    final messenger = ScaffoldMessenger.of(context);
    final before = (_liked, _count);
    setState(() {
      _busy = true;
      _liked = !_liked;
      _count += _liked ? 1 : -1;
    });
    try {
      final after = await ref.read(networkRepositoryProvider).likeList(widget.list.id, liked: _liked);
      if (!mounted) return;
      setState(() {
        _liked = after.liked;
        _count = after.likesCount;
      });
      widget.onChanged?.call(widget.list.copyWith(liked: after.liked, likesCount: after.likesCount));
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _liked = before.$1;
          _count = before.$2;
        });
      }
      showVxSnackOn(messenger, e.message, icon: Icons.error_outline_rounded);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.list.isMine) {
      return CountAction(icon: Icons.favorite_border_rounded, count: _count, label: '$_count J’aime');
    }
    return CountAction(
      icon: _liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
      count: _count,
      color: _liked ? VxColors.dangerText : null,
      label: _liked ? 'Je n’aime plus cette liste, $_count J’aime' : 'J’aime cette liste, $_count J’aime',
      onPressed: _toggle,
    );
  }
}

/// A row of titles of the social network (numbered for a list): their posters, a press opens
/// each one.
class NumberedPosters extends StatelessWidget {
  const NumberedPosters({super.key, required this.titles, this.numbered = false, this.ranks});

  final List<MediaItem> titles;
  final bool numbered;

  /// Each title's number in the list when [titles] are filtered or sorted (its place, not the
  /// card's); null: 1, 2, 3…
  final List<int>? ranks;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final width = layout.size(110, tv: 180);
    return Wrap(
      spacing: layout.cardGap,
      runSpacing: layout.space(VxSpace.m),
      children: [
        for (final (i, title) in titles.indexed)
          SizedBox(
            width: width,
            child: VxFocusable(
              borderRadius: layout.size(VxRadius.card, tv: VxRadius.cardTv),
              semanticLabel: '${numbered ? '${ranks?[i] ?? i + 1}. ' : ''}${title.title}${title.year == null ? '' : ', ${title.year}'}',
              onPressed: () => context.push(titlePath(title.type, title.id)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Stack(
                    children: [
                      PosterThumb(url: title.posterUrl, width: width, seed: title.id),
                      if (numbered)
                        Positioned(
                          left: layout.space(VxSpace.xxs),
                          top: layout.space(VxSpace.xxs),
                          child: Container(
                            padding: EdgeInsets.symmetric(horizontal: layout.space(VxSpace.xs), vertical: 2),
                            decoration: BoxDecoration(
                              color: VxColors.accent,
                              borderRadius: BorderRadius.circular(layout.size(8, tv: 12)),
                            ),
                            child: Text(
                              '${ranks?[i] ?? i + 1}',
                              style: VxText.title(layout.size(16, tv: 26), color: VxColors.onAccent),
                            ),
                          ),
                        ),
                    ],
                  ),
                  SizedBox(height: layout.space(VxSpace.xxs)),
                  Text(
                    title.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: VxText.body(layout.captionSize, weight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// A page of the social network opened over another one: back button, title (with round
/// [actions] on its right), then [children] in a column of reading width. [onRefresh]: pull to
/// refresh; [controller]: to load more at the end.
class NetworkPage extends StatelessWidget {
  const NetworkPage({
    super.key,
    required this.title,
    required this.children,
    this.actions = const [],
    this.onRefresh,
    this.controller,
    this.bottom,
    this.floatingActionButton,
  });

  final String title;
  final List<Widget> children;

  /// Over the page, bottom right (« + » to write a comment).
  final Widget? floatingActionButton;
  final List<Widget> actions;
  final RefreshCallback? onRefresh;
  final ScrollController? controller;

  /// Fixed under the page (a field to write a comment…).
  final Widget? bottom;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    Widget list = ListView(
      controller: controller,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: pageContentPadding(context),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: layout.size(720, tv: 1200)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
          ),
        ),
      ],
    );
    if (onRefresh != null) list = RefreshIndicator(onRefresh: onRefresh!, child: list);
    return Scaffold(
      floatingActionButton: floatingActionButton,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            VxPageHeader(title: title, back: true, actions: actions),
            Expanded(child: list),
            ?bottom,
          ],
        ),
      ),
    );
  }
}

/// A loading page body, or its error with « Réessayer ».
class NetworkLoading extends StatelessWidget {
  const NetworkLoading({super.key, this.error, this.onRetry});

  final Object? error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => error == null
      ? const Padding(
          padding: EdgeInsets.only(top: 48),
          child: Center(child: CircularProgressIndicator()),
        )
      : ErrorPanel(error: error!, onRetry: onRetry);
}

/// The title of a review or a list page: poster, title, year or episode, « Voir la fiche ».
class TitleBanner extends StatelessWidget {
  const TitleBanner({super.key, required this.title, this.subtitle, this.trailing});

  final MediaItem title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    return VxFocusable(
      borderRadius: layout.size(VxRadius.card, tv: VxRadius.cardTv),
      semanticLabel: '${title.title}${subtitle == null ? '' : ', $subtitle'}. Voir la fiche',
      onPressed: () => context.push(titlePath(title.type, title.id)),
      child: Row(
        children: [
          PosterThumb(url: title.posterUrl, width: layout.size(72, tv: 120), seed: title.id),
          SizedBox(width: layout.space(VxSpace.s)),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: VxText.title(layout.size(20, tv: 34)),
                ),
                if (subtitle != null)
                  Text(subtitle!, style: VxText.body(layout.captionSize, color: VxColors.textSecondary)),
                SizedBox(height: layout.space(VxSpace.xxs)),
                Text(
                  'Voir la fiche',
                  style: VxText.body(layout.captionSize, weight: FontWeight.w700, color: VxColors.accent),
                ),
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}
