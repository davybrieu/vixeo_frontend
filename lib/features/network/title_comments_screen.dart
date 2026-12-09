import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/api_exception.dart';
import '../../core/design.dart';
import '../../core/device/layout.dart';
import '../../core/share.dart';
import '../../core/theme.dart';
import '../../core/widgets/choice.dart';
import '../../core/widgets/filter_menu.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/focusable.dart';
import '../../core/widgets/page_header.dart';
import '../auth/session.dart';
import '../catalog/models.dart';
import '../catalog/widgets.dart' show titlePath;
import '../notifications/inbox.dart' show socialAvailable, timeAgo;
import '../profiles/avatars.dart';
import '../social/profile_view.dart' show AccountTile, ProfileHeader;
import '../tmdb/rating_form.dart' show StarRow;
import '../tmdb/tmdb.dart' show formatReviewScore;
import 'actions.dart';
import 'comment_composer_screen.dart';
import 'network.dart';
import 'share_image.dart';
import 'title_comments.dart';
import 'widgets.dart';

// Comments as in Bingers (developer's requests, 30/11/2026 and 01/12/2026;
// vixeo_backend/docs/social.md), the same for a title (« Commentaires » of its page,
// `/title/:type/:id/comments`) and for a review (`/reviews/:id`): « Tous » / « Abonnements », the
// sort in the header, the comments one under the other (author and date, « … », the text,
// « Traduit depuis l’anglais · Afficher l’original », the photo or the GIF, then the heart, the
// replies and « Partager »), and « + » to write one on its own page (comment_composer_screen.dart).
// A press opens the thread of a comment (`/comments/:id`). On a TV they are read (and liked) only.

int _atLeastZero(int value) => value < 0 ? 0 : value;

/// Whether the active profile writes comments here: a member with a username, not on a TV.
bool canWriteComments(WidgetRef ref) => socialAvailable(ref.watch(sessionProvider)) && !DeviceInfo.isTv;

/// « Commentaires et avis » of a title (developer's request, 09/12/2026: no more « Avis » page).
class TitleCommentsScreen extends StatelessWidget {
  const TitleCommentsScreen({super.key, required this.type, required this.id, this.title});

  final MediaType type;
  final int id;

  /// The title's name (in the address, for an older link; not shown).
  final String? title;

  static String location(MediaType type, int id, {String? title}) => Uri(
    path: '/title/${type.name}/$id/comments',
    queryParameters: {'title': ?title},
  ).toString();

  /// Without the title's name under the header (developer's request, 02/12/2026).
  @override
  Widget build(BuildContext context) =>
      CommentsFeed(title: 'Commentaires et avis', target: CommentTarget.title((type: type, id: id)), header: const []);
}

/// The comments of a title or a review on a page: [header] first (the review…), then « Tous » /
/// « Abonnements », the comments 20 at a time as the page scrolls, and « + » (a member, not on a
/// TV). The sort (« Populaires » / « Récents », and by rating) is in the header, before [actions].
/// A title's (« Commentaires et avis », developer's request, 09/12/2026): « Avec avis » (the
/// comments with a rating, by default, with a minimum rating) or « Sans avis » under the tabs.
class CommentsFeed extends ConsumerStatefulWidget {
  const CommentsFeed({
    super.key,
    required this.title,
    required this.target,
    this.header = const [],
    this.actions = const [],
    this.onRefresh,
    this.onCountChanged,
  });

  final String title;
  final CommentTarget target;
  final List<Widget> header;
  final List<Widget> actions;

  /// Pulled down: what the header shows is read again too.
  final Future<void> Function()? onRefresh;

  /// Comments added (+) or deleted (−), replies included.
  final ValueChanged<int>? onCountChanged;

  @override
  ConsumerState<CommentsFeed> createState() => _CommentsFeedState();
}

class _CommentsFeedState extends ConsumerState<CommentsFeed> {
  final _scroll = ScrollController();
  final _comments = <TitleComment>[];
  CommentSort _sort = CommentSort.popular;
  bool _following = false;

  /// A title's comments with a review, without, or both (null, by default); a review's: all.
  CommentReviews? _reviews;

  bool get _onTitle => widget.target.reviewId == null;

  /// At least this rating (on 10), with a review; null: any.
  double? _minRating;
  int _page = 0;
  bool _hasMore = true;
  bool _loading = false;
  Object? _error;

