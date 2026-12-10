import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/design.dart';
import '../../core/device/layout.dart';
import '../../core/theme.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/page_header.dart';
import '../catalog/catalog_repository.dart';
import '../catalog/models.dart';
import '../search/filter_bar.dart';
import '../search/search_filters.dart';
import '../social/profile_view.dart' show withCatalogDetails;
import '../messages/widgets.dart' show errorText;
import 'actions.dart';
import 'comments.dart';
import 'network.dart';
import 'share_image.dart';
import 'title_picker.dart';
import 'widgets.dart';

/// A list (`/lists/:id`, vixeo_backend/docs/social.md): its title, its author, its description,
/// its titles in the order its author chose (numbered: a « Top 10 » is a list like the others),
/// « J'aime », then its comments. Mine: « Modifier » (title, description, order).
class ListDetailsScreen extends ConsumerStatefulWidget {
  const ListDetailsScreen({super.key, required this.id});

  final int id;

  @override
  ConsumerState<ListDetailsScreen> createState() => _ListDetailsScreenState();
}

class _ListDetailsScreenState extends ConsumerState<ListDetailsScreen> {
  int _comments = 0;

  /// « Filtrer » and « Trier » at the top right (developer's request, 10/12/2026): by the app,
  /// the list being whole; « Ordre de la liste » by default, each title keeping its number.
  SearchFilters _filters = const SearchFilters();

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final state = ref.watch(listProvider(widget.id));
    final list = state.value;
    if (list == null) {
      return NetworkPage(
        title: 'Liste',
        children: [NetworkLoading(error: state.error, onRetry: () => ref.invalidate(listProvider(widget.id)))],
      );
    }
    final titles = list.items ?? const [];
    final filtered = _filters.hasTitleFilters || _filters.sort != null;
    // Filtered or sorted: the titles completed by the catalog (genres, ratings), in one request.
    final details = filtered ? withCatalogDetails(ref, titles) : AsyncData(titles);
    final shown = filtered ? filterAndSortTitles(details.value ?? const [], _filters) : titles;
    final rankOf = {for (final (i, item) in titles.indexed) itemIdOf(item.type, item.id): i + 1};
    final count = list.commentsCount + _comments;
    final description = list.description?.trim() ?? '';
    return NetworkPage(
      title: list.title,
      actions: [
        if (titles.isNotEmpty) ...[
          SearchFilterButton(
            filters: _filters,
            onChanged: (f) => setState(() => _filters = f),
            kinds: const [SearchKind.all, SearchKind.movie, SearchKind.tv],
            withRating: true,
          ),
          SearchSortButton(
            filters: _filters,
            withText: false,
            onChanged: (f) => setState(() => _filters = f),
            withRating: true,
            ownOrder: 'Ordre de la liste',
          ),
        ],
        if (list.isMine)
          VxHeaderAction(
            icon: Icons.edit_outlined,
            label: 'Modifier la liste',
            onPressed: () => context.push(ListEditorScreen.editLocation(list.id)),
          ),
        VxHeaderAction(
          icon: Icons.more_horiz_rounded,
          label: 'Options de la liste',
          onPressed: () => showListMenu(context, ref, list),
        ),
      ],
      onRefresh: () async {
        ref.invalidate(listProvider(widget.id));
        ref.invalidate(commentsProvider((list: true, id: widget.id)));
        setState(() => _comments = 0);
      },
      children: [
        Text(list.summary, style: VxText.body(layout.captionSize, color: VxColors.textSecondary)),
        SizedBox(height: layout.space(VxSpace.s)),
        MemberLine(profile: list.author, at: list.updatedAt),
        if (description.isNotEmpty) ...[
          SizedBox(height: layout.space(VxSpace.s)),
          Text(description, style: VxText.body(layout.bodySize, color: VxColors.textSoft, height: 1.45)),
        ],
        SizedBox(height: layout.space(VxSpace.xs)),
        Row(
          children: [
            ListLikeButton(list: list),
            CountAction(
              icon: Icons.mode_comment_outlined,
              count: count,
              label: '$count ${count > 1 ? 'commentaires' : 'commentaire'}',
            ),
            const Spacer(),
            if (!DeviceInfo.isTv && titles.isNotEmpty)
              CountAction(
                icon: Icons.ios_share_rounded,
                count: 0,
                label: 'Partager en image',
                onPressed: () => openStory(context, StoryContent.list(list)),
              ),
          ],
        ),
        SizedBox(height: layout.sectionGap),
        if (titles.isEmpty)
          EmptyState(
            icon: Icons.playlist_add_rounded,
            title: 'Liste vide',
            message: list.isMine ? 'Ajoutez des films et des séries avec « Modifier ».' : null,
            // The comments follow it.
            fill: false,
          )
        else if (filtered && details.isLoading && !details.hasValue)
          const NetworkLoading()
        else if (shown.isEmpty)
          const EmptyState(
            icon: Icons.filter_alt_off_outlined,
            title: 'Aucun résultat',
            message: 'Aucun titre ne correspond à ces filtres. Modifiez-les avec le bouton en haut à droite.',
            fill: false,
          )
        else
          NumberedPosters(
            titles: shown,
            numbered: true,
            ranks: filtered ? [for (final item in shown) rankOf[itemIdOf(item.type, item.id)] ?? 0] : null,
          ),
        SizedBox(height: layout.sectionGap),
        CommentsSection(
          subject: (list: true, id: widget.id),
          onCountChanged: (delta) => setState(() => _comments += delta),
        ),
      ],
    );
  }
}

