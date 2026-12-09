import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/design.dart';
import '../../core/device/layout.dart';
import '../../core/theme.dart';
import '../../core/widgets/card.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/tabs.dart';
import '../catalog/models.dart';
import '../social/review_likes.dart';
import '../tmdb/rating_form.dart' show StarRow;
import '../tmdb/review_screen.dart' show RatingSubject, ReviewScreen;
import '../tmdb/tmdb.dart';
import 'actions.dart';
import 'network.dart';
import 'share_image.dart';
import 'title_comments.dart';
import 'title_comments_screen.dart' show CommentsFeed;
import 'widgets.dart';

/// A review and its comments (`/reviews/:id`, vixeo_backend/docs/social.md): the title, the author,
/// the stars and the whole comment (behind « Afficher » with spoilers), « J'aime », then its
/// comments as in Bingers, the same as those of a title (`CommentsFeed`: « Tous » / « Abonnements »,
/// the sort, « + »). Mine: « Modifier mon avis » (« Mon avis », `/reviews/movie/550`).
class ReviewThreadScreen extends ConsumerStatefulWidget {
  const ReviewThreadScreen({super.key, required this.id});

  final int id;

  static String location(int id) => reviewLocation(id);

  @override
  ConsumerState<ReviewThreadScreen> createState() => _ReviewThreadScreenState();
}

class _ReviewThreadScreenState extends ConsumerState<ReviewThreadScreen> {
  /// Comments added (+) or deleted (−) here, over the number read with the review.
  int _comments = 0;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final review = ref.watch(socialReviewProvider(widget.id));
    final value = review.value;
    if (value == null) {
      return NetworkPage(
        title: 'Avis',
        children: [
          NetworkLoading(
            error: review.error,
            onRetry: () => ref.invalidate(socialReviewProvider(widget.id)),
          ),
        ],
      );
    }
    final item = value.item;
    final comment = item.comment?.trim() ?? '';
    final count = value.commentsCount + _comments;
    return CommentsFeed(
      // The same review, the same comments (a new key: read again).
      key: ValueKey(('review-comments', widget.id)),
      title: value.isMine ? 'Mon avis' : 'Avis de ${value.author.name}',
      target: CommentTarget.review(widget.id, (type: item.mediaType, id: item.id)),
      actions: [
        VxHeaderAction(
          icon: Icons.more_horiz_rounded,
          label: 'Options de l’avis',
          onPressed: () => showReviewMenu(context, ref, value),
        ),
      ],
      onRefresh: () async {
        ref.invalidate(socialReviewProvider(widget.id));
        setState(() => _comments = 0);
      },
      onCountChanged: (delta) => setState(() => _comments += delta),
      header: [
        TitleBanner(title: value.title, subtitle: item.subtitle),
        SizedBox(height: layout.sectionGap),
        VxCard(
          padding: EdgeInsets.all(layout.space(VxSpace.m)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              MemberLine(profile: value.author, at: item.ratedAt),
              SizedBox(height: layout.space(VxSpace.s)),
              Row(
                children: [
                  StarRow(value: item.value, size: layout.size(20, tv: 32)),
                  SizedBox(width: layout.space(VxSpace.xs)),
                  Text(
                    '${formatReviewScore(item.value)}/5',
                    style: VxText.body(layout.bodySize, weight: FontWeight.w700, color: VxColors.accent),
                  ),
                ],
              ),
              if (comment.isNotEmpty) ...[
                SizedBox(height: layout.space(VxSpace.s)),
                SpoilerText(
                  text: comment,
                  spoilers: value.spoilers && !value.isMine,
                  style: VxText.body(layout.bodySize, color: VxColors.text, height: 1.45),
                ),
              ],
              SizedBox(height: layout.space(VxSpace.xs)),
              Row(
                children: [
                  if (!value.isMine && item.reviewId != null) ReviewLikeButton(review: item),
                  if (value.isMine)
                    CountAction(
                      icon: Icons.favorite_border_rounded,
                      count: item.likesCount,
                      label: '${item.likesCount} J’aime',
                    ),
                  CountAction(
                    icon: Icons.mode_comment_outlined,
                    count: count < 0 ? 0 : count,
                    label: '${count < 0 ? 0 : count} ${count > 1 ? 'commentaires' : 'commentaire'}',
                  ),
                  const Spacer(),
                  if (!DeviceInfo.isTv)
                    CountAction(
                      icon: Icons.ios_share_rounded,
                      count: 0,
                      label: 'Partager en image',
                      onPressed: () => openStory(context, StoryContent.review(value)),
                    ),
                ],
              ),
            ],
          ),
        ),
        if (value.isMine) ...[
          SizedBox(height: layout.space(VxSpace.m)),
          Align(
            alignment: Alignment.centerLeft,
            child: VxButton(
              label: 'Modifier mon avis',
              icon: Icons.edit_outlined,
              kind: VxButtonKind.outline,
              dense: true,
              onPressed: () => context.push(ReviewScreen.location(item.target), extra: RatingSubject.of(item)),
            ),
          ),
        ],
        SizedBox(height: layout.sectionGap),
        Text('Commentaires', style: VxText.title(layout.sectionTitleSize)),
        SizedBox(height: layout.titleGap),
      ],
    );
  }
}