  /// Another sort or tab: the answers of the previous one are dropped.
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 600) _load();
    });
    _load();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load({bool reset = false}) async {
    if (reset) {
      _generation++;
      _comments.clear();
      _page = 0;
      _hasMore = true;
      _error = null;
      _loading = false;
    }
    if (_loading || !_hasMore) return;
    final generation = _generation;
    setState(() => _loading = true);
    try {
      final page = await ref
          .read(titleCommentsRepositoryProvider)
          .comments(
            widget.target,
            sort: _sort,
            following: _following,
            reviews: _reviews,
            minRating: _minRating,
            page: _page + 1,
          );
      if (!mounted || generation != _generation) return;
      setState(() {
        final known = {for (final c in _comments) c.id};
        _comments.addAll(page.comments.where((c) => !known.contains(c.id)));
        _page = page.page;
        _hasMore = page.hasMore;
      });
    } catch (error) {
      if (mounted && generation == _generation) setState(() => _error = error);
    } finally {
      if (mounted && generation == _generation) setState(() => _loading = false);
    }
  }

  Future<void> _chooseSort() async {
    final sort = await showSortMenu<CommentSort>(
      context,
      options: [
        for (final sort in CommentSort.values)
          if (!sort.byRating || _reviews == CommentReviews.withReview) (sort, sort.label),
      ],
      selected: _sort,
    );
    if (sort == null || sort == _sort || !mounted) return;
    setState(() => _sort = sort);
    _load(reset: true);
  }

  /// A filter other than the default ones (everyone, with and without a review, any rating).
  bool get _filtered => _following || _reviews != null || _minRating != null;

  void _resetFilters() {
    setState(() {
      _following = false;
      _reviews = null;
      _minRating = null;
      if (_sort.byRating) _sort = CommentSort.popular;
    });
    _load(reset: true);
  }

  Future<void> _chooseReviews() async {
    final choice = await showVxChoice<CommentReviews>(
      context,
      title: 'Afficher',
      options: [(null, 'Les deux'), for (final reviews in CommentReviews.values) (reviews, reviews.label)],
      selected: _reviews,
    );
    if (choice == null || choice.$1 == _reviews || !mounted) return;
    final reviews = choice.$1;
    setState(() {
      _reviews = reviews;
      // Not only reviews: no rating to sort or filter by.
      if (reviews != CommentReviews.withReview) {
        _minRating = null;
        if (_sort.byRating) _sort = CommentSort.popular;
      }
    });
    _load(reset: true);
  }

  /// « Note minimale »: 1 to 5 stars (2 to 10 for the API), or any.
  Future<void> _chooseMinRating() async {
    final choice = await showVxChoice<double>(
      context,
      title: 'Note minimale',
      options: [
        (null, 'Toutes les notes'),
        for (var stars = 1; stars <= 5; stars++)
          (stars * 2.0, stars == 5 ? '5 étoiles' : '$stars étoile${stars > 1 ? 's' : ''} et plus'),
      ],
      selected: _minRating,
    );
    if (choice == null || choice.$1 == _minRating || !mounted) return;
    setState(() => _minRating = choice.$1);
    _load(reset: true);
  }

  /// « Comptes »: everyone (by default) or only the accounts I follow, and mine.
  Future<void> _chooseAccounts() async {
    final choice = await showVxChoice<bool>(
      context,
      title: 'Comptes',
      options: const [(false, 'Tous'), (true, 'Abonnements')],
      selected: _following,
    );
    final following = choice?.$1;
    if (following == null || following == _following || !mounted) return;
    setState(() => _following = following);
    _load(reset: true);
  }

  /// « + »: on a title, « Un avis » or « Un commentaire » first (developer's request, 09/12/2026);
  /// a review edits mine when I have one (one per member and title), otherwise writes it.
  Future<void> _write() async {
    final target = widget.target;
    var review = false;
    if (target.reviewId == null) {
      final choice = await showVxChoice<bool>(
        context,
        title: 'Publier',
        options: const [(true, 'Un avis'), (false, 'Un commentaire')],
        selected: null,
      );
      if (choice == null || choice.$1 == null || !mounted) return;
      review = choice.$1!;
    }
    final comment = review
        ? await openReviewComposer(context, target.title)
        : await openCommentComposer(context, target: target);
    if (comment == null || !mounted) return;
    if (_comments.any((c) => c.id == comment.id)) {
      _replace(comment);
      return;
    }
    // Mine at the top.
    setState(() => _comments.insert(0, comment));
    _countChanged(1);
  }

  /// « Commentaires » of the title page, the review's number.
  void _countChanged(int delta) {
    if (widget.target.reviewId == null) ref.invalidate(titleSocialProvider(widget.target.title));
    widget.onCountChanged?.call(delta);
  }

  void _replace(TitleComment comment) {
    final i = _comments.indexWhere((c) => c.id == comment.id);
    if (i >= 0) setState(() => _comments[i] = comment);
  }

  void _removed(TitleComment comment, CommentRemoval removal) {
    setState(() {
      if (removal == CommentRemoval.blocked) {
        _comments.removeWhere((c) => c.author.id == comment.author.id);
      } else {
        _comments.removeWhere((c) => c.id == comment.id);
      }
    });
    if (removal == CommentRemoval.deleted) _countChanged(-1 - comment.repliesCount);
  }

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final canWrite = canWriteComments(ref);
    return NetworkPage(
      title: widget.title,
      controller: _scroll,
      onRefresh: () async {
        await widget.onRefresh?.call();
        await _load(reset: true);
      },
      // « Filtrer » (everyone or the accounts I follow, with or without a review or both, the
      // minimum rating) and « Trier » at the top right, as on every page; no « Tous » /
      // « Abonnements » tabs (developer's request, 09/12/2026).
      actions: [
        FilterAction(
            active: _filtered,
            onPressed: () => showFilterMenu(
              context,
              items: () => [
                FilterMenuItem('Comptes', _following ? 'Abonnements' : 'Tous', _chooseAccounts),
                if (_onTitle) FilterMenuItem('Afficher', _reviews?.label ?? 'Les deux', _chooseReviews),
                if (_reviews == CommentReviews.withReview)
                  FilterMenuItem(
                    'Note minimale',
                    _minRating == null ? 'toutes' : '${formatReviewScore(_minRating!)}/5',
                    _chooseMinRating,
                  ),
              ],
              onReset: () => _filtered ? _resetFilters : null,
            ),
          ),
        SortAction(current: _sort.label, active: _sort != CommentSort.popular, onPressed: _chooseSort),
        ...widget.actions,
      ],
      floatingActionButton: canWrite ? WriteCommentButton(onPressed: _write) : null,
      children: [
        ...widget.header,
        if (DeviceInfo.isTv) ...[
          Text(
            'Commentez depuis l’appli Vixeo de votre téléphone.',
            style: VxText.body(layout.captionSize, color: VxColors.textMuted),
          ),
          SizedBox(height: layout.space(VxSpace.s)),
        ],
        if (_comments.isEmpty && !_loading)
          _error != null
              ? ErrorPanel(error: _error!, onRetry: () => _load(reset: true))
              : _reviews == CommentReviews.withReview
              ? EmptyState(
                  icon: Icons.star_outline_rounded,
                  title: 'Aucun avis',
                  message: _minRating != null || _following
                      ? 'Aucun avis ne correspond à ces filtres.'
                      : canWrite
                      ? 'Personne n’a encore donné son avis : appuyez sur « + » et ajoutez une note.'
                      : 'Personne n’a encore donné son avis.',
                )
              : _following
              ? const EmptyState(
                  icon: Icons.people_outline_rounded,
                  title: 'Aucun commentaire de vos abonnements',
                  message: 'Les comptes que vous suivez n’ont pas encore commenté.',
                )
              : EmptyState(
                  icon: Icons.forum_outlined,
                  title: _onTitle ? 'Aucun commentaire ni avis' : 'Aucun commentaire',
                  message: _reviews != null
                      ? 'Aucun commentaire ne correspond à ces filtres.'
                      : canWrite
                      ? 'Personne n’a encore commenté : appuyez sur « + » pour lancer la conversation.'
                      : 'Personne n’a encore commenté.',
                ),
        for (final (i, comment) in _comments.indexed) ...[
          if (i > 0) const Divider(height: 1, thickness: 1, color: VxColors.line),
          CommentPost(
            key: ValueKey(comment.id),
            comment: comment,
            onChanged: _replace,
            onRemoved: (removal) => _removed(comment, removal),
          ),
        ],
        if (_loading) const NetworkLoading(),
        // Room for « + » under the last comment.
        if (canWrite) SizedBox(height: layout.space(VxSpace.xxl)),
      ],
    );
  }
}

