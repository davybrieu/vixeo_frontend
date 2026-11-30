import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/api_exception.dart';
import '../../core/design.dart';
import '../../core/device/layout.dart';
import '../../core/theme.dart';
import '../../core/widgets/card.dart';
import '../../core/widgets/choice.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/focusable.dart';
import '../account/info_page.dart' show uiScale;
import '../auth/session.dart';
import '../catalog/catalog_repository.dart' show TitleRef;
import '../catalog/models.dart';
import '../catalog/widgets.dart' show titlePath;
import '../notifications/inbox.dart' show socialAvailable;
import '../tmdb/rating_form.dart' show SpoilerSwitch;
import 'actions.dart';
import 'network.dart';
import 'title_comments.dart';
import 'widgets.dart';

// Comments on a movie or a TV show, as on Twitter (developer's request, 30/11/2026;
// vixeo_backend/docs/social.md): « Commentaires » of a title page (`/titre/:type/:id/commentaires`),
// then the thread of a comment (`/commentaires/:id`): what it answers, the comment, its replies and
// the field to answer. A press on a comment opens its thread; the heart is a J'aime. On a TV they
// are read (and liked) only: no field to write.

int _atLeastZero(int value) => value < 0 ? 0 : value;

/// Whether the active profile writes comments here: a member with a username, not on a TV.
bool canWriteComments(WidgetRef ref) => socialAvailable(ref.watch(sessionProvider)) && !DeviceInfo.isTv;

/// « Commentaires » of a title: the field to write one, then the comments, the most liked first
/// (« Populaires ») or the most recent (« Récents »), 20 at a time as the page scrolls.
class TitleCommentsScreen extends ConsumerStatefulWidget {
  const TitleCommentsScreen({super.key, required this.type, required this.id, this.title});

  final MediaType type;
  final int id;

  /// The title's name, under the header.
  final String? title;

  static String location(MediaType type, int id, {String? title}) => Uri(
    path: '/titre/${type.name}/$id/commentaires',
    queryParameters: {'titre': ?title},
  ).toString();

  @override
  ConsumerState<TitleCommentsScreen> createState() => _TitleCommentsScreenState();
}

class _TitleCommentsScreenState extends ConsumerState<TitleCommentsScreen> {
  final _scroll = ScrollController();
  final _comments = <TitleComment>[];
  bool _popular = true;
  int _page = 0;
  bool _hasMore = true;
  bool _loading = false;
  Object? _error;

  TitleRef get _title => (type: widget.type, id: widget.id);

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
      _comments.clear();
      _page = 0;
      _hasMore = true;
      _error = null;
    }
    if (_loading || !_hasMore) return;
    setState(() => _loading = true);
    try {
      final page = await ref
          .read(titleCommentsRepositoryProvider)
          .comments(_title, popular: _popular, page: _page + 1);
      if (!mounted) return;
      setState(() {
        final known = {for (final c in _comments) c.id};
        _comments.addAll(page.comments.where((c) => !known.contains(c.id)));
        _page = page.page;
        _hasMore = page.hasMore;
      });
    } catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _sort(bool popular) {
    if (popular == _popular) return;
    setState(() => _popular = popular);
    _load(reset: true);
  }

  Future<void> _publish(String body, bool spoilers) async {
    final comment = await ref.read(titleCommentsRepositoryProvider).add(_title, body, spoilers: spoilers);
    if (!mounted) return;
    // Mine at the top, as on Twitter.
    setState(() => _comments.insert(0, comment));
    _countChanged();
  }

  /// The title page's « Commentaires » counts them.
  void _countChanged() => ref.invalidate(titleSocialProvider(_title));

  void _replace(TitleComment comment) {
    final i = _comments.indexWhere((c) => c.id == comment.id);
    if (i >= 0) setState(() => _comments[i] = comment);
  }

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final canWrite = canWriteComments(ref);
    return NetworkPage(
      title: 'Commentaires',
      controller: _scroll,
      onRefresh: () => _load(reset: true),
      children: [
        if (widget.title != null) ...[
          Text(
            widget.title!,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: VxText.body(layout.bodySize, color: VxColors.textSecondary),
          ),
          SizedBox(height: layout.space(VxSpace.s)),
        ],
        if (canWrite) ...[
          CommentComposer(hint: 'Qu’en avez-vous pensé ?', onSend: _publish),
          SizedBox(height: layout.space(VxSpace.m)),
        ] else if (DeviceInfo.isTv) ...[
          Text(
            'Commentez depuis l’appli Vixeo de votre téléphone.',
            style: VxText.body(layout.captionSize, color: VxColors.textMuted),
          ),
          SizedBox(height: layout.space(VxSpace.s)),
        ],
        Wrap(
          spacing: layout.space(VxSpace.xs),
          children: [
            VxButton(
              label: 'Populaires',
              kind: _popular ? VxButtonKind.primary : VxButtonKind.outline,
              dense: true,
              autofocus: !canWrite,
              onPressed: () => _sort(true),
            ),
            VxButton(
              label: 'Récents',
              kind: _popular ? VxButtonKind.outline : VxButtonKind.primary,
              dense: true,
              onPressed: () => _sort(false),
            ),
          ],
        ),
        SizedBox(height: layout.space(VxSpace.m)),
        if (_comments.isEmpty && !_loading)
          _error != null
              ? ErrorPanel(error: _error!, onRetry: () => _load(reset: true))
              : EmptyState(
                  icon: Icons.forum_outlined,
                  title: 'Aucun commentaire',
                  message: canWrite
                      ? 'Personne n’a encore commenté ce titre : lancez la conversation.'
                      : 'Personne n’a encore commenté ce titre.',
                ),
        for (final (i, comment) in _comments.indexed) ...[
          if (i > 0) SizedBox(height: layout.listGap),
          TitleCommentPost(
            key: ValueKey(comment.id),
            comment: comment,
            onChanged: _replace,
            onDeleted: () {
              setState(() => _comments.removeWhere((c) => c.id == comment.id));
              _countChanged();
            },
          ),
        ],
        if (_loading) const NetworkLoading(),
      ],
    );
  }
}

