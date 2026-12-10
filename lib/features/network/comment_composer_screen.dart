import 'dart:async';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_exception.dart';
import '../../core/design.dart';
import '../../core/device/layout.dart';
import '../../core/theme.dart';
import '../../core/widgets/choice.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/focusable.dart';
import '../../core/widgets/page_header.dart';
import '../catalog/catalog_repository.dart' show TitleRef;
import '../profiles/avatars.dart';
import '../social/profile_view.dart' show ProfileHeader;
import '../social/social_repository.dart';
import '../tmdb/rating_form.dart' show RatingStars;
import '../tmdb/tmdb.dart' show RatingTarget, formatReviewScore, tmdbRatingsProvider;
import 'title_comments.dart';
import 'title_comments_screen.dart' show CommentMedia;

// The page to write a comment or a reply, as in Bingers (developer's request, 01/12/2026): « ✕ »
// and « Publier » at the top, the text (no card about spoilers since 02/12/2026), the photo or the
// GIF chosen, the accounts matching a « @… » being typed (a mention, 02/12/2026), and at the
// bottom the photo, « GIF » and « Contient des spoilers ». Leaving with a draft asks first:
// « Abandonner le commentaire ? ». A page, not a window (« pas de fenêtre pour saisir »).

/// Where the « @… » being typed just before [cursor] starts (a mention: not in an address), or null.
int? mentionStartAt(String text, int cursor) {
  if (cursor < 0 || cursor > text.length) return null;
  final match = RegExp(r'(?:^|[^A-Za-z0-9_@.])@([A-Za-z0-9_]{0,30})$').firstMatch(text.substring(0, cursor));
  if (match == null) return null;
  return cursor - match.group(1)!.length - 1;
}

/// The username being typed after « @ » just before [cursor] (2 letters at least), or null.
String? mentionQueryAt(String text, int cursor) {
  final start = mentionStartAt(text, cursor);
  if (start == null) return null;
  final query = text.substring(start + 1, cursor);
  return query.length >= 2 ? query : null;
}

/// Characters of a comment, at most (the API's).
const commentMaxLength = 500;

/// A photo sent with a comment, at most (the API's 8 MB).
const commentPhotoMaxBytes = 8 * 1024 * 1024;

/// Opens the page to write a comment on [target] (a reply to [parent]), or a review of the title
/// ([review]: its rating asked), or to edit my comment [editing]; the comment published, or null
/// when the page is left.
Future<TitleComment?> openCommentComposer(
  BuildContext context, {
  required CommentTarget target,
  TitleComment? parent,
  double? rating,
  bool review = false,
  TitleComment? editing,
}) => Navigator.of(context, rootNavigator: true).push<TitleComment>(
  MaterialPageRoute(
    builder: (_) =>
        CommentComposerScreen(target: target, parent: parent, rating: rating, review: review, editing: editing),
  ),
);

/// My review of [title] (developer's request, 09/12/2026: one per member and title): the page to
/// edit it when I have one, otherwise to write it ([rating]: the stars chosen at first). The review
/// published, or null when the page is left.
Future<TitleComment?> openReviewComposer(BuildContext context, TitleRef title, {double? rating}) async {
  final messenger = ScaffoldMessenger.of(context);
  TitleComment? mine;
  try {
    // Not a widget's ref: the page that asked may be gone (the end of the player).
    mine = await ProviderScope.containerOf(context, listen: false).read(titleCommentsRepositoryProvider).myReview(title);
  } on ApiException catch (e) {
    showVxSnackOn(messenger, e.message, icon: Icons.error_outline_rounded);
    return null;
  }
  if (!context.mounted) return null;
  return openCommentComposer(
    context,
    target: CommentTarget.title(title),
    review: true,
    editing: mine,
    rating: mine == null ? rating : null,
  );
}

/// The GIF picker over everything: the GIF chosen, or null.
Future<GiphyGif?> pickGif(BuildContext context) =>
    Navigator.of(context, rootNavigator: true).push<GiphyGif>(MaterialPageRoute(builder: (_) => const GifPickerScreen()));

/// A photo of the device can be added here (not on a TV: no files to choose).
bool get canAddCommentPhoto => !DeviceInfo.isTv;

class CommentComposerScreen extends ConsumerStatefulWidget {
  const CommentComposerScreen({
    super.key,
    required this.target,
    this.parent,
    this.rating,
    this.review = false,
    this.editing,
  });

  final CommentTarget target;