/// « + » at the bottom right of the comments: writes one (its own page).
class WriteCommentButton extends StatelessWidget {
  const WriteCommentButton({super.key, required this.onPressed, this.label = 'Écrire un commentaire'});

  final VoidCallback onPressed;
  final String label;

  @override
  Widget build(BuildContext context) {
    final size = Layout.of(context).size(58, tv: 88);
    return VxFocusable(
      borderRadius: size / 2,
      semanticLabel: label,
      onPressed: onPressed,
      child: Container(
        width: size,
        height: size,
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          gradient: VxColors.accentGradient,
          boxShadow: [BoxShadow(color: Color(0x66000000), blurRadius: 16, offset: Offset(0, 6))],
        ),
        child: Icon(Icons.add_rounded, color: VxColors.onAccent, size: size * 0.52),
      ),
    );
  }
}

/// The thread of a comment (`/comments/:id`): its title (or the review it is on), the comments it
/// answers (the first one first), the comment, then its replies (the oldest first, 20 at a time)
/// and, at the bottom, « Répondre à … », which opens the page to write.
class CommentThreadScreen extends ConsumerWidget {
  const CommentThreadScreen({super.key, required this.id});

  final int id;

  static String location(int id) => '/comments/$id';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final thread = ref.watch(titleCommentThreadProvider(id));
    return thread.when(
      data: (data) => _Thread(key: ValueKey(id), thread: data),
      loading: () => const NetworkPage(title: 'Commentaire', children: [NetworkLoading()]),
      error: (error, _) => NetworkPage(
        title: 'Commentaire',
        children: [
          NetworkLoading(error: error, onRetry: () => ref.invalidate(titleCommentThreadProvider(id))),
        ],
      ),
    );
  }
}

