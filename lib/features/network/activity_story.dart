import 'dart:ui' show ImageFilter;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/api_exception.dart';
import '../../core/design.dart';
import '../../core/local_store.dart';
import '../../core/device/layout.dart';
import '../../core/theme.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/focusable.dart';
import '../auth/session.dart';
import '../catalog/models.dart';
import '../catalog/widgets.dart' show titlePath;
import '../library/library.dart';
import '../messages/messages.dart' show inboxProvider, startConversation;
import '../profiles/avatars.dart';
import '../social/review_likes.dart';
import '../tmdb/rating_form.dart' show StarRow;
import 'network.dart';
import 'widgets.dart';

/// Who the stories are of: a profile and how it shows.
typedef StoryAuthor = ({String username, String name, String? avatarId, String? photoUrl, bool mine});

/// The activity of a profile as stories, like Instagram (developer's request, 10/12/2026, in place
/// of the « Activité » tab): opened by a press on its avatar. One action a page (a list created, a
/// review, a title watched or liked), the most recent first, each shown [ActivityStoryScreen.duration];
/// a press on the right (or Right) goes on, on the left (or Left) back, a long press pauses,
/// swiping down or ✕ closes. A member's: « Écrire à … » (a message with the card of the action)
/// and the heart (like the list, the review or the title).
Future<void> openActivityStory(BuildContext context, StoryAuthor author) =>
    // Over everything, the navigation bar too (developer's request, 10/12/2026).
    Navigator.of(context, rootNavigator: true).push(
  PageRouteBuilder<void>(
    opaque: true,
    fullscreenDialog: true,
    transitionDuration: const Duration(milliseconds: 250),
    reverseTransitionDuration: const Duration(milliseconds: 200),
    pageBuilder: (_, _, _) => ActivityStoryScreen(author: author),
    transitionsBuilder: (_, animation, _, child) => FadeTransition(
      opacity: animation,
      child: ScaleTransition(scale: Tween(begin: 0.94, end: 1.0).animate(animation), child: child),
    ),
  ),
);

/// The actions of a profile's stories already seen (developer's request, 10/12/2026): the ring
/// stays green while one is not, and the stories go on from the first one not seen. **Kept in the
/// account** (19/12/2026: `POST /social/stories/seen`; the API then says `story_seen` of each action
/// and `seen` of the stories, on every device); this set is what this device showed since, so the
/// ring goes out at once (also kept on the device, `vixeo.stories.seen.<viewer>.<username>`, the
/// 300 last, for when the account could not be told).
final seenStoriesProvider = AsyncNotifierProvider.family<SeenStories, Set<int>, String>(SeenStories.new);

class SeenStories extends AsyncNotifier<Set<int>> {
  SeenStories(this.username);

  final String username;

  static const _kept = 300;

  String get _key => 'vixeo.stories.seen.${ref.read(sessionProvider).profile?.id ?? 0}.$username';

  @override
  Future<Set<int>> build() async {
    try {
      final raw = await ref.read(localStoreProvider).read(_key);
      return {for (final id in (raw ?? '').split(',')) ?int.tryParse(id)};
    } catch (_) {
      return <int>{};
    }
  }

  /// [id] seen: kept on the device (the most recent ones).
  Future<void> markSeen(int id) async {
    final seen = state.value ?? <int>{};
    if (seen.contains(id)) return;
    final next = {...seen, id};
    final kept = next.length > _kept ? (next.toList()..sort()).sublist(next.length - _kept).toSet() : next;
    state = AsyncData(kept);
    try {
      await ref.read(localStoreProvider).write(_key, kept.join(','));
    } catch (_) {
      // Not kept: for this launch only.
    }
    try {
      await ref.read(networkRepositoryProvider).markStoriesSeen([id]);
    } catch (_) {
      // The account isn't told this time: this device still knows.
    }
  }
}

/// How many of a profile's latest actions its stories show.
const storyCount = 20;