  /// The rating chosen at first (on 10): my current rating of the title, from « Noter ».
  final double? rating;

  /// A review of the title: its rating asked (one per member and title); otherwise a comment
  /// without a rating.
  final bool review;

  /// My comment being edited (« Modifier »): its text, rating and attachment to start from.
  final TitleComment? editing;

  /// The comment answered; null: a comment on the title or the review.
  final TitleComment? parent;

  @override
  ConsumerState<CommentComposerScreen> createState() => _CommentComposerScreenState();
}

class _CommentComposerScreenState extends ConsumerState<CommentComposerScreen> {
  late final _field = TextEditingController(text: widget.editing?.body ?? '');
  CommentPhoto? _photo;
  GiphyGif? _gif;
  late bool _spoilers = widget.editing?.spoilers ?? false;
  bool _sending = false;

  /// The photo or GIF of the comment being edited, until removed or replaced.
  late CommentAttachment? _kept = widget.editing?.attachment;

  /// My rating of the title, on 10 (0: none yet; « Commentaires et avis », developer's request,
  /// 09/12/2026): asked for a review only, never on a reply nor a review's comment.
  late double _rating = widget.editing?.rating ?? widget.rating ?? 0;

  bool get _editing => widget.editing != null;

  /// The rating at first: a draft changes it.
  double get _initialRating => widget.editing?.rating ?? widget.rating ?? 0;

  bool get _canRate => widget.review && widget.target.reviewId == null && widget.parent == null;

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

  /// The username being typed after « @ », just before the cursor (2 letters at least), or null.
  String? get _mentionQuery => mentionQueryAt(_field.text, _field.selection.baseOffset);