class _Thread extends ConsumerStatefulWidget {
  const _Thread({super.key, required this.thread});

  final TitleCommentThread thread;

  @override
  ConsumerState<_Thread> createState() => _ThreadState();
}

class _ThreadState extends ConsumerState<_Thread> {
  final _scroll = ScrollController();
  late TitleComment _comment = widget.thread.comment;
  late final _ancestors = [...widget.thread.ancestors];
  final _replies = <TitleComment>[];
  int _page = 0;
  bool _hasMore = true;
  bool _loading = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 600) _load();
    });
    _load();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load({bool reset = false}) async {
    if (reset) {
      _replies.clear();
      _page = 0;
      _hasMore = true;
      _error = null;
    }
    if (_loading || !_hasMore) return;
    setState(() => _loading = true);
    try {
      final page = await ref.read(titleCommentsRepositoryProvider).replies(_comment.id, page: _page + 1);
      if (!mounted) return;
      setState(() {
        final known = {for (final c in _replies) c.id};
        _replies.addAll(page.comments.where((c) => !known.contains(c.id)));
        _page = page.page;
        _hasMore = page.hasMore;
      });
    } catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _reply() async {
    final reply = await openCommentComposer(context, target: _comment.target, parent: _comment);
    if (reply == null || !mounted) return;
    setState(() {
      // Mine first, right under what it answers.
      _replies.insert(0, reply);
      _comment = _comment.copyWith(repliesCount: _comment.repliesCount + 1);
    });
    if (_comment.reviewId == null) ref.invalidate(titleSocialProvider(_comment.title));
  }

  void _left() => context.canPop() ? context.pop() : context.go(titlePath(_comment.title.type, _comment.title.id));

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final title = _comment.title;
    return NetworkPage(
      title: 'Commentaire',
      controller: _scroll,
      // Every comment and review of its title, and its page (developer's request, 09/12/2026).
      actions: [
        VxHeaderAction(
          icon: Icons.forum_outlined,
          label: 'Commentaires et avis',
          onPressed: () => context.push(TitleCommentsScreen.location(title.type, title.id)),
        ),
        VxHeaderAction(
          icon: Icons.movie_outlined,
          label: 'Voir la fiche',
          onPressed: () => context.push(titlePath(title.type, title.id)),
        ),
      ],
      onRefresh: () async {
        ref.invalidate(titleCommentThreadProvider(_comment.id));
        await _load(reset: true);
      },
      bottom: canWriteComments(ref) ? _ReplyBar(name: _comment.authorName, onPressed: _reply) : null,
      children: [
        // No title's name nor « Sur … » line at the top (developer's request, 07/12/2026).
        // What it answers, the first one first, joined by a line.
        for (final ancestor in _ancestors) ...[
          CommentPost(
            key: ValueKey(ancestor.id),
            comment: ancestor,
            compact: true,
            onRemoved: (_) => setState(() => _ancestors.removeWhere((c) => c.id == ancestor.id)),
          ),
          _ThreadLine(height: layout.space(VxSpace.xs)),
        ],
        CommentPost(
          comment: _comment,
          highlighted: true,
          openOnPress: false,
          onReply: canWriteComments(ref) ? _reply : null,
          onChanged: (comment) => setState(() => _comment = comment),
          onRemoved: (_) => _left(),
        ),
        // The replies right under it, no « 1 réponse » heading (developer's request, 07/12/2026).
        const Divider(height: 1, thickness: 1, color: VxColors.line),
        if (_replies.isEmpty && !_loading && _error != null)
          ErrorPanel(error: _error!, onRetry: () => _load(reset: true)),
        for (final (i, reply) in _replies.indexed) ...[
          if (i > 0) const Divider(height: 1, thickness: 1, color: VxColors.line),
          CommentPost(
            key: ValueKey(reply.id),
            comment: reply,
            onChanged: (comment) {
              final at = _replies.indexWhere((c) => c.id == comment.id);
              if (at >= 0) setState(() => _replies[at] = comment);
            },
            onRemoved: (removal) => setState(() {
              if (removal == CommentRemoval.blocked) {
                _replies.removeWhere((c) => c.author.id == reply.author.id);
              } else {
                _replies.removeWhere((c) => c.id == reply.id);
              }
              if (removal == CommentRemoval.deleted) {
                _comment = _comment.copyWith(repliesCount: _atLeastZero(_comment.repliesCount - 1));
              }
            }),
          ),
        ],
        if (_loading) const NetworkLoading(),
      ],
    );
  }
}

/// Under a thread: « Répondre à Max… », which opens the page to write the reply.
class _ReplyBar extends StatelessWidget {
  const _ReplyBar({required this.name, required this.onPressed});