/// The stories of a profile, in the order they happened (developer's request, 19/12/2026: the last
/// one is the most recent, like Instagram): its [storyCount] latest actions, the oldest first.
/// [activity] is newest first (`/social/profiles/{pseudo}/activity`).
List<FeedItem> storyItems(List<FeedItem> activity) => activity.take(storyCount).toList().reversed.toList();

/// Something in [username]'s stories not seen yet on this device: the green ring of its avatar.
final hasUnseenStoriesProvider = Provider.autoDispose.family<bool, String>((ref, username) {
  final items = storyItems(ref.watch(activityProvider(username)).value?.items ?? const <FeedItem>[]);
  if (items.isEmpty) return false;
  final seen = ref.watch(seenStoriesProvider(username)).value;
  if (seen == null) return false;
  return items.any((item) => !item.storySeen && !seen.contains(item.activityId));
});

class ActivityStoryScreen extends ConsumerStatefulWidget {
  const ActivityStoryScreen({super.key, required this.author});

  final StoryAuthor author;

  /// How long a page stays before the next one.
  static const duration = Duration(seconds: 6);

  @override
  ConsumerState<ActivityStoryScreen> createState() => _ActivityStoryScreenState();
}

class _ActivityStoryScreenState extends ConsumerState<ActivityStoryScreen> with SingleTickerProviderStateMixin {
  late final _progress = AnimationController(vsync: this, duration: ActivityStoryScreen.duration)
    ..addStatusListener((status) {
      if (status == AnimationStatus.completed) _next();
    });
  final _reply = TextEditingController();
  final _replyFocus = FocusNode();
  int _index = 0;
  bool _sending = false;

  /// Where the stories start is chosen once, when the activity and what was seen are known.
  bool _started = false;

  /// What the heart says, by page (the state of the list, the review or the title before).
  final _liked = <int, bool>{};

  List<FeedItem> get _items => storyItems(ref.read(activityProvider(widget.author.username)).value?.items ?? const []);

  @override
  void initState() {
    super.initState();
    // Typing an answer holds the page.
    _replyFocus.addListener(() => _replyFocus.hasFocus ? _progress.stop() : _resume());
  }

  @override
  void dispose() {
    _progress.dispose();
    _reply.dispose();
    _replyFocus.dispose();
    super.dispose();
  }

  void _resume() {
    if (!mounted || _replyFocus.hasFocus || _items.isEmpty) return;
    _progress.forward();
  }

  void _markSeen(int index) {
    if (index < _items.length) {
      ref.read(seenStoriesProvider(widget.author.username).notifier).markSeen(_items[index].activityId);
    }
  }

  void _show(int index) {
    setState(() => _index = index);
    _markSeen(index);
    _progress
      ..reset()
      ..forward();
  }

  void _next() {
    if (_index + 1 < _items.length) {
      _show(_index + 1);
    } else {
      Navigator.of(context).maybePop();
    }
  }

  void _previous() => _index > 0 ? _show(_index - 1) : _show(0);

  /// Leaves the stories for what the page is about (they are over the navigation, on the root
  /// navigator: the page opens where the app's pages are).
  Future<void> _open(String location) async {
    _progress.stop();
    final router = GoRouter.of(context);
    Navigator.of(context).pop();
    router.push(location);
  }

  ShareTarget _target(FeedItem item) => switch (item) {
    FeedReview(:final review) => (type: 'review', id: '${review.id}', label: 'l’avis sur ${review.item.title}'),
    FeedList(:final list) => (type: 'list', id: '${list.id}', label: 'la liste « ${list.title} »'),
    FeedTitle(:final title) => (type: 'title', id: title.syncId, label: title.title),
  };

  bool _isLiked(FeedItem item) =>
      _liked[_index] ??
      switch (item) {
        FeedList(:final list) => list.liked,
        FeedReview(:final review) => ref.read(reviewLikesProvider.notifier).of(review.item).liked,
        FeedTitle(:final title) =>
          ref.read(libraryProvider).value?.liked.any((i) => i.itemId == title.syncId) ?? false,
      };