/// The thread of a comment (`/commentaires/:id`): its title, the comments it answers (the first
/// one first, joined by a line), the comment, then its replies (the oldest first, 20 at a time) and,
/// at the bottom, the field to answer it.
class CommentThreadScreen extends ConsumerWidget {
  const CommentThreadScreen({super.key, required this.id});

  final int id;

  static String location(int id) => '/commentaires/$id';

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

  Future<void> _reply(String body, bool spoilers) async {
    final reply = await ref
        .read(titleCommentsRepositoryProvider)
        .add(_comment.title, body, spoilers: spoilers, parentId: _comment.id);
    if (!mounted) return;
    setState(() {
      // Mine first, right under what it answers.
      _replies.insert(0, reply);
      _comment = _comment.copyWith(repliesCount: _comment.repliesCount + 1);
    });
    ref.invalidate(titleSocialProvider(_comment.title));
  }

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final thread = widget.thread;
    final name = thread.titleName;
    final author = _comment.author.name.trim().isEmpty ? '@${_comment.author.username}' : _comment.author.name;
    return NetworkPage(
      title: 'Commentaire',
      controller: _scroll,
      onRefresh: () async {
        ref.invalidate(titleCommentThreadProvider(_comment.id));
        await _load(reset: true);
      },
      bottom: canWriteComments(ref)
          ? Material(
              color: VxColors.surface,
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(layout.gutter, layout.space(VxSpace.xs), layout.gutter, layout.space(VxSpace.xs)),
                  child: CommentComposer(hint: 'Répondre à $author…', onSend: _reply, compact: true),
                ),
              ),
            )
          : null,
      children: [
        // The movie or show it is about.
        VxFocusable(
          borderRadius: layout.size(VxRadius.button, tv: VxRadius.buttonTv),
          semanticLabel: 'Sur ${name ?? 'ce titre'}. Voir la fiche',
          onPressed: () => context.push(titlePath(_comment.title.type, _comment.title.id)),
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: layout.space(VxSpace.xxs)),
            child: Row(
              children: [
                Icon(
                  _comment.title.type == MediaType.tv ? Icons.tv_rounded : Icons.movie_outlined,
                  size: layout.size(18, tv: 28),
                  color: VxColors.textSecondary,
                ),
                SizedBox(width: layout.space(VxSpace.xs)),
                Flexible(
                  child: Text(
                    name == null ? 'Voir la fiche' : 'Sur $name',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: VxText.body(layout.captionSize, weight: FontWeight.w600, color: VxColors.textSecondary),
                  ),
                ),
                Icon(Icons.chevron_right_rounded, size: layout.size(18, tv: 28), color: VxColors.textSecondary),
              ],
            ),
          ),
        ),
        SizedBox(height: layout.space(VxSpace.s)),
        // What it answers, the first one first.
        for (final ancestor in thread.ancestors) ...[
          TitleCommentPost(comment: ancestor, compact: true),
          _ThreadLine(height: layout.space(VxSpace.s)),
        ],
        TitleCommentPost(
          comment: _comment,
          highlighted: true,
          onChanged: (comment) => setState(() => _comment = comment),
          onDeleted: () => context.canPop() ? context.pop() : context.go(titlePath(_comment.title.type, _comment.title.id)),
          openOnPress: false,
        ),
        SizedBox(height: layout.space(VxSpace.m)),
        Text(
          switch (_comment.repliesCount) {
            0 => 'Aucune réponse',
            1 => '1 réponse',
            final n => '${formatCount(n)} réponses',
          },
          style: VxText.title(layout.sectionTitleSize),
        ),
        SizedBox(height: layout.titleGap),
        if (_replies.isEmpty && !_loading && _error != null)
          ErrorPanel(error: _error!, onRetry: () => _load(reset: true)),
        for (final (i, reply) in _replies.indexed) ...[
          if (i > 0) SizedBox(height: layout.listGap),
          TitleCommentPost(
            key: ValueKey(reply.id),
            comment: reply,
            onChanged: (comment) {
              final at = _replies.indexWhere((c) => c.id == comment.id);
              if (at >= 0) setState(() => _replies[at] = comment);
            },
            onDeleted: () => setState(() {
              _replies.removeWhere((c) => c.id == reply.id);
              _comment = _comment.copyWith(repliesCount: _atLeastZero(_comment.repliesCount - 1));
            }),
          ),
        ],
        if (_loading) const NetworkLoading(),
      ],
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
      padding: EdgeInsets.only(left: layout.space(VxSpace.m) + layout.size(18, tv: 28) - 1),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(width: 2, height: height, color: VxColors.lineStrong),
      ),
    );
  }
}