  /// Replaces the « @le » being typed by « @lea ».
  void _mention(String username) {
    final value = _field.value;
    final cursor = value.selection.baseOffset;
    final start = mentionStartAt(value.text, cursor);
    if (start == null) return;
    final text = value.text.replaceRange(start, cursor, '@$username ');
    _field.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: start + username.length + 2),
    );
  }

  /// A draft to lose: a text, a photo, a GIF, a spoiler mark or a rating other than at first.
  bool get _dirty {
    final editing = widget.editing;
    final ratingChanged = _canRate && _rating != _initialRating;
    if (editing == null) return _field.text.trim().isNotEmpty || _photo != null || _gif != null || ratingChanged;
    return _field.text.trim() != editing.body.trim() ||
        _gif != null ||
        _kept != editing.attachment ||
        _spoilers != editing.spoilers ||
        ratingChanged;
  }

  /// Something to publish: a review needs its rating (a rating alone is a review); a comment, a
  /// text, a photo or a GIF; an edit, a change.
  bool get _canPublish {
    if (_sending || _field.text.trim().length > commentMaxLength) return false;
    if (_canRate) return _rating > 0 && (_dirty || !_editing);
    final content = _field.text.trim().isNotEmpty || _photo != null || _gif != null || _kept != null;
    return content && _dirty;
  }

  /// « ✕ », Retour: with a draft, « Abandonner le commentaire ? » first.
  Future<void> _close() async {
    if (_sending) return;
    if (_dirty) {
      final leave = await showVxConfirm(
        context,
        title: _editing ? 'Abandonner les modifications ?' : (_canRate ? 'Abandonner l’avis ?' : 'Abandonner le commentaire ?'),
        message: _editing ? 'Vos modifications seront perdues.' : 'Votre brouillon et vos pièces jointes seront perdus.',
        confirm: 'Abandonner',
        cancel: 'Continuer à écrire',
        danger: true,
      );
      if (!leave || !mounted) return;
    }
    Navigator.of(context).pop();
  }

  Future<void> _pickPhoto() async {
    final file = await FilePicker.pickFile(type: FileType.image);
    if (file == null || !mounted) return;
    final name = file.name;
    final extension = name.contains('.') ? name.split('.').last.toLowerCase() : '';
    if (!const {'jpg', 'jpeg', 'png', 'webp'}.contains(extension)) {
      showVxSnack(context, 'Choisissez une photo JPEG, PNG ou WebP.', icon: Icons.error_outline_rounded);
      return;
    }
    final length = file.lengthSync() ?? await file.length() ?? 0;
    if (!mounted) return;
    if (length <= 0 || length > commentPhotoMaxBytes) {
      showVxSnack(
        context,
        length <= 0 ? 'Cette image ne peut pas être lue.' : 'Cette photo est trop lourde (8 Mo au plus).',
        icon: Icons.error_outline_rounded,
      );
      return;
    }
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in file.readAsByteStream()) {
      bytes.add(chunk);
    }
    if (!mounted) return;
    setState(() {
      _photo = (bytes: bytes.takeBytes(), filename: name);
      _gif = null;
      _kept = null;
    });
  }

  Future<void> _pickGif() async {
    final gif = await pickGif(context);
    if (gif == null || !mounted) return;
    setState(() {
      _gif = gif;
      _photo = null;
      _kept = null;
    });
  }

  Future<void> _publish() async {
    if (!_canPublish) return;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    setState(() => _sending = true);
    try {
      final repository = ref.read(titleCommentsRepositoryProvider);
      final editing = widget.editing;
      final rating = _canRate && _rating > 0 ? _rating : null;
      final comment = editing == null
          ? await repository.add(
              widget.target,
              _field.text.trim(),
              spoilers: _spoilers,
              parentId: widget.parent?.id,
              photo: _photo,
              gifId: _gif?.id,
              rating: rating,
            )
          : await repository.update(
              editing.id,
              _field.text.trim(),
              spoilers: _spoilers,
              // A comment edited keeps having no rating; a review, its stars.
              rating: _canRate ? rating : editing.rating,
              removeAttachment: editing.attachment != null && _kept == null,
              gifId: _gif?.id,
            );
      if (comment.rating != null) {
        // The API made it my review's rating too (and the title watched).
        final title = widget.target.title;
        ref.read(tmdbRatingsProvider).refreshAfter(RatingTarget.title(title.type, title.id), rated: true);
        ref.invalidate(memberReviewsProvider);
      }
      navigator.pop(comment);
    } on ApiException catch (e) {
      showVxSnackOn(messenger, e.message, icon: Icons.error_outline_rounded);
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final parent = widget.parent;
    final length = _field.text.trim().length;
    return PopScope(
      canPop: !_dirty && !_sending,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: Scaffold(
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // « ✕ » and « Publier » (a tick).
              Padding(
                padding: EdgeInsets.fromLTRB(layout.gutter, layout.space(VxSpace.xs), layout.gutter, layout.space(VxSpace.xs)),
                child: Row(
                  children: [
                    _RoundButton(icon: Icons.close_rounded, label: 'Fermer', onPressed: _close),
                    const Spacer(),
                    // Round, with a tick (developer's request, 10/12/2026).
                    VxConfirmButton(
                      label: _editing ? 'Enregistrer' : 'Publier',
                      loading: _sending,
                      onPressed: _canPublish ? _publish : null,
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: EdgeInsets.symmetric(horizontal: layout.gutter, vertical: layout.space(VxSpace.xs)),
                  children: [
                    if (parent != null) ...[
                      _Answering(parent: parent),
                      SizedBox(height: layout.space(VxSpace.s)),
                    ],
                    if (_canRate) ...[
                      _RatingPicker(
                        value: _rating,
                        onChanged: _sending ? null : (value) => setState(() => _rating = value),
                      ),
                      SizedBox(height: layout.space(VxSpace.s)),
                    ],
                    TextField(
                      controller: _field,
                      autofocus: !DeviceInfo.isTv,
                      minLines: 3,
                      maxLines: null,
                      maxLength: commentMaxLength,
                      textCapitalization: TextCapitalization.sentences,
                      style: VxText.body(layout.size(17, tv: 28), color: VxColors.text, height: 1.4),
                      decoration: InputDecoration(
                        hintText: parent != null
                            ? 'Votre réponse…'
                            : (_canRate ? 'Votre avis (facultatif)…' : 'Écrivez votre commentaire…'),
                        hintStyle: VxText.body(layout.size(17, tv: 28), color: VxColors.textMuted, height: 1.4),
                        filled: false,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        contentPadding: EdgeInsets.zero,
                        // « 42/500 » while writing (developer's request, 10/12/2026).
                        counterText: '$length/$commentMaxLength',
                      ),
                    ),
                    if (_photo != null || _gif != null || _kept != null) ...[
                      SizedBox(height: layout.space(VxSpace.s)),
                      if (_photo != null)
                        _PhotoPreview(bytes: _photo!.bytes, onRemove: () => setState(() => _photo = null))
                      else if (_gif != null)
                        CommentMedia(attachment: _gif!.attachment, onRemove: () => setState(() => _gif = null))
                      else
                        CommentMedia(attachment: _kept!, onRemove: () => setState(() => _kept = null)),
                    ],
                  ],
                ),
              ),
              // « @le… » being typed: the accounts to mention.
              if (_mentionQuery case final query?) _MentionSuggestions(query: query, onPicked: _mention),
              // The photo, « GIF », « Contient des spoilers ».
              Container(
                decoration: const BoxDecoration(border: Border(top: BorderSide(color: VxColors.line))),
                padding: EdgeInsets.symmetric(horizontal: layout.gutter - layout.space(VxSpace.xs), vertical: layout.space(VxSpace.xs)),
                child: Row(
                  children: [
                    if (canAddCommentPhoto && !_editing)
                      _ToolButton(
                        label: 'Ajouter une photo',
                        onPressed: _sending ? null : _pickPhoto,
                        child: Icon(Icons.image_outlined, size: layout.size(26, tv: 40), color: VxColors.textSecondary),
                      ),
                    _ToolButton(
                      label: 'Ajouter un GIF',
                      onPressed: _sending ? null : _pickGif,
                      child: Container(
                        padding: EdgeInsets.symmetric(horizontal: layout.size(4, tv: 6), vertical: layout.size(1, tv: 2)),
                        decoration: BoxDecoration(
                          border: Border.all(color: VxColors.textSecondary, width: 1.8),
                          borderRadius: BorderRadius.circular(layout.size(6, tv: 9)),
                        ),
                        child: Text(
                          'GIF',
                          style: VxText.body(layout.size(12, tv: 18), weight: FontWeight.w800, color: VxColors.textSecondary),
                        ),
                      ),
                    ),
                    const Spacer(),
                    _SpoilerToggle(value: _spoilers, onChanged: (value) => setState(() => _spoilers = value)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// « En réponse à @max », with the beginning of what is answered.
class _Answering extends StatelessWidget {
  const _Answering({required this.parent});

  final TitleComment parent;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final text = parent.spoilers && !parent.isMine
        ? 'Contient des spoilers'
        : (parent.isTranslated ? parent.translation! : parent.body).trim();
    return Container(
      padding: EdgeInsets.only(left: layout.space(VxSpace.s)),
      decoration: const BoxDecoration(border: Border(left: BorderSide(color: VxColors.lineStrong, width: 2))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'En réponse à @${parent.author.username}',
            style: VxText.body(layout.captionSize, weight: FontWeight.w600, color: VxColors.textSecondary),
          ),
          if (text.isNotEmpty)
            Text(
              text,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: VxText.body(layout.captionSize, color: VxColors.textMuted),
            ),
        ],
      ),
    );
  }
}

/// The accounts matching the « @… » being typed (5 at most), above the tools: a press puts
/// « @lea » in the text. Nothing while nothing matches.
class _MentionSuggestions extends ConsumerWidget {
  const _MentionSuggestions({required this.query, required this.onPicked});

  final String query;
  final ValueChanged<String> onPicked;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = Layout.of(context);
    final found = ref.watch(socialSearchProvider(query)).value ?? const <SocialProfile>[];
    if (found.isEmpty) return const SizedBox.shrink();
    final avatar = layout.size(32, tv: 52);
    return Container(
      decoration: const BoxDecoration(border: Border(top: BorderSide(color: VxColors.line))),
      padding: EdgeInsets.symmetric(horizontal: layout.gutter, vertical: layout.space(VxSpace.xxs)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final profile in found.take(5))
            VxFocusable(
              borderRadius: layout.size(VxRadius.button, tv: VxRadius.buttonTv),
              semanticLabel: 'Mentionner ${profile.name}, @${profile.username}',
              onPressed: () => onPicked(profile.username),
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: layout.space(VxSpace.xxs)),
                child: Row(
                  children: [
                    AvatarTile(
                      avatarId: profile.avatar,
                      photoUrl: profile.photoUrl,
                      initial: ProfileHeader.initialOf(profile.name),
                      size: avatar,
                      radius: avatar / 2,
                    ),
                    SizedBox(width: layout.space(VxSpace.s)),
                    Flexible(
                      child: Text(
                        profile.name.trim().isEmpty ? '@${profile.username}' : profile.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: VxText.body(layout.bodySize, weight: FontWeight.w600),
                      ),
                    ),
                    SizedBox(width: layout.space(VxSpace.xs)),
                    Text('@${profile.username}', style: VxText.body(layout.captionSize, color: VxColors.textSecondary)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// « Contient des spoilers » at the bottom of the page: an eye, green when it is on.
class _SpoilerToggle extends StatelessWidget {
  const _SpoilerToggle({required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final color = value ? VxColors.accent : VxColors.textSecondary;
    final radius = layout.size(18, tv: 28);
    return Semantics(
      toggled: value,
      child: VxFocusable(
        borderRadius: radius,
        semanticLabel: 'Contient des spoilers${value ? ', activé' : ''}',
        onPressed: () => onChanged(!value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: EdgeInsets.symmetric(horizontal: layout.space(VxSpace.s), vertical: layout.space(VxSpace.xs)),
          decoration: BoxDecoration(
            color: value ? VxColors.accent.withValues(alpha: 0.14) : Colors.transparent,
            borderRadius: BorderRadius.circular(radius),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                value ? Icons.visibility_off_rounded : Icons.visibility_off_outlined,
                size: layout.size(20, tv: 30),
                color: color,
              ),
              SizedBox(width: layout.space(VxSpace.xxs)),
              Text('Spoilers', style: VxText.body(layout.captionSize, weight: FontWeight.w600, color: color)),
            ],
          ),
        ),
      ),
    );
  }
}

/// A button of the bottom bar (the photo, « GIF »).
class _ToolButton extends StatelessWidget {
  const _ToolButton({required this.label, required this.onPressed, required this.child});

  final String label;
  final VoidCallback? onPressed;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final size = Layout.of(context).size(48, tv: 72);
    return VxFocusable(
      borderRadius: size / 2,
      semanticLabel: label,
      onPressed: onPressed,
      child: SizedBox(width: size, height: size, child: Center(child: child)),
    );
  }
}

/// « ✕ » at the top left: a round dark button.
class _RoundButton extends StatelessWidget {
  const _RoundButton({required this.icon, required this.label, required this.onPressed});

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final size = VxBackButton.sizeOf(layout);
    return VxFocusable(
      borderRadius: size / 2,
      semanticLabel: label,
      onPressed: onPressed,
      child: Container(
        width: size,
        height: size,
        decoration: const BoxDecoration(color: VxColors.surfaceHigh, shape: BoxShape.circle),
        child: Icon(icon, size: VxBackButton.iconSizeOf(layout), color: VxColors.text),
      ),
    );
  }
}

/// The photo chosen, its shape kept, with « ✕ » to remove it.
class _PhotoPreview extends StatelessWidget {
  const _PhotoPreview({required this.bytes, required this.onRemove});

  final Uint8List bytes;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final radius = layout.size(16, tv: 24);
    return Align(
      alignment: Alignment.centerLeft,
      child: Stack(
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: layout.size(360, tv: 540)),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(radius),
              child: Image.memory(
                bytes,
                fit: BoxFit.contain,
                cacheWidth: 1200,
                semanticLabel: 'Photo choisie',
                errorBuilder: (_, _, _) => Container(
                  width: layout.size(200, tv: 300),
                  height: layout.size(120, tv: 180),
                  color: VxColors.surface,
                  alignment: Alignment.center,
                  child: Icon(Icons.image_outlined, color: VxColors.textMuted, size: layout.size(32, tv: 48)),
                ),
              ),
            ),
          ),
          Positioned(
            top: layout.space(VxSpace.xs),
            right: layout.space(VxSpace.xs),
            child: VxFocusable(
              borderRadius: layout.size(16, tv: 24),
              semanticLabel: 'Retirer la photo',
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
  }
}

/// « GIF »: GIPHY's GIFs searched through the API (the trending ones first), 24 at a time as the
/// grid scrolls; a press chooses one. « Powered by GIPHY » at the bottom, as GIPHY requires.
class GifPickerScreen extends ConsumerStatefulWidget {
  const GifPickerScreen({super.key});

  @override
  ConsumerState<GifPickerScreen> createState() => _GifPickerScreenState();
}

class _GifPickerScreenState extends ConsumerState<GifPickerScreen> {
  final _search = TextEditingController();
  final _scroll = ScrollController();
  final _gifs = <GiphyGif>[];
  Timer? _debounce;
  String _query = '';
  int _page = 0;
  bool _hasMore = true;
  bool _loading = false;
  bool _available = true;
  Object? _error;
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
    _debounce?.cancel();
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load({bool reset = false}) async {
    if (reset) {
      _generation++;
      _gifs.clear();
      _page = 0;
      _hasMore = true;
      _error = null;
      _loading = false;
    }
    if (_loading || !_hasMore) return;
    final generation = _generation;
    setState(() => _loading = true);
    try {
      final page = await ref.read(titleCommentsRepositoryProvider).gifs(_query, page: _page + 1);
      if (!mounted || generation != _generation) return;
      setState(() {
        _available = page.available;
        final known = {for (final g in _gifs) g.id};
        _gifs.addAll(page.gifs.where((g) => !known.contains(g.id)));
        _page++;
        _hasMore = page.hasMore;
      });
    } catch (error) {
      if (mounted && generation == _generation) setState(() => _error = error);
    } finally {
      if (mounted && generation == _generation) setState(() => _loading = false);
    }
  }

  void _changed(String text) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () => _searchFor(text));
  }

  void _searchFor(String text) {
    _debounce?.cancel();
    if (text.trim() == _query) return;
    _query = text.trim();
    if (_scroll.hasClients) _scroll.jumpTo(0);
    _load(reset: true);
  }

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final Widget content;
    if (!_available) {
      content = const EmptyState(
        icon: Icons.gif_outlined,
        title: 'GIF bientôt disponibles',
        message: 'Le serveur ne propose pas encore de GIF.',
      );
    } else if (_gifs.isEmpty && _loading) {
      content = const Center(child: CircularProgressIndicator());
    } else if (_gifs.isEmpty && _error != null) {
      content = ErrorPanel(error: _error!, onRetry: () => _load(reset: true));
    } else if (_gifs.isEmpty) {
      content = const EmptyState(icon: Icons.search_off_rounded, title: 'Aucun GIF', message: 'Essayez avec d’autres mots.');
    } else {
      final gap = layout.space(VxSpace.xs);
      content = GridView.builder(
        controller: _scroll,
        padding: EdgeInsets.fromLTRB(layout.gutter, 0, layout.gutter, layout.space(VxSpace.m)),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: layout.isPhone ? 2 : 4,
          mainAxisSpacing: gap,
          crossAxisSpacing: gap,
        ),
        itemCount: _gifs.length,
        itemBuilder: (context, i) {
          final gif = _gifs[i];
          final radius = layout.size(12, tv: 18);
          return VxFocusable(
            borderRadius: radius,
            semanticLabel: gif.title.isEmpty ? 'GIF' : 'GIF : ${gif.title}',
            onPressed: () => Navigator.of(context).pop(gif),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(radius),
              child: NetImage(url: gif.previewUrl, seed: gif.id.hashCode, animated: true),
            ),
          );
        },
      );
    }
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            VxPageHeader(
              title: 'GIF',
              back: true,
              onBack: () => Navigator.of(context).pop(),
              search: VxSearchField(
                controller: _search,
                hintText: 'Rechercher un GIF',
                fontSize: layout.bodySize,
                onChanged: _changed,
                onSubmitted: _searchFor,
                onClear: () {
                  _search.clear();
                  _searchFor('');
                },
              ),
            ),
            Expanded(child: content),
            const _PoweredByGiphy(),
          ],
        ),
      ),
    );
  }
}

