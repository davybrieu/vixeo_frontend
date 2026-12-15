import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/design.dart';
import '../../core/device/layout.dart';
import '../../core/share.dart';
import '../../core/theme.dart';
import '../../core/widgets/choice.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/focus_navigation.dart';
import '../../core/widgets/focusable.dart';
import '../../core/widgets/menu.dart';
import '../../core/widgets/page_header.dart';
import '../catalog/artwork.dart';
import '../catalog/catalog_repository.dart';
import '../catalog/models.dart';
import '../catalog/paging.dart';
import '../catalog/widgets.dart' show titlePath;
import '../library/add_titles_screen.dart' show addTitlesPageProvider;
import '../messages/widgets.dart' show errorText;
import '../profiles/profile_photo.dart';
import '../ratings/rating_view.dart';
import '../search/filter_bar.dart';
import '../search/search_filters.dart';
import '../social/profile_view.dart' show withCatalogDetails;
import 'actions.dart';
import 'comments.dart';
import 'network.dart';
import 'share_image.dart';
import 'title_picker.dart';
import 'widgets.dart';

/// A list (`/lists/:id`, vixeo_backend/docs/social.md), like another app's lists (developer's
/// requests, 15/12/2026): the page's header « Liste » with, on the right, « Modifier », « Partager »
/// and « Supprimer » (mine) or « Partager » and « ⋮ » (a member's); then its banner, its name, its
/// description, « 5 séries • 1 film » and its author, « J'aime » and comments, its titles in the
/// order its author chose (numbered: a « Top 10 » is a list like the others, « Filtrer » and
/// « Trier » above them) and its comments. Empty: a sentence in the middle. « Ajouter des titres »,
/// a white button fixed at the bottom, for its author ([SocialList.canAdd]).
class ListDetailsScreen extends ConsumerStatefulWidget {
  const ListDetailsScreen({super.key, required this.id});

  final int id;

  @override
  ConsumerState<ListDetailsScreen> createState() => _ListDetailsScreenState();
}

class _ListDetailsScreenState extends ConsumerState<ListDetailsScreen> {
  int _comments = 0;

  /// « Filtrer » and « Trier » above the titles: by the app, the list being whole; « Ordre de la
  /// liste » by default, each title keeping its number.
  SearchFilters _filters = const SearchFilters();

  Future<void> _refresh() async {
    ref.invalidate(listProvider(widget.id));
    ref.invalidate(commentsProvider((list: true, id: widget.id)));
    setState(() => _comments = 0);
  }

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
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final buttonRoom = list.canAdd ? _AddTitlesButton.heightOf(layout) + layout.space(VxSpace.m) : 0.0;
    final withBanner = titles.isNotEmpty || list.bannerUrl != null;