/// A comment on a title as the conversation shows it, like a tweet: its author and when, the text
/// (behind « Afficher » with spoilers), then « Répondre » with the number of replies and the heart
/// with the number of J'aime. A press opens its thread; « … »: delete it (mine) or report it.
class TitleCommentPost extends ConsumerWidget {
  const TitleCommentPost({
    super.key,
    required this.comment,
    this.onChanged,
    this.onDeleted,
    this.highlighted = false,
    this.compact = false,
    this.openOnPress = true,
  });

  final TitleComment comment;

  /// Liked or no longer liked: the comment with its new J'aime.
  final ValueChanged<TitleComment>? onChanged;
  final VoidCallback? onDeleted;

  /// The comment of its thread: larger text.
  final bool highlighted;

  /// Above the comment of a thread: what it answers.
  final bool compact;

  /// A press opens its thread (not on its own thread).
  final bool openOnPress;

  void _open(BuildContext context) => context.push(CommentThreadScreen.location(comment.id));

  Future<void> _like(BuildContext context, WidgetRef ref) async {
    if (!socialAvailable(ref.read(sessionProvider))) {
      showVxSnack(context, 'Connectez-vous avec un profil pour aimer un commentaire.', icon: Icons.favorite_border_rounded);
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    final liked = !comment.liked;
    // Shown at once, put back when it fails.
    onChanged?.call(comment.copyWith(liked: liked, likesCount: _atLeastZero(comment.likesCount + (liked ? 1 : -1))));
    try {
      final result = await ref.read(titleCommentsRepositoryProvider).like(comment.id, liked: liked);
      onChanged?.call(comment.copyWith(liked: result.liked, likesCount: result.likesCount));
    } on ApiException catch (e) {
      onChanged?.call(comment);
      showVxSnackOn(messenger, e.message, icon: Icons.error_outline_rounded);
    }
  }

  Future<void> _menu(BuildContext context, WidgetRef ref) => showActionSheet(
    context,
    title: comment.isMine ? 'Mon commentaire' : 'Commentaire de ${comment.author.name}',
    actions: [
      if (comment.canDelete)
        sheetAction(Icons.delete_outline_rounded, 'Supprimer le commentaire', () => _delete(context, ref), danger: true)
      else
        sheetAction(
          Icons.flag_outlined,
          'Signaler le commentaire',
          () => report(context, ref, ReportSubject.titleComment, comment.id),
          danger: true,
        ),
    ],
  );

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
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
      ref.invalidate(titleSocialProvider(comment.title));
      onDeleted?.call();
      showVxSnackOn(messenger, 'Commentaire supprimé', icon: Icons.delete_outline_rounded);
    } on ApiException catch (e) {
      showVxSnackOn(messenger, e.message, icon: Icons.error_outline_rounded);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = Layout.of(context);
    final text = Padding(
      padding: EdgeInsets.symmetric(vertical: layout.space(VxSpace.xxs)),
      child: SpoilerText(
        text: comment.body,
        spoilers: comment.spoilers && !comment.isMine,
        maxLines: compact ? 4 : null,
        style: highlighted
            ? VxText.body(layout.size(18, tv: 28), color: VxColors.text, height: 1.4)
            : VxText.body(layout.bodySize, color: VxColors.textSoft, height: 1.4),
      ),
    );
    final likes = comment.likesCount;
    final replies = comment.repliesCount;
    return VxCard(
      padding: EdgeInsets.all(layout.space(compact ? VxSpace.s : VxSpace.m)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          MemberLine(
            profile: comment.author,
            at: comment.createdAt,
            trailing: MoreButton(label: 'Options du commentaire', onPressed: () => _menu(context, ref)),
          ),
          SizedBox(height: layout.space(VxSpace.xs)),
          if (openOnPress)
            VxFocusable(
              borderRadius: layout.size(VxRadius.button, tv: VxRadius.buttonTv),
              semanticLabel: '${comment.author.name} : ${comment.spoilers && !comment.isMine ? 'contient des spoilers' : comment.body}. Ouvrir la conversation',
              onPressed: () => _open(context),
              child: SizedBox(width: double.infinity, child: text),
            )
          else
            text,
          if (!compact) ...[
            SizedBox(height: layout.space(VxSpace.xxs)),
            Row(
              children: [
                CountAction(
                  icon: Icons.mode_comment_outlined,
                  count: replies,
                  label: switch (replies) {
                    0 => 'Répondre',
                    1 => 'Répondre, 1 réponse',
                    final n => 'Répondre, $n réponses',
                  },
                  onPressed: openOnPress ? () => _open(context) : null,
                ),
                SizedBox(width: layout.space(VxSpace.s)),
                CountAction(
                  icon: comment.liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                  count: likes,
                  color: comment.liked ? VxColors.accent : null,
                  label: [
                    comment.liked ? 'Je n’aime plus' : 'J’aime',
                    if (likes > 0) '$likes J’aime',
                  ].join(', '),
                  onPressed: () => _like(context, ref),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// The field to write a comment or a reply: the text (500 characters), « Contient des spoilers »
/// and « Publier ». [onSend] publishes it; the field is emptied once it is.
class CommentComposer extends StatefulWidget {
  const CommentComposer({super.key, required this.hint, required this.onSend, this.compact = false});

  final String hint;
  final Future<void> Function(String body, bool spoilers) onSend;

  /// Under a thread: one line to start with.
  final bool compact;

  /// Characters of a comment, at most (the API's).
  static const maxLength = 500;

  @override
  State<CommentComposer> createState() => _CommentComposerState();
}

class _CommentComposerState extends State<CommentComposer> {
  final _field = TextEditingController();
  bool _spoilers = false;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _field.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _field.text.trim();
    if (text.isEmpty || _sending) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _sending = true);
    try {
      await widget.onSend(text, _spoilers);
      _field.clear();
      if (mounted) setState(() => _spoilers = false);
    } on ApiException catch (e) {
      showVxSnackOn(messenger, e.message, icon: Icons.error_outline_rounded);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final empty = _field.text.trim().isEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          controller: _field,
          minLines: widget.compact ? 1 : 2,
          maxLines: 5,
          maxLength: CommentComposer.maxLength,
          textCapitalization: TextCapitalization.sentences,
          style: VxText.body(layout.bodySize),
          decoration: InputDecoration(
            hintText: widget.hint,
            // The count only near the end.
            counterText: _field.text.length > CommentComposer.maxLength - 50
                ? '${_field.text.length}/${CommentComposer.maxLength}'
                : '',
          ),
        ),
        SizedBox(height: layout.space(VxSpace.xxs)),
        Row(
          children: [
            Expanded(
              child: SpoilerSwitch(
                value: _spoilers,
                scale: uiScale(context),
                onChanged: (value) => setState(() => _spoilers = value),
              ),
            ),
            SizedBox(width: layout.space(VxSpace.s)),
            VxButton(
              label: 'Publier',
              icon: Icons.send_rounded,
              dense: true,
              loading: _sending,
              onPressed: empty ? null : _send,
            ),
          ],
        ),
      ],
    );
  }
}