/// « Powered by GIPHY », where GIFs are searched (GIPHY requires it).
class _PoweredByGiphy extends StatelessWidget {
  const _PoweredByGiphy();

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    return Padding(
      padding: EdgeInsets.symmetric(vertical: layout.space(VxSpace.xs)),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(text: 'Powered by ', style: VxText.body(layout.captionSize, color: VxColors.textMuted)),
            TextSpan(
              text: 'GIPHY',
              style: VxText.body(layout.captionSize, weight: FontWeight.w800, color: VxColors.text),
            ),
          ],
        ),
        textAlign: TextAlign.center,
      ),
    );
  }
}

/// « Votre note »: 5 stars by half stars above the text, asked for a review (one per member and
/// title, developer's request, 09/12/2026).
class _RatingPicker extends StatelessWidget {
  const _RatingPicker({required this.value, required this.onChanged});

  /// On 10; 0: none yet.
  final double value;
  final ValueChanged<double>? onChanged;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final caption = VxText.body(layout.captionSize, weight: FontWeight.w600, color: VxColors.textSecondary);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(value > 0 ? 'Votre note : ${formatReviewScore(value)}/5' : 'Votre note', style: caption),
        SizedBox(height: layout.space(VxSpace.xxs)),
        // The first star against the left edge, like the text (developer's request, 09/12/2026).
        RatingStars(
          value: value,
          starSize: layout.size(24, tv: 36),
          alignment: AlignmentDirectional.centerStart,
          onChanged: onChanged ?? (_) {},
        ),
      ],
    );
  }
}