    final content = <Widget>[
      if (withBanner) ...[
        AspectRatio(aspectRatio: ListCardFrame.aspectRatio, child: ListBanner(list: list)),
        SizedBox(height: layout.space(VxSpace.l)),
      ],
      // Its name, then its description (developer's request, 15/12/2026).
      Text(list.title, style: VxText.title(layout.size(28, tv: 46)).copyWith(height: 1.15)),
      if (description.isNotEmpty) ...[
        SizedBox(height: layout.space(VxSpace.s)),
        Text(description, style: VxText.body(layout.bodySize, color: VxColors.textSoft, height: 1.45)),
      ],
      SizedBox(height: layout.space(VxSpace.s)),
      Text(list.summary, style: VxText.body(layout.size(15, tv: 22), color: VxColors.textSecondary)),
      if (!list.isMine) ...[
        SizedBox(height: layout.space(VxSpace.s)),
        MemberLine(profile: list.author, at: list.updatedAt),
      ],
      if (titles.isNotEmpty) ...[
        SizedBox(height: layout.space(VxSpace.xs)),
        Row(
          children: [
            ListLikeButton(list: list),
            CountAction(
              icon: Icons.mode_comment_outlined,
              count: count,
              label: '$count ${count > 1 ? 'commentaires' : 'commentaire'}',
            ),
          ],
        ),
        SizedBox(height: layout.sectionGap),
        // « Filtrer » and « Trier » above the titles.
        Row(
          children: [
            Expanded(
              child: Text(titleCount(titles.length), style: VxText.title(layout.size(20, tv: 32))),
            ),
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
        ),
        SizedBox(height: layout.titleGap),
        if (filtered && details.isLoading && !details.hasValue)
          const NetworkLoading()
        else if (shown.isEmpty)
          const EmptyState(
            icon: Icons.filter_alt_off_outlined,
            title: 'Aucun résultat',
            message: 'Aucun titre ne correspond à ces filtres. Modifiez-les avec le bouton « Filtrer ».',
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
    ];

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            VxPageHeader(
              title: 'Liste',
              back: true,
              actions: [
                if (list.isMine)
                  VxHeaderAction(
                    icon: Icons.edit_outlined,
                    label: 'Modifier la liste',
                    onPressed: () => context.push(ListEditorScreen.editLocation(list.id)),
                  ),
                if (!DeviceInfo.isTv) ListShareButton(list: list),
                if (list.isMine)
                  VxHeaderAction(
                    icon: Icons.delete_outline_rounded,
                    label: 'Supprimer la liste',
                    onPressed: () => deleteList(context, ref, list),
                  )
                else
                  VxHeaderAction(
                    icon: Icons.more_vert_rounded,
                    label: 'Options de la liste',
                    onPressed: () => showListMenu(context, ref, list),
                  ),
              ],
            ),
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: RefreshIndicator(
                      onRefresh: _refresh,
                      child: LayoutBuilder(
                        builder: (context, constraints) => ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: EdgeInsets.fromLTRB(
                            layout.gutter,
                            layout.space(VxSpace.s),
                            layout.gutter,
                            pageBottomPadding(context) + buttonRoom,
                          ),
                          children: [
                            Center(
                              child: ConstrainedBox(
                                constraints: BoxConstraints(maxWidth: layout.size(720, tv: 1200)),
                                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: content),
                              ),
                            ),
                            // Empty: « Pas encore de titre dans cette liste. » in the middle of the page.
                            if (titles.isEmpty)
                              SizedBox(
                                height: constraints.maxHeight * 0.55,
                                child: Center(
                                  child: Text(
                                    'Pas encore de titre dans cette liste.',
                                    textAlign: TextAlign.center,
                                    style: VxText.body(layout.size(17, tv: 26), color: VxColors.textSecondary),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (list.canAdd)
                    Positioned(
                      left: layout.gutter,
                      right: layout.gutter,
                      bottom: bottomInset + layout.space(VxSpace.m),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(maxWidth: layout.size(720, tv: 1200)),
                          child: _AddTitlesButton(
                            autofocus: layout.isLarge,
                            onPressed: () => openListAddTitles(context, ref, list),
                          ),
                        ),
                      ),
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

/// « Partager la liste » (developer's request, 15/12/2026), the same drop-down as « Partager » of a
/// title or a profile: « Partager via… » (Android's share sheet), « Envoyer à un ami », « Copier le
/// lien » (`share_url`: `vixeo.app/lists/12`) and « Partager en image ».
class ListShareButton extends ConsumerWidget {
  const ListShareButton({super.key, required this.list});

  final SocialList list;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sharer = ref.watch(linkSharerProvider);
    final url = list.shareUrl;
    final message = 'La liste « ${list.title} » sur Vixeo';
    return Builder(
      builder: (anchor) => VxHeaderAction(
        icon: Icons.share_outlined,
        label: 'Partager la liste',
        onPressed: () => showVxMenu(
          anchor,
          label: 'Partager la liste',
          items: [
            if (url != null && sharer.hasShareSheet)
              vxMenuItem(
                Icons.ios_share_rounded,
                'Partager via…',
                () => shareLink(ref, context, url: url, message: message, subject: 'Vixeo'),
              ),
            if (canRecommend(ref))
              vxMenuItem(
                Icons.send_outlined,
                'Envoyer à un ami',
                () => recommendToFriend(context, (type: 'list', id: '${list.id}', label: 'la liste « ${list.title} »')),
              ),
            if (url != null)
              vxMenuItem(Icons.link_rounded, 'Copier le lien', () async {
                await Clipboard.setData(ClipboardData(text: url));
                if (context.mounted) showVxSnack(context, 'Lien copié', icon: Icons.link_rounded);
              }),
            if (list.items?.isNotEmpty ?? list.itemsCount > 0)
              vxMenuItem(Icons.image_outlined, 'Partager en image', () => openStory(context, StoryContent.list(list))),
          ],
        ),
      ),
    );
  }
}

/// « + Ajouter des titres »: a big white rounded button fixed at the bottom of a list.
class _AddTitlesButton extends StatelessWidget {
  const _AddTitlesButton({required this.onPressed, this.autofocus = false});

  final VoidCallback onPressed;
  final bool autofocus;

  static double heightOf(Layout layout) => layout.size(54, tv: 84);

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final height = heightOf(layout);
    return VxFocusable(
      autofocus: autofocus,
      borderRadius: height / 2,
      semanticLabel: 'Ajouter des titres',
      onPressed: onPressed,
      child: Container(
        height: height,
        decoration: BoxDecoration(color: VxColors.text, borderRadius: BorderRadius.circular(height / 2)),
        alignment: Alignment.center,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.add_rounded, size: layout.size(24, tv: 36), color: VxColors.background),
            SizedBox(width: layout.space(VxSpace.s)),
            Text(
              'Ajouter des titres',
              style: VxText.body(layout.size(17, tv: 26), weight: FontWeight.w600, color: VxColors.background),
            ),
          ],
        ),
      ),
    );
  }
}

/// Opens « Ajouter des titres » of [list] over the page, then reads the list again.
Future<void> openListAddTitles(BuildContext context, WidgetRef ref, SocialList list) async {
  await Navigator.of(context, rootNavigator: true).push<void>(
    MaterialPageRoute(builder: (_) => ListAddTitlesScreen(list: list)),
  );
  ref.invalidate(listProvider(list.id));
  ref.invalidate(myListsProvider);
  ref.invalidate(sortedListsProvider);
  ref.invalidate(memberListsProvider);
}

/// « Ajouter des titres » to a list (developer's request, 15/12/2026): a search, « Filtrer » and
/// « Trier » (only its type of titles: « Type de titre »), then one row a title with « + » on the
/// right, or a tick once in the list (a press on the tick takes it out, when the active profile
/// may: its list, or a title it added). Each press is sent at once.
class ListAddTitlesScreen extends ConsumerStatefulWidget {
  const ListAddTitlesScreen({super.key, required this.list});

  final SocialList list;

  @override
  ConsumerState<ListAddTitlesScreen> createState() => _ListAddTitlesScreenState();
}

class _ListAddTitlesScreenState extends ConsumerState<ListAddTitlesScreen> {
  final _search = TextEditingController();
  Timer? _typing;
  String _query = '';
  late SearchFilters _filters = SearchFilters(
    kind: switch (widget.list.titleType) {
      ListTitleType.all => SearchKind.all,
      ListTitleType.tv => SearchKind.tv,
      ListTitleType.movie => SearchKind.movie,
    },
  );

  /// The titles in the list now (`movie:550`), and those the profile may take out.
  late final Set<String> _inList = {
    for (final item in widget.list.items ?? const <MediaItem>[]) itemIdOf(item.type, item.id),
  };
  late final Set<String> _removable = {...widget.list.removable};
  final _busy = <String>{};

  @override
  void dispose() {
    _typing?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onChanged(String text) {
    _typing?.cancel();
    _typing = Timer(const Duration(milliseconds: 350), () {
      final query = text.trim();
      if (mounted) setState(() => _query = query.length >= 2 ? query : '');
    });
  }

  void _clear() {
    _typing?.cancel();
    _search.clear();
    setState(() => _query = '');
  }

  Future<void> _toggle(MediaItem item) async {
    final id = itemIdOf(item.type, item.id);
    if (_busy.contains(id)) return;
    final inList = _inList.contains(id);
    if (inList && !_removable.contains(id)) return;
    if (!inList && _inList.length >= SocialList.maxItems) {
      showVxSnack(context, 'Une liste a ${SocialList.maxItems} titres au plus.', icon: Icons.info_outline_rounded);
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _busy.add(id);
      inList ? _inList.remove(id) : _inList.add(id);
    });
    final repository = ref.read(networkRepositoryProvider);
    try {
      final saved = inList
          ? await repository.removeFromList(widget.list.id, item)
          : await repository.addToList(widget.list.id, id);
      if (!mounted) return;
      setState(() {
        _inList
          ..clear()
          ..addAll([for (final t in saved.items ?? const <MediaItem>[]) itemIdOf(t.type, t.id)]);
        _removable
          ..clear()
          ..addAll(saved.removable);
      });
      showVxSnackOn(
        messenger,
        inList ? 'Retiré de « ${widget.list.title} »' : 'Ajouté à « ${widget.list.title} »',
        icon: inList ? Icons.remove_circle_outline_rounded : Icons.check_rounded,
      );
    } catch (error) {
      if (mounted) setState(() => inList ? _inList.add(id) : _inList.remove(id));
      showVxSnackOn(messenger, errorText(error, 'Impossible de modifier la liste.'), icon: Icons.error_outline_rounded);
    } finally {
      if (mounted) setState(() => _busy.remove(id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final query = _query;
    final filters = _filters;
    final kinds = switch (widget.list.titleType) {
      ListTitleType.all => const [SearchKind.all, SearchKind.movie, SearchKind.tv],
      ListTitleType.tv => const [SearchKind.tv],
      ListTitleType.movie => const [SearchKind.movie],
    };
    FutureProvider<Paged<MediaItem>> page(int p) => addTitlesPageProvider((query, filters, p));

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            VxPageHeader(
              title: 'Ajouter des titres',
              back: true,
              search: VxSearchField(
                controller: _search,
                fontSize: layout.size(16, tv: 24),
                hintText: switch (widget.list.titleType) {
                  ListTitleType.all => 'Rechercher un film, une série…',
                  ListTitleType.tv => 'Rechercher une série…',
                  ListTitleType.movie => 'Rechercher un film…',
                },
                onChanged: _onChanged,
                onClear: _clear,
              ),
              actions: [
                SearchFilterButton(
                  filters: _filters,
                  onChanged: (value) => setState(() => _filters = value),
                  kinds: kinds,
                  withRating: true,
                ),
                SearchSortButton(
                  filters: _filters,
                  withText: query.isNotEmpty,
                  onChanged: (value) => setState(() => _filters = value),
                  withRating: true,
                ),
              ],
            ),
            Expanded(
              child: PagedBuilder<MediaItem>(
                key: ValueKey((query, filters)),
                page: page,
                builder: (context, pages, nearEnd) {
                  if (pages.error case final error?) {
                    return ErrorPanel(error: error, onRetry: () => ref.invalidate(page(1)));
                  }
                  if (pages.loaded == 0) return const Center(child: CircularProgressIndicator());
                  final seen = <TitleRef>{};
                  final items = [
                    for (final item in pages.items)
                      if (widget.list.titleType.takes(item.type) && seen.add((type: item.type, id: item.id))) item,
                  ];
                  if (items.isEmpty) {
                    return const EmptyState(
                      icon: Icons.search_off_rounded,
                      title: 'Aucun résultat',
                      message: 'Aucun titre ne correspond à cette recherche ou à ces filtres.',
                    );
                  }
                  return ListView.separated(
                    padding: pageContentPadding(context),
                    itemCount: items.length + 1,
                    separatorBuilder: (_, i) => i < items.length - 1
                        ? const Divider(height: 1, thickness: 1, color: VxColors.line)
                        : const SizedBox.shrink(),
                    itemBuilder: (context, i) {
                      if (i == items.length) return PagedFooter(pages: pages, page: page);
                      nearEnd(i, items.length);
                      final item = items[i];
                      final id = itemIdOf(item.type, item.id);
                      return _AddRow(
                        item: item,
                        inList: _inList.contains(id),
                        canRemove: _removable.contains(id),
                        busy: _busy.contains(id),
                        autofocus: i == 0 && DeviceInfo.isTv,
                        onToggle: () => _toggle(item),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AddRow extends StatelessWidget {
  const _AddRow({
    required this.item,
    required this.inList,
    required this.canRemove,
    required this.busy,
    required this.onToggle,
    this.autofocus = false,
  });

  final MediaItem item;
  final bool inList;
  final bool canRemove;
  final bool busy;
  final VoidCallback onToggle;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final detail = [item.type == MediaType.movie ? 'Film' : 'Série', ?item.released].join(' · ');
    final rating = item.shownRating;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: layout.space(VxSpace.xs)),
      child: Row(
        children: [
          Expanded(
            child: VxFocusable(
              autofocus: autofocus,
              borderRadius: layout.size(VxRadius.button, tv: VxRadius.buttonTv),
              semanticLabel: '${item.title}, $detail${inList ? ', dans la liste' : ''}',
              onPressed: () => context.push(titlePath(item.type, item.id)),
              child: Row(
                children: [
                  PosterThumb(url: item.posterUrl, width: layout.size(56, tv: 88), seed: item.id),
                  SizedBox(width: layout.space(VxSpace.m)),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: VxText.body(layout.bodySize, weight: FontWeight.w700),
                        ),
                        SizedBox(height: layout.space(VxSpace.xxs)),
                        Text(detail, style: VxText.body(layout.captionSize, color: VxColors.textSecondary)),
                        if (rating != null) ...[
                          SizedBox(height: layout.space(VxSpace.xxs)),
                          RatingLabel(
                            site: rating.$1,
                            value: rating.$2.value,
                            fontSize: layout.captionSize,
                            color: VxColors.textSecondary,
                            logoMaxWidth: layout.size(26, tv: 40),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          SizedBox(width: layout.space(VxSpace.s)),
          VxIconAction(
            icon: inList ? Icons.check_rounded : Icons.add_rounded,
            label: inList ? (canRemove ? 'Retirer ${item.title} de la liste' : '${item.title} est dans la liste') : 'Ajouter ${item.title}',
            active: inList,
            dense: true,
            onPressed: busy || (inList && !canRemove) ? null : onToggle,
          ),
        ],
      ),
    );
  }
}

/// « Créer une liste » or « Modifier la liste » (`/lists/new`, `/lists/:id/edit`), like another
/// app's (developer's request, 15/12/2026): « BANNIÈRE » (automatic, or the backdrop of a chosen
/// title, the pencil to change it), « NOM », « DESCRIPTION », « TYPE DE TITRE » (« Les deux »,
/// « Séries TV », « Films »), « Autoriser les ajouts de tous »; the tick at the top right saves.
/// Changing a list also shows its titles in order (« monter », « descendre », « retirer » buttons
/// rather than drag and drop: they work with a remote). [item] (`movie:550`): a title to start
/// with (« Ajouter à une liste » → « Nouvelle liste »). « À voir » is not edited here.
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

  /// The banner (developer's request, 15/12/2026): automatic, an image of a movie or a series
  /// ([_banner] `movie:550` and [_bannerImage] its TMDb path), or a photo imported ([_bannerPng]
  /// framed now, or [_imported] already on the list). [_bannerUrl]: the picture shown.
  String? _banner;
  String? _bannerImage;
  String? _bannerUrl;
  Uint8List? _bannerPng;
  bool _imported = false;
  bool _wasImported = false;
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
        _banner = list.bannerItem;
        _bannerUrl = list.bannerUrl;
        _imported = _wasImported = list.bannerImported;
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

  void _move(int index, int delta) {
    final target = index + delta;
    if (target < 0 || target >= _items.length) return;
    setState(() => _items.insert(target, _items.removeAt(index)));
  }

  /// « Automatique », « Depuis un film ou une série » (then one of its images) or « Importer une
  /// photo » (then its framing, 1.8:1).
  Future<void> _chooseBanner() async {
    final current = _bannerPng != null || _imported
        ? 2
        : _banner != null
        ? 1
        : 0;
    final choice = await showVxChoice<int>(
      context,
      title: 'Bannière',
      options: [
        (0, 'Automatique'),
        (1, 'Depuis un film ou une série'),
        if (canChooseProfilePhoto) (2, 'Importer une photo'),
      ],
      selected: current,
    );
    if (choice == null || !mounted) return;
    switch (choice.$1) {
      case 0:
        setState(() {
          _banner = _bannerImage = _bannerUrl = null;
          _bannerPng = null;
          _imported = false;
        });
      case 1:
        final title = await pickTitle(context, title: 'Bannière : un film ou une série');
        if (title == null || !mounted) return;
        final image = await Navigator.of(context, rootNavigator: true).push<TitleImage>(
          MaterialPageRoute(builder: (_) => BannerImagePicker(title: title)),
        );
        if (image == null || !mounted) return;
        setState(() {
          _banner = itemIdOf(title.type, title.id);
          _bannerImage = image.path;
          _bannerUrl = image.url;
          _bannerPng = null;
          _imported = false;
        });
      case 2:
        final png = await chooseProfileImage(context, FramingShape.banner);
        if (png == null || !mounted) return;
        setState(() {
          _bannerPng = png;
          _banner = _bannerImage = _bannerUrl = null;
          _imported = false;
        });
    }
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    if (title.isEmpty) {
      showVxSnack(context, 'Donnez un nom à la liste.', icon: Icons.info_outline_rounded);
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
              banner: _banner,
              bannerImage: _bannerImage,
            )
          : await repository.createList(
              title: title,
              description: description.isEmpty ? null : description,
              items: items,
              banner: _banner,
              bannerImage: _bannerImage,
            );
      // The photo imported, sent once the list exists; « Automatique »: the old one removed.
      if (_bannerPng case final png?) {
        await repository.uploadListBanner(saved.id, png);
      } else if (_wasImported && !_imported && _banner == null) {
        await repository.deleteListBanner(saved.id);
      }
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
    final pageTitle = _editing ? 'Modifier la liste' : 'Créer une liste';
    if (!_loaded) {
      return NetworkPage(
        title: pageTitle,
        children: [NetworkLoading(error: _error, onRetry: _load)],
      );
    }
    final fieldGap = layout.size(24, tv: 36);
    final fieldStyle = VxText.body(layout.size(16, tv: 26));
    final kept = _items;
    final automatic = [
      for (final item in kept) ?(item.backdropUrl ?? item.posterUrl),
    ];
    return NetworkPage(
      title: pageTitle,
      actions: [
        VxConfirmButton(
          label: _editing ? 'Enregistrer' : 'Créer la liste',
          loading: _saving,
          onPressed: _title.text.trim().isEmpty ? null : _save,
        ),
      ],
      children: [
        _EditorField(
          label: 'Bannière',
          child: AspectRatio(
            aspectRatio: ListCardFrame.aspectRatio * 1.3,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (_bannerPng case final png?)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(layout.size(VxRadius.card, tv: VxRadius.cardTv)),
                    child: Image.memory(png, fit: BoxFit.cover),
                  )
                else if (_bannerUrl != null || automatic.isNotEmpty)
                  SlantedImages(urls: _bannerUrl != null ? [_bannerUrl!] : automatic)
                else
                  Container(
                    decoration: BoxDecoration(
                      color: VxColors.field,
                      borderRadius: BorderRadius.circular(layout.size(VxRadius.card, tv: VxRadius.cardTv)),
                    ),
                    alignment: Alignment.center,
                    child: Text('Automatique', style: VxText.body(layout.size(17, tv: 26))),
                  ),
                Positioned(
                  right: layout.space(VxSpace.s),
                  bottom: layout.space(VxSpace.s),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: VxColors.background,
                      borderRadius: BorderRadius.circular(layout.size(14, tv: 22)),
                    ),
                    child: VxHeaderAction(
                      icon: Icons.edit_rounded,
                      label: _banner == null && _bannerPng == null && !_imported
                          ? 'Bannière : automatique. Changer'
                          : 'Changer la bannière',
                      onPressed: _chooseBanner,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        SizedBox(height: fieldGap),
        _EditorField(
          label: 'Nom',
          child: TextField(
            controller: _title,
            maxLength: 100,
            autofocus: !_editing && !layout.isLarge,
            textCapitalization: TextCapitalization.sentences,
            style: fieldStyle,
            decoration: _editorDecoration(context, hint: 'Ma liste'),
            onChanged: (_) => setState(() {}),
          ),
        ),
        SizedBox(height: fieldGap),
        _EditorField(
          label: 'Description',
          child: TextField(
            controller: _description,
            minLines: 3,
            maxLines: 6,
            maxLength: 1000,
            textCapitalization: TextCapitalization.sentences,
            style: fieldStyle,
            decoration: _editorDecoration(context, hint: '(facultatif)', counter: true),
          ),
        ),
        SizedBox(height: fieldGap),
        if (_editing && kept.isNotEmpty) ...[
          SectionHeader(titleCount(kept.length), padding: EdgeInsets.only(bottom: layout.titleGap)),
          Padding(
            padding: EdgeInsets.only(bottom: layout.space(VxSpace.s)),
            child: Text(
              'Rangez les titres dans l’ordre de votre choix avec « Monter » et « Descendre » : le premier est le '
              'numéro 1.',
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
        ],
      ],
    );
  }
}

/// The images of a movie or a series to choose its banner from (developer's request, 15/12/2026):
/// its usual backdrop first, then TMDb's other backdrops (`GET /catalog/{type}/{id}/images`). A
/// press gives the image back.
class BannerImagePicker extends ConsumerWidget {
  const BannerImagePicker({super.key, required this.title});

  final MediaItem title;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = Layout.of(context);
    final images = ref.watch(titleImagesProvider((title.type, title.id)));
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            VxPageHeader(title: title.title, back: true),
            Expanded(
              child: AsyncView(
                value: images,
                onRetry: () => ref.invalidate(titleImagesProvider((title.type, title.id))),
                data: (images) {
                  final fallback = images.defaults[ArtworkKind.backdrop];
                  final all = [
                    ?fallback,
                    for (final image in images.images[ArtworkKind.backdrop]!)
                      if (image.path != fallback?.path) image,
                  ];
                  if (all.isEmpty) {
                    return const EmptyState(
                      icon: Icons.image_not_supported_outlined,
                      title: 'Aucune image',
                      message: 'Ce titre n’a pas d’image de fond. Choisissez-en un autre.',
                    );
                  }
                  return FocusTraversalGroup(
                    policy: vxTraversalPolicy,
                    child: GridView.builder(
                      padding: EdgeInsets.fromLTRB(layout.gutter, 0, layout.gutter, pageBottomPadding(context)),
                      gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                        maxCrossAxisExtent: layout.isLarge ? layout.tv(480) : (layout.isPhone ? 220.0 : 280.0),
                        childAspectRatio: ListCardFrame.aspectRatio,
                        crossAxisSpacing: layout.cardGap,
                        mainAxisSpacing: layout.cardGap,
                      ),
                      itemCount: all.length,
                      itemBuilder: (context, i) => VxFocusable(
                        autofocus: i == 0,
                        borderRadius: layout.size(VxRadius.card, tv: VxRadius.cardTv),
                        semanticLabel: 'Image ${i + 1}',
                        onPressed: () => Navigator.of(context).pop(all[i]),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(layout.size(VxRadius.card, tv: VxRadius.cardTv)),
                          child: NetImage(url: all[i].url, seed: title.id + i),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A field's name in small capitals above it (« NOM »), then the field: like « Modifier le
/// profil ».
class _EditorField extends StatelessWidget {
  const _EditorField({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          label.toUpperCase(),
          style: VxText.body(layout.size(13, tv: 20), weight: FontWeight.w500, color: VxColors.textSecondary),
        ),
        SizedBox(height: layout.size(8, tv: 12)),
        child,
      ],
    );
  }
}

/// A filled field without a border, green when it has the focus (like « Modifier le profil »).
InputDecoration _editorDecoration(BuildContext context, {String? hint, bool counter = false}) {
  final layout = Layout.of(context);
  final radius = BorderRadius.circular(layout.size(VxRadius.button, tv: VxRadius.buttonTv));
  OutlineInputBorder border([Color? color]) => OutlineInputBorder(
    borderRadius: radius,
    borderSide: color == null ? BorderSide.none : BorderSide(color: color, width: layout.size(1.5, tv: 2.5)),
  );
  return InputDecoration(
    filled: true,
    fillColor: VxColors.field,
    hintText: hint,
    hintStyle: VxText.body(layout.size(16, tv: 26), color: VxColors.textMuted),
    counterText: counter ? null : '',
    contentPadding: EdgeInsets.symmetric(horizontal: layout.size(16, tv: 24), vertical: layout.size(14, tv: 22)),
    border: border(),
    enabledBorder: border(),
    disabledBorder: border(),
    focusedBorder: border(VxColors.accent),
  );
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