  Future<void> _like(FeedItem item) async {
    final liked = !_isLiked(item);
    final index = _index;
    setState(() => _liked[index] = liked);
    try {
      switch (item) {
        case FeedList(:final list):
          await ref.read(networkRepositoryProvider).likeList(list.id, liked: liked);
        case FeedReview(:final review):
          await ref.read(reviewLikesProvider.notifier).toggle(review.item);
        case FeedTitle(:final title):
          await ref.read(libraryProvider.notifier).setLiked(title, liked);
      }
    } catch (_) {
      if (mounted) setState(() => _liked[index] = !liked);
    }
  }

  /// « Écrire à … »: the conversation with the member, the card of the page and the text.
  Future<void> _send(FeedItem item) async {
    final text = _reply.text.trim();
    if (text.isEmpty || _sending) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _sending = true);
    try {
      final id = await startConversation(ref, widget.author.username);
      await ref.read(networkRepositoryProvider).share(id, _target(item), body: text);
      ref.invalidate(inboxProvider);
      _reply.clear();
      _replyFocus.unfocus();
      showVxSnackOn(messenger, 'Envoyé à ${widget.author.name}', icon: Icons.send_rounded);
    } on ApiException catch (e) {
      showVxSnackOn(messenger, e.message, icon: Icons.error_outline_rounded);
    } catch (_) {
      showVxSnackOn(messenger, 'Impossible d’envoyer le message.', icon: Icons.error_outline_rounded);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    if (event is! KeyDownEvent || _replyFocus.hasFocus) return KeyEventResult.ignored;
    if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
      _next();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
      _previous();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final activity = ref.watch(activityProvider(widget.author.username));
    final seen = ref.watch(seenStoriesProvider(widget.author.username));
    final items = storyItems(activity.value?.items ?? const <FeedItem>[]);
    // Started once the first page and what was seen are there: where one stopped, the oldest
    // action not seen yet (developer's request, 19/12/2026); from the start when everything was.
    if (!_started && items.isNotEmpty && seen.hasValue) {
      _started = true;
      final first = items.indexWhere((item) => !item.storySeen && !seen.value!.contains(item.activityId));
      _index = first < 0 ? 0 : first;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _markSeen(_index);
        _resume();
      });
    }
    final item = _index < items.length ? items[_index] : null;
    // The bars and the header near the edges (✕ at the far right), the page further in.
    final side = layout.space(VxSpace.s);
    final inner = layout.space(VxSpace.l) - side;

    return Scaffold(
      backgroundColor: Colors.black,
      body: Focus(
        autofocus: true,
        onKeyEvent: _onKey,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (details) {
            if (_replyFocus.hasFocus) return _replyFocus.unfocus();
            final width = MediaQuery.sizeOf(context).width;
            details.globalPosition.dx < width / 3 ? _previous() : _next();
          },
          onLongPressStart: (_) => _progress.stop(),
          onLongPressEnd: (_) => _resume(),
          onVerticalDragEnd: (details) {
            if ((details.primaryVelocity ?? 0) > 300) Navigator.of(context).maybePop();
          },
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (item != null) _Backdrop(url: _imageOf(item)),
              SafeArea(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(side, layout.space(VxSpace.xs), side, layout.space(VxSpace.s)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _Bars(count: items.length, index: _index, progress: _progress),
                      SizedBox(height: layout.space(VxSpace.s)),
                      // The avatar, the name and the date, ✕ on the same line at the far right
                      // (developer's request, 10/12/2026).
                      _Header(author: widget.author, at: item?.createdAt),
                      Expanded(
                        child: Padding(
                          padding: EdgeInsets.symmetric(horizontal: inner),
                        child: switch (activity) {
                          _ when item != null => _Page(
                            key: ValueKey(item.activityId),
                            item: item,
                            mine: widget.author.mine,
                            onOpen: _open,
                          ),
                          AsyncValue(hasError: true) => const _Message('Impossible de charger l’activité.'),
                          AsyncValue(hasValue: true) => _Message(
                            widget.author.mine
                                ? 'Vos avis, vos listes, les titres que vous voyez et ceux que vous aimez apparaîtront ici.'
                                : 'Aucune activité pour l’instant.',
                          ),
                          _ => const Center(child: CircularProgressIndicator()),
                        },
                        ),
                      ),
                      if (item != null && !widget.author.mine && !DeviceInfo.isTv)
                        _ReplyBar(
                          controller: _reply,
                          focusNode: _replyFocus,
                          hint: 'Écrire à ${widget.author.name}',
                          sending: _sending,
                          liked: _isLiked(item),
                          onSend: () => _send(item),
                          onLike: () => _like(item),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The picture behind a page and in it: a review's or a title's backdrop, else its poster; a
/// list's first cover.
String? _imageOf(FeedItem item) => switch (item) {
  FeedReview(:final review) => review.item.backdropUrl ?? review.item.posterUrl,
  FeedList(:final list) => list.cover.firstOrNull,
  FeedTitle(:final title) => title.backdropUrl ?? title.posterUrl,
};

/// One bar a page at the top: full before, filling for the one shown, empty after.
class _Bars extends StatelessWidget {
  const _Bars({required this.count, required this.index, required this.progress});

  final int count;
  final int index;
  final Animation<double> progress;

  @override
  Widget build(BuildContext context) {
    final gap = Layout.of(context).space(VxSpace.xxs);
    return SizedBox(
      height: 3,
      child: AnimatedBuilder(
        animation: progress,
        builder: (_, _) => Row(
          children: [
            for (var i = 0; i < count.clamp(1, 1 << 20); i++) ...[
              if (i > 0) SizedBox(width: gap),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: LinearProgressIndicator(
                    value: i < index ? 1.0 : (i == index ? progress.value : 0.0),
                    minHeight: 3,
                    backgroundColor: Colors.white.withValues(alpha: 0.3),
                    valueColor: const AlwaysStoppedAnimation(Colors.white),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// The avatar, the name and the date of the page; ✕ on the right.
class _Header extends StatelessWidget {
  const _Header({required this.author, this.at});

  final StoryAuthor author;
  final DateTime? at;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final size = layout.size(40, tv: 60);
    return Row(
      children: [
        AvatarTile(
          avatarId: author.avatarId,
          photoUrl: author.photoUrl,
          initial: author.name.isEmpty ? '?' : String.fromCharCode(author.name.runes.first).toUpperCase(),
          size: size,
          radius: size / 2,
        ),
        SizedBox(width: layout.space(VxSpace.s)),
        // The name and the date take the room left: ✕ at the very right (developer's request,
        // 10/12/2026).
        Expanded(
          child: Row(
            children: [
              Flexible(
                child: Text(
                  author.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: VxText.body(layout.bodySize, weight: FontWeight.w700),
                ),
              ),
              if (at != null) ...[
                SizedBox(width: layout.space(VxSpace.s)),
                Text(
                  formatShortDate(at!.toLocal()),
                  style: VxText.body(layout.bodySize, color: VxColors.textSecondary),
                ),
              ],
            ],
          ),
        ),
        const _CloseButton(),
      ],
    );
  }
}

/// ✕: closes the stories. A white cross alone, without background nor circle, its glyph against
/// the right edge (developer's request, 10/12/2026).
class _CloseButton extends StatelessWidget {
  const _CloseButton();

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final size = layout.size(40, tv: 56);
    return VxFocusable(
      borderRadius: size / 2,
      semanticLabel: 'Fermer',
      onPressed: () => Navigator.of(context).maybePop(),
      child: SizedBox(
        width: size,
        height: size,
        child: Align(
          alignment: Alignment.centerRight,
          child: Icon(Icons.close_rounded, size: layout.size(28, tv: 40), color: Colors.white),
        ),
      ),
    );
  }
}

/// The page's picture, blurred and darkened, behind everything.
class _Backdrop extends StatelessWidget {
  const _Backdrop({required this.url});

  final String? url;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        if (url != null)
          ImageFiltered(
            imageFilter: ImageFilter.blur(sigmaX: 40, sigmaY: 40, tileMode: TileMode.clamp),
            child: NetImage(url: url, plain: true),
          ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.black.withValues(alpha: 0.45),
                Colors.black.withValues(alpha: 0.7),
                Colors.black.withValues(alpha: 0.92),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// What a page says: « A CRÉÉ UNE LISTE », its name, its picture, a line and the button that opens it.
class _Page extends StatelessWidget {
  const _Page({super.key, required this.item, required this.mine, required this.onOpen});

  final FeedItem item;
  final bool mine;
  final Future<void> Function(String location) onOpen;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final (String kicker, String title, String button, String location) = switch (item) {
      FeedList(:final list) => (
        mine ? 'Vous avez créé une liste' : 'A créé une liste',
        list.title,
        'Ouvrir la liste',
        listLocation(list.id),
      ),
      FeedReview(:final review) => (
        mine ? 'Vous avez donné votre avis' : 'A donné son avis',
        review.item.episodeNumber == null
            ? review.item.title
            : '${review.item.title} · S${review.item.seasonNumber} É${review.item.episodeNumber}',
        'Voir l’avis',
        reviewLocation(review.id),
      ),
      FeedWatched(:final title, :final episodesCount, :final rewatch) => (
        switch ((mine, episodesCount > 1, rewatch)) {
          (true, true, _) => 'Vous avez vu $episodesCount épisodes de',
          (false, true, _) => 'A vu $episodesCount épisodes de',
          (true, false, true) => 'Vous avez revu',
          (true, false, false) => 'Vous avez vu',
          (false, false, true) => 'A revu',
          (false, false, false) => 'A vu',
        },
        title.title,
        'Voir la fiche',
        titlePath(title.type, title.id),
      ),
      FeedLiked(:final title) => (
        mine ? 'Vous aimez' : 'Aime',
        title.title,
        'Voir la fiche',
        titlePath(title.type, title.id),
      ),
    };
    final line = switch (item) {
      FeedList(:final list) => (list.description?.trim().isNotEmpty ?? false)
          ? list.description!.trim()
          : '${list.itemsCount} titre${list.itemsCount > 1 ? 's' : ''}',
      FeedReview(:final review) => review.item.comment?.trim() ?? '',
      FeedTitle(:final title) => title.released ?? '',
    };
    final width = MediaQuery.sizeOf(context).width;

    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.symmetric(vertical: layout.space(VxSpace.l)),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: layout.size(520, tv: 900)),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                kicker.toUpperCase(),
                textAlign: TextAlign.center,
                style: VxText.body(
                  layout.size(15, tv: 24),
                  weight: FontWeight.w700,
                  color: VxColors.textSoft,
                ).copyWith(letterSpacing: 2.5),
              ),
              SizedBox(height: layout.space(VxSpace.xs)),
              Text(
                title,
                textAlign: TextAlign.center,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: VxText.title(layout.size(32, tv: 56)),
              ),
              SizedBox(height: layout.space(VxSpace.l)),
              _Picture(item: item, height: (width * 0.5).clamp(160.0, layout.size(280, tv: 460))),
              if (item case FeedReview(:final review)) ...[
                SizedBox(height: layout.space(VxSpace.m)),
                Center(child: StarRow(value: review.item.value, size: layout.size(24, tv: 36))),
              ],
              if (line.isNotEmpty) ...[
                SizedBox(height: layout.space(VxSpace.m)),
                switch (item) {
                  // A review with spoilers: blurred, a press shows it.
                  FeedReview(:final review) => SpoilerBlur(
                    covered: review.spoilers && !review.isMine,
                    child: Text(
                      line,
                      textAlign: TextAlign.center,
                      maxLines: 6,
                      overflow: TextOverflow.ellipsis,
                      style: VxText.body(layout.size(17, tv: 28), color: VxColors.textSoft, height: 1.4),
                    ),
                  ),
                  _ => Text(
                    line,
                    textAlign: TextAlign.center,
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                    style: VxText.body(layout.size(17, tv: 28), color: VxColors.textSoft, height: 1.4),
                  ),
                },
              ],
              SizedBox(height: layout.space(VxSpace.xl)),
              VxFocusable(
                autofocus: true,
                borderRadius: 999,
                semanticLabel: button,
                onPressed: () => onOpen(location),
                child: Container(
                  height: layout.size(56, tv: 80),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999)),
                  child: Text(
                    button,
                    style: VxText.body(layout.size(18, tv: 28), weight: FontWeight.w700, color: Colors.black),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A list: up to 3 of its covers side by side, cut on a slant; a title or a review: its picture.
class _Picture extends StatelessWidget {
  const _Picture({required this.item, required this.height});

  final FeedItem item;
  final double height;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final radius = BorderRadius.circular(layout.size(24, tv: 36));
    final images = switch (item) {
      FeedList(:final list) => list.cover.take(3).toList(),
      _ => [?_imageOf(item)],
    };
    final seed = item.activityId;
    if (images.length < 2) {
      return ClipRRect(
        borderRadius: radius,
        child: SizedBox(
          height: height,
          child: NetImage(url: images.firstOrNull, seed: seed),
        ),
      );
    }
    return ClipRRect(
      borderRadius: radius,
      child: SizedBox(
        height: height,
        child: LayoutBuilder(
          builder: (_, constraints) {
            final w = constraints.maxWidth;
            final slant = height * 0.18;
            final part = w / images.length;
            return Stack(
              children: [
                for (final (i, url) in images.indexed)
                  Positioned.fill(
                    child: ClipPath(
                      clipper: SlantClipper(
                        left: i == 0 ? null : part * i,
                        right: i == images.length - 1 ? null : part * (i + 1),
                        slant: slant,
                        gap: 3,
                      ),
                      child: NetImage(url: url, seed: seed + i),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// A sentence in the middle (nothing to show, an error).
class _Message extends StatelessWidget {
  const _Message(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    return Center(
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: VxText.body(layout.bodySize, color: VxColors.textSoft),
      ),
    );
  }
}

/// « Écrire à … » and the heart, at the bottom of a member's stories.
class _ReplyBar extends StatelessWidget {
  const _ReplyBar({
    required this.controller,
    required this.focusNode,
    required this.hint,
    required this.sending,
    required this.liked,
    required this.onSend,
    required this.onLike,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final String hint;
  final bool sending;
  final bool liked;
  final VoidCallback onSend;
  final VoidCallback onLike;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: controller,
              focusNode: focusNode,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => onSend(),
              maxLength: 1000,
              style: VxText.body(layout.bodySize),
              decoration: InputDecoration(
                hintText: hint,
                counterText: '',
                hintStyle: VxText.body(layout.bodySize, color: VxColors.textSoft),
                contentPadding: EdgeInsets.symmetric(horizontal: layout.space(VxSpace.l), vertical: 14),
                filled: false,
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(999),
                  borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.55)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(999),
                  borderSide: const BorderSide(color: Colors.white),
                ),
                suffixIcon: ValueListenableBuilder(
                  valueListenable: controller,
                  builder: (_, value, _) => value.text.trim().isEmpty
                      ? const SizedBox.shrink()
                      : IconButton(
                          tooltip: 'Envoyer',
                          onPressed: sending ? null : onSend,
                          icon: sending
                              ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                              : const Icon(Icons.send_rounded, color: VxColors.accent),
                        ),
                ),
              ),
            ),
          ),
          SizedBox(width: layout.space(VxSpace.s)),
          VxFocusable(
            borderRadius: 999,
            semanticLabel: liked ? 'Je n’aime plus' : 'J’aime',
            onPressed: onLike,
            child: Padding(
              padding: EdgeInsets.all(layout.space(VxSpace.xs)),
              child: Icon(
                liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                size: layout.size(30, tv: 44),
                color: liked ? VxColors.accent : Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