/// « Nouvelle liste » or « Modifier la liste » (`/lists/new`, `/lists/:id/edit`): title
/// (or a ready-made one: « Top 10 de 2026 »…), description, and the titles in order, the first one
/// numbered 1 (« monter », « descendre », « retirer » buttons rather than drag and drop: they work
/// with a remote). [item] (`movie:550`): a title to start with (« Ajouter à une liste » →
/// « Nouvelle liste »). « À voir » is not edited here: it has no title nor description of its own.
class ListEditorScreen extends ConsumerStatefulWidget {
  const ListEditorScreen({super.key, this.id, this.title, this.item});

  final int? id;
  final String? title;
  final String? item;

  static const newLocation = '/lists/new';

  static String editLocation(int id) => '/lists/$id/edit';

  @override
  ConsumerState<ListEditorScreen> createState() => _ListEditorScreenState();
}

class _ListEditorScreenState extends ConsumerState<ListEditorScreen> {
  late final _title = TextEditingController(text: widget.title ?? '');
  final _description = TextEditingController();
  final _items = <MediaItem>[];
  bool _loaded = false;
  bool _saving = false;
  Object? _error;

  bool get _editing => widget.id != null;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      if (_editing) {
        final list = await ref.read(networkRepositoryProvider).list(widget.id!);
        _title.text = list.title;
        _description.text = list.description ?? '';
        _items.addAll(list.items ?? const []);
      } else if (widget.item case final item?) {
        final parts = item.split(':');
        final id = int.tryParse(parts.length == 2 ? parts[1] : '');
        if (id != null) {
          final titles = await ref
              .read(catalogRepositoryProvider)
              .titlesById([(type: MediaType.parse(parts[0]), id: id)]);
          _items.addAll(titles.take(1));
        }
      }
      if (mounted) setState(() => _loaded = true);
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error;
          _loaded = !_editing;
        });
      }
    }
  }

  Set<String> get _chosen => {for (final item in _items) itemIdOf(item.type, item.id)};

  Future<void> _add() async {
    if (_items.length >= SocialList.maxItems) {
      showVxSnack(context, 'Une liste a ${SocialList.maxItems} titres au plus.', icon: Icons.info_outline_rounded);
      return;
    }
    final title = await pickTitle(context, chosen: _chosen);
    if (title == null || !mounted || _chosen.contains(itemIdOf(title.type, title.id))) return;
    setState(() => _items.add(title));
  }

  void _move(int index, int delta) {
    final target = index + delta;
    if (target < 0 || target >= _items.length) return;
    setState(() => _items.insert(target, _items.removeAt(index)));
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    if (title.isEmpty) {
      showVxSnack(context, 'Donnez un titre à la liste.', icon: Icons.info_outline_rounded);
      return;
    }
    if (_saving) return;
    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    setState(() => _saving = true);
    final repository = ref.read(networkRepositoryProvider);
    final items = [for (final item in _items) itemIdOf(item.type, item.id)];
    final description = _description.text.trim();
    try {
      final saved = _editing
          ? await repository.updateList(
              widget.id!,
              title: title,
              description: description.isEmpty ? null : description,
              items: items,
            )
          : await repository.createList(
              title: title,
              description: description.isEmpty ? null : description,
              items: items,
            );
      ref.invalidate(myListsProvider);
      ref.invalidate(sortedListsProvider);
      ref.invalidate(memberListsProvider);
      ref.invalidate(listProvider(saved.id));
      ref.invalidate(feedProvider);
      showVxSnackOn(messenger, _editing ? 'Liste enregistrée' : 'Liste créée', icon: Icons.check_rounded);
      if (_editing) {
        router.pop();
      } else {
        router.pushReplacement(listLocation(saved.id));
      }
    } catch (error) {
      showVxSnackOn(messenger, errorText(error, 'Impossible d’enregistrer la liste.'), icon: Icons.error_outline_rounded);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final year = DateTime.now().year;
    final templates = [
      'Top 10 de $year',
      'Mes films préférés',
      'Mes séries préférées',
      'Mes films réconfortants',
      'Pour une soirée frissons',
    ];
    final pageTitle = _editing ? 'Modifier la liste' : 'Nouvelle liste';
    if (!_loaded) {
      return NetworkPage(
        title: pageTitle,
        children: [NetworkLoading(error: _error, onRetry: _load)],
      );
    }
    return NetworkPage(
      title: pageTitle,
      children: [
        if (!_editing && _title.text.isEmpty) ...[
          Text('Idées', style: VxText.body(layout.captionSize, color: VxColors.textSecondary)),
          SizedBox(height: layout.space(VxSpace.xs)),
          Wrap(
            spacing: layout.space(VxSpace.xs),
            runSpacing: layout.space(VxSpace.xs),
            children: [
              for (final label in templates)
                VxButton(
                  label: label,
                  kind: VxButtonKind.outline,
                  dense: true,
                  onPressed: () => setState(() => _title.text = label),
                ),
            ],
          ),
          SizedBox(height: layout.sectionGap),
        ],
        TextField(
          controller: _title,
          maxLength: 100,
          textCapitalization: TextCapitalization.sentences,
          style: VxText.body(layout.bodySize),
          decoration: const InputDecoration(labelText: 'Titre', counterText: ''),
          onChanged: (_) => setState(() {}),
        ),
        SizedBox(height: layout.space(VxSpace.m)),
        TextField(
          controller: _description,
          minLines: 2,
          maxLines: 5,
          maxLength: 1000,
          textCapitalization: TextCapitalization.sentences,
          style: VxText.body(layout.bodySize),
          decoration: const InputDecoration(
            labelText: 'Description (facultative)',
            counterText: '',
            alignLabelWithHint: true,
          ),
        ),
        SizedBox(height: layout.sectionGap),
        SectionHeader(titleCount(_items.length), padding: EdgeInsets.only(bottom: layout.titleGap)),
        Padding(
          padding: EdgeInsets.only(bottom: layout.space(VxSpace.s)),
          child: Text(
            'Rangez les titres dans l’ordre de votre choix avec « Monter » et « Descendre » : le premier est le '
            'numéro 1 (${SocialList.maxItems} titres au plus).',
            style: VxText.body(layout.captionSize, color: VxColors.textSecondary),
          ),
        ),
        for (final (i, item) in _items.indexed)
          Padding(
            padding: EdgeInsets.only(bottom: layout.space(VxSpace.xs)),
            child: _EditorRow(
              item: item,
              rank: i + 1,
              onUp: i == 0 ? null : () => _move(i, -1),
              onDown: i == _items.length - 1 ? null : () => _move(i, 1),
              onRemove: () => setState(() => _items.removeAt(i)),
            ),
          ),
        SizedBox(height: layout.space(VxSpace.xs)),
        Align(
          alignment: Alignment.centerLeft,
          child: VxButton(
            label: 'Ajouter un titre',
            icon: Icons.add_rounded,
            kind: VxButtonKind.secondary,
            dense: true,
            onPressed: _add,
          ),
        ),
        SizedBox(height: layout.sectionGap),
        VxButton(
          label: _editing ? 'Enregistrer' : 'Créer la liste',
          icon: Icons.check_rounded,
          expand: true,
          loading: _saving,
          onPressed: _title.text.trim().isEmpty ? null : _save,
        ),
      ],
    );
  }
}