  final String name;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final radius = layout.size(22, tv: 34);
    return Material(
      color: VxColors.background,
      child: SafeArea(
        top: false,
        child: Container(
          decoration: const BoxDecoration(border: Border(top: BorderSide(color: VxColors.line))),
          padding: EdgeInsets.fromLTRB(layout.gutter, layout.space(VxSpace.xs), layout.gutter, layout.space(VxSpace.xs)),
          child: VxFocusable(
            borderRadius: radius,
            semanticLabel: 'Répondre à $name',
            onPressed: onPressed,
            child: Container(
              padding: EdgeInsets.symmetric(horizontal: layout.space(VxSpace.m), vertical: layout.space(VxSpace.s)),
              decoration: BoxDecoration(color: VxColors.field, borderRadius: BorderRadius.circular(radius)),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Répondre à $name…',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: VxText.body(layout.bodySize, color: VxColors.textMuted),
                    ),
                  ),
                  Icon(Icons.edit_outlined, size: layout.size(18, tv: 28), color: VxColors.textMuted),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The line that joins a comment to the one answering it, under the avatars.
class _ThreadLine extends StatelessWidget {
  const _ThreadLine({required this.height});

  final double height;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    return Padding(
      padding: EdgeInsets.only(left: layout.size(16, tv: 24) - 1),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(width: 2, height: height, color: VxColors.lineStrong),
      ),
    );
  }
}

/// Why a comment left the list: deleted, hidden for me (« Masquer le commentaire »), or its
/// author blocked (all their comments go).
enum CommentRemoval { deleted, hidden, blocked }

/// A comment as in Bingers: its author and when, « … », the text (behind « Contient des
/// spoilers · Afficher » with spoilers, the photo too), « Traduit depuis l’anglais · Afficher
/// l’original » when it was translated, the photo or the GIF, then the heart and its J'aime, the
/// replies and « Partager » (the link, to a friend, the card as an image). A press opens its thread.
class CommentPost extends ConsumerStatefulWidget {
  const CommentPost({
    super.key,
    required this.comment,
    this.onChanged,
    this.onRemoved,
    this.onReply,
    this.highlighted = false,
    this.compact = false,
    this.openOnPress = true,
  });

  final TitleComment comment;

  /// Liked or no longer liked: the comment with its new J'aime.
  final ValueChanged<TitleComment>? onChanged;
  final ValueChanged<CommentRemoval>? onRemoved;

  /// The bubble writes a reply (the comment of its thread); otherwise it opens the thread.
  final VoidCallback? onReply;

  /// The comment of its thread: larger text.
  final bool highlighted;

  /// Above the comment of a thread: what it answers (no actions).
  final bool compact;

  /// A press opens its thread (not on its own thread).
  final bool openOnPress;

  @override
  ConsumerState<CommentPost> createState() => _CommentPostState();
}

class _CommentPostState extends ConsumerState<CommentPost> {
  /// The spoilers shown.
  bool _revealed = false;

  /// The text as written, instead of its translation.
  bool _original = false;

  TitleComment get _c => widget.comment;

  bool get _covered => _c.spoilers && !_c.isMine && !_revealed;

  void _open() => context.push(CommentThreadScreen.location(_c.id));

  Future<void> _like() async {
    if (!socialAvailable(ref.read(sessionProvider))) {
      showVxSnack(context, 'Choisissez un pseudo pour aimer un commentaire.', icon: Icons.favorite_border_rounded);
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    final comment = _c;
    final liked = !comment.liked;
    // Shown at once, put back when it fails.
    widget.onChanged?.call(
      comment.copyWith(liked: liked, likesCount: _atLeastZero(comment.likesCount + (liked ? 1 : -1))),
    );
    try {
      final result = await ref.read(titleCommentsRepositoryProvider).like(comment.id, liked: liked);
      widget.onChanged?.call(comment.copyWith(liked: result.liked, likesCount: result.likesCount));
    } on ApiException catch (e) {
      widget.onChanged?.call(comment);
      showVxSnackOn(messenger, e.message, icon: Icons.error_outline_rounded);
    }
  }

  /// « … »: as in Bingers, the actions alone.
  Future<void> _menu() => showActionSheet(
    context,
    actions: [
      if (_c.isMine && canWriteComments(ref))
        sheetAction(Icons.edit_outlined, _c.rating != null ? 'Modifier mon avis' : 'Modifier le commentaire', _edit),
      if (_c.canDelete)
        sheetAction(Icons.delete_outline_rounded, 'Supprimer le commentaire', _delete, danger: true),
      if (!_c.isMine) ...[
        sheetAction(Icons.visibility_off_outlined, 'Masquer le commentaire', _hide),
        sheetAction(Icons.flag_outlined, 'Signaler', () => report(context, ref, ReportSubject.titleComment, _c.id)),
        sheetAction(Icons.block_rounded, 'Bloquer l’utilisateur', _block, danger: true),
      ],
    ],
  );

  /// « Modifier »: the page to write, with my comment (a review: its stars too).
  Future<void> _edit() async {
    final comment = _c;
    final updated = await openCommentComposer(
      context,
      target: comment.target,
      editing: comment,
      review: comment.rating != null && comment.parentId == null && comment.reviewId == null,
    );
    if (updated == null || !mounted) return;
    widget.onChanged?.call(updated);
    showVxSnack(context, comment.rating != null ? 'Avis modifié' : 'Commentaire modifié', icon: Icons.check_circle_outline_rounded);
  }

  Future<void> _hide() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(titleCommentsRepositoryProvider).hide(_c.id);
      widget.onRemoved?.call(CommentRemoval.hidden);
      showVxSnackOn(messenger, 'Commentaire masqué', icon: Icons.visibility_off_outlined);
    } on ApiException catch (e) {
      showVxSnackOn(messenger, e.message, icon: Icons.error_outline_rounded);
    }
  }

  Future<void> _block() async {
    if (await blockMember(context, ref, _c.author)) widget.onRemoved?.call(CommentRemoval.blocked);
  }

  Future<void> _delete() async {
    final messenger = ScaffoldMessenger.of(context);
    final comment = _c;
    final ok = await showVxConfirm(
      context,
      title: 'Supprimer ce commentaire ?',
      message: comment.repliesCount > 0 ? 'Ses réponses seront supprimées avec lui.' : null,
      confirm: 'Supprimer',
      danger: true,
    );
    if (!ok) return;
    try {
      await ref.read(titleCommentsRepositoryProvider).delete(comment.id);
      if (comment.reviewId == null) ref.invalidate(titleSocialProvider(comment.title));
      widget.onRemoved?.call(CommentRemoval.deleted);
      showVxSnackOn(messenger, 'Commentaire supprimé', icon: Icons.delete_outline_rounded);
    } on ApiException catch (e) {
      showVxSnackOn(messenger, e.message, icon: Icons.error_outline_rounded);
    }
  }

  /// « Partager », as in Bingers: the link, to a friend (« Écrire »), the card as an image.
  Future<void> _share() {
    final comment = _c;
    return showActionSheet(
      context,
      actions: [
        if (comment.shareUrl != null)
          sheetAction(
            Icons.link_rounded,
            'Partager le lien',
            () => shareLink(
              ref,
              context,
              url: comment.shareUrl!,
              message: 'Un commentaire sur ${comment.titleName ?? 'Vixeo'}',
            ),
          ),
        if (canRecommend(ref))
          sheetAction(
            Icons.send_outlined,
            'Envoyer à un ami',
            () => recommendToFriend(context, (
              type: 'comment',
              id: '${comment.id}',
              label: 'le commentaire de ${comment.authorName}',
            )),
          ),
        if (canShareImages)
          sheetAction(Icons.image_outlined, 'Partager la carte', () => openStory(context, StoryContent.comment(comment))),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final c = _c;
    final avatar = layout.size(widget.compact ? 32 : 40, tv: 60);
    final when = c.createdAt == null ? null : timeAgo(c.createdAt!, DateTime.now());
    final translated = c.isTranslated && !_original;
    final text = (translated ? c.translation! : c.body).trim();
    final radius = layout.size(VxRadius.button, tv: VxRadius.buttonTv);
    final textStyle = VxText.body(
      widget.highlighted ? layout.size(18, tv: 28) : layout.size(16, tv: 26),
      color: VxColors.text,
      height: 1.4,
    );
    final likes = c.likesCount;

    // « @lea » in green, a press opens her page (mentions, developer's request, 02/12/2026).
    Widget body = MentionText(
      text,
      maxLines: widget.compact ? 4 : null,
      style: textStyle,
      onMention: (username) => context.push(AccountTile.location(username)),
    );
    if (widget.openOnPress) {
      body = VxFocusable(
        borderRadius: radius,
        semanticLabel: '${c.authorName} : $text. Ouvrir la conversation',
        onPressed: _open,
        onLongPress: _menu,
        child: SizedBox(width: double.infinity, child: body),
      );
    }

    return Padding(
      padding: EdgeInsets.symmetric(vertical: layout.space(widget.compact ? VxSpace.s : VxSpace.m)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: VxFocusable(
                    borderRadius: radius,
                    semanticLabel: '${c.authorName}, @${c.author.username}${when == null ? '' : ', $when'}',
                    onPressed: () => context.push(AccountTile.location(c.author.username)),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AvatarTile(
                          avatarId: c.author.avatar,
                          photoUrl: c.author.photoUrl,
                          initial: ProfileHeader.initialOf(c.author.name),
                          size: avatar,
                          radius: avatar / 2,
                        ),
                        SizedBox(width: layout.space(VxSpace.s)),
                        Flexible(
                          child: Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text: c.authorName,
                                  style: VxText.body(layout.bodySize, weight: FontWeight.w600, color: VxColors.textSecondary),
                                ),
                                if (when != null)
                                  TextSpan(
                                    text: '  ·  $when',
                                    style: VxText.body(layout.bodySize, color: VxColors.textMuted),
                                  ),
                              ],
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              MoreButton(label: 'Options du commentaire', onPressed: _menu),
            ],
          ),
          SizedBox(height: layout.space(VxSpace.xs)),
          // Its author's rating (« Commentaires et avis »).
          if (c.rating case final rating?) ...[
            Semantics(
              label: 'Note : ${formatReviewScore(rating)} sur 5',
              child: ExcludeSemantics(child: StarRow(value: rating, size: layout.size(16, tv: 24))),
            ),
            SizedBox(height: layout.space(VxSpace.xs)),
          ],
          if (_covered)
            _SpoilerCover(onReveal: () => setState(() => _revealed = true))
          else ...[
            if (text.isNotEmpty) body,
            if (c.isTranslated)
              Padding(
                padding: EdgeInsets.only(top: layout.space(VxSpace.xxs)),
                child: _TranslationLine(
                  language: c.language,
                  original: _original,
                  onToggle: () => setState(() => _original = !_original),
                ),
              ),
            if (c.attachment != null)
              Padding(
                padding: EdgeInsets.only(top: layout.space(VxSpace.s)),
                child: CommentMedia(
                  attachment: c.attachment!,
                  maxHeight: widget.compact ? layout.size(160, tv: 240) : null,
                  onPressed: widget.openOnPress ? _open : () => openCommentMedia(context, c.attachment!),
                ),
              ),
          ],
          if (!widget.compact) ...[
            SizedBox(height: layout.space(VxSpace.xs)),
            Row(
              children: [
                CountAction(
                  icon: c.liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                  count: likes,
                  showZero: true,
                  color: c.liked ? VxColors.accent : null,
                  label: [c.liked ? 'Je n’aime plus' : 'J’aime', '$likes J’aime'].join(', '),
                  onPressed: _like,
                ),
                SizedBox(width: layout.space(VxSpace.s)),
                // The number of replies and of views, as on Twitter (developer's request, 09/12/2026).
                CountAction(
                  icon: Icons.mode_comment_outlined,
                  count: c.repliesCount,
                  showZero: true,
                  label: ['Répondre', '${c.repliesCount} réponse${c.repliesCount > 1 ? 's' : ''}'].join(', '),
                  onPressed: widget.onReply ?? (widget.openOnPress ? _open : null),
                ),
                SizedBox(width: layout.space(VxSpace.s)),
                CountAction(
                  icon: Icons.bar_chart_rounded,
                  count: c.viewsCount,
                  showZero: true,
                  label: '${c.viewsCount} vue${c.viewsCount > 1 ? 's' : ''}',
                ),
                if (canShareLinks) ...[
                  SizedBox(width: layout.space(VxSpace.s)),
                  CountAction(icon: Icons.share_outlined, count: 0, label: 'Partager', onPressed: _share),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// A comment's text with its mentions (« @lea ») in green; a press on one calls [onMention] with
/// the username (the comment's own press stays for the rest of the text).
class MentionText extends StatefulWidget {
  const MentionText(this.text, {super.key, required this.style, required this.onMention, this.maxLines});

  final String text;
  final TextStyle style;
  final ValueChanged<String> onMention;
  final int? maxLines;

  /// « @lea », not in an address (« lea@mail.fr »).
  static final pattern = RegExp(r'(?<![A-Za-z0-9_@.])@([A-Za-z0-9_]{3,30})(?![A-Za-z0-9_])');

  @override
  State<MentionText> createState() => _MentionTextState();
}

class _MentionTextState extends State<MentionText> {
  final _recognizers = <TapGestureRecognizer>[];

  @override
  void dispose() {
    _clear();
    super.dispose();
  }

  void _clear() {
    for (final recognizer in _recognizers) {
      recognizer.dispose();
    }
    _recognizers.clear();
  }

  @override
  Widget build(BuildContext context) {
    _clear();
    final text = widget.text;
    final spans = <InlineSpan>[];
    var at = 0;
    for (final match in MentionText.pattern.allMatches(text)) {
      if (match.start > at) spans.add(TextSpan(text: text.substring(at, match.start)));
      final username = match.group(1)!;
      final recognizer = TapGestureRecognizer()..onTap = () => widget.onMention(username);
      _recognizers.add(recognizer);
      spans.add(
        TextSpan(
          text: match.group(0),
          style: widget.style.copyWith(color: VxColors.accent, fontWeight: FontWeight.w600),
          recognizer: recognizer,
        ),
      );
      at = match.end;
    }
    if (at < text.length) spans.add(TextSpan(text: text.substring(at)));
    return Text.rich(
      TextSpan(style: widget.style, children: spans),
      maxLines: widget.maxLines,
      overflow: widget.maxLines == null ? null : TextOverflow.ellipsis,
    );
  }
}

/// « Contient des spoilers · Afficher »: the text and the photo hidden until the reader asks.
class _SpoilerCover extends StatelessWidget {
  const _SpoilerCover({required this.onReveal});

  final VoidCallback onReveal;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final radius = layout.size(VxRadius.button, tv: VxRadius.buttonTv);
    return VxFocusable(
      borderRadius: radius,
      semanticLabel: 'Contient des spoilers. Afficher',
      onPressed: onReveal,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: layout.space(VxSpace.s), vertical: layout.space(VxSpace.xs)),
        decoration: BoxDecoration(
          color: VxColors.text.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(radius),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.visibility_off_outlined, size: layout.size(18, tv: 28), color: VxColors.textSecondary),
            SizedBox(width: layout.space(VxSpace.xs)),
            Flexible(
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: 'Contient des spoilers · ',
                      style: VxText.body(layout.captionSize, color: VxColors.textSecondary),
                    ),
                    TextSpan(
                      text: 'Afficher',
                      style: VxText.body(layout.captionSize, color: VxColors.accent, weight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// « Traduit depuis l’anglais · Afficher l’original » (or « Afficher la traduction »).
class _TranslationLine extends StatelessWidget {
  const _TranslationLine({required this.language, required this.original, required this.onToggle});

  final String? language;
  final bool original;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final from = translatedFrom(language);
    final action = original ? 'Afficher la traduction' : 'Afficher l’original';
    return VxFocusable(
      borderRadius: layout.size(VxRadius.button, tv: VxRadius.buttonTv),
      semanticLabel: '$from. $action',
      onPressed: onToggle,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: layout.space(VxSpace.xxs)),
        child: Text.rich(
          TextSpan(
            children: [
              TextSpan(text: '$from · ', style: VxText.body(layout.captionSize, color: VxColors.textMuted)),
              TextSpan(
                text: action,
                style: VxText.body(layout.captionSize, weight: FontWeight.w600, color: VxColors.textSecondary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The photo or the GIF of a comment, with rounded corners, its shape kept ([maxHeight] at most:
/// narrower then); « GIF » in a corner of a GIF.
class CommentMedia extends StatelessWidget {
  const CommentMedia({super.key, required this.attachment, this.onPressed, this.maxHeight, this.onRemove});

  final CommentAttachment attachment;
  final VoidCallback? onPressed;
  final double? maxHeight;

  /// A cross in the corner (the page to write: remove it).
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final radius = layout.size(16, tv: 24);
    final ratio = attachment.aspectRatio;
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxHeight = this.maxHeight ?? layout.size(420, tv: 640);
        final width = constraints.maxWidth.isFinite ? constraints.maxWidth : maxHeight * ratio;
        final height = math.min(width / ratio, maxHeight);
        final shownWidth = height * ratio;
        final image = ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          child: SizedBox(
            width: shownWidth,
            height: height,
            child: Stack(
              fit: StackFit.expand,
              children: [
                NetImage(url: attachment.url, seed: attachment.url.hashCode, animated: attachment.isGif),
                if (attachment.isGif)
                  Positioned(
                    left: layout.space(VxSpace.xs),
                    bottom: layout.space(VxSpace.xs),
                    child: Container(
                      padding: EdgeInsets.symmetric(horizontal: layout.space(VxSpace.xs), vertical: 2),
                      decoration: BoxDecoration(color: VxColors.scrim, borderRadius: BorderRadius.circular(6)),
                      child: Text('GIF', style: VxText.body(layout.size(11, tv: 18), weight: FontWeight.w700)),
                    ),
                  ),
              ],
            ),
          ),
        );
        return Align(
          alignment: Alignment.centerLeft,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              VxFocusable(
                borderRadius: radius,
                semanticLabel: attachment.isGif ? 'GIF' : 'Photo',
                onPressed: onPressed,
                child: image,
              ),
              if (onRemove != null)
                Positioned(
                  top: layout.space(VxSpace.xs),
                  right: layout.space(VxSpace.xs),
                  child: VxFocusable(
                    borderRadius: layout.size(16, tv: 24),
                    semanticLabel: attachment.isGif ? 'Retirer le GIF' : 'Retirer la photo',
                    onPressed: onRemove,
                    child: Container(
                      width: layout.size(32, tv: 48),
                      height: layout.size(32, tv: 48),
                      decoration: const BoxDecoration(color: VxColors.scrim, shape: BoxShape.circle),
                      child: Icon(Icons.close_rounded, size: layout.size(18, tv: 28), color: VxColors.text),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// The photo or the GIF of a comment over everything, to zoom (pinch, wheel).
Future<void> openCommentMedia(BuildContext context, CommentAttachment attachment) =>
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (context) => Scaffold(
          backgroundColor: Colors.black,
          body: Stack(
            children: [
              Positioned.fill(
                child: InteractiveViewer(
                  maxScale: 5,
                  child: NetImage(
                    url: attachment.url,
                    fit: BoxFit.contain,
                    seed: attachment.url.hashCode,
                    animated: attachment.isGif,
                  ),
                ),
              ),
              SafeArea(
                child: Padding(
                  padding: EdgeInsets.all(Layout.of(context).space(VxSpace.xs)),
                  child: VxBackButton(backdrop: true, autofocus: true, onPressed: () => Navigator.of(context).pop()),
                ),
              ),
            ],
          ),
        ),
      ),
    );