class _EditorRow extends StatelessWidget {
  const _EditorRow({required this.item, required this.onRemove, required this.rank, this.onUp, this.onDown});

  final MediaItem item;
  final int rank;
  final VoidCallback? onUp;
  final VoidCallback? onDown;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    return Container(
      padding: EdgeInsets.all(layout.space(VxSpace.xs)),
      decoration: BoxDecoration(
        color: VxColors.surface,
        borderRadius: BorderRadius.circular(layout.size(VxRadius.button, tv: VxRadius.buttonTv)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: layout.size(28, tv: 44),
            child: Text('$rank', textAlign: TextAlign.center, style: VxText.title(layout.size(18, tv: 28))),
          ),
          PosterThumb(url: item.posterUrl, width: layout.size(36, tv: 56), seed: item.id),
          SizedBox(width: layout.space(VxSpace.s)),
          Expanded(
            child: Text(
              item.released == null ? item.title : '${item.title} (${item.released})',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: VxText.body(layout.bodySize, weight: FontWeight.w600),
            ),
          ),
          VxIconAction(icon: Icons.arrow_upward_rounded, label: 'Monter ${item.title}', dense: true, onPressed: onUp),
          SizedBox(width: layout.space(VxSpace.xxs)),
          VxIconAction(
            icon: Icons.arrow_downward_rounded,
            label: 'Descendre ${item.title}',
            dense: true,
            onPressed: onDown,
          ),
          SizedBox(width: layout.space(VxSpace.xxs)),
          VxIconAction(icon: Icons.close_rounded, label: 'Retirer ${item.title}', dense: true, onPressed: onRemove),
        ],
      ),
    );
  }
}
