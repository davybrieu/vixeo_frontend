import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design.dart';
import '../../core/device/layout.dart';
import '../../core/theme.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/focus_navigation.dart';
import '../../core/widgets/focusable.dart';
import '../../core/widgets/page_header.dart';
import 'avatars.dart';
import 'covers.dart';

// « Choisir dans la liste » of « Modifier le profil » (developer's request, 30/11/2026): a press
// on the avatar or on the cover offers the person's own image or one of the catalog's, chosen on a
// page of its own (never in a window). The page gives back what was chosen.
//
// Flutter: the pages are pushed over the editor like the framing page (`Navigator.push`), and
// `Navigator.pop(id)` gives the editor its answer, as `await`ing a dialog would.

/// The avatars of the catalog, by license: the one chosen, or null when the page is left.
Future<String?> pickAvatar(BuildContext context, {String? selected}) => Navigator.of(
  context,
  rootNavigator: true,
).push<String>(MaterialPageRoute(builder: (_) => AvatarPickerScreen(selected: selected)));

/// The covers of the catalog, by style: the one chosen, or null when the page is left.
Future<String?> pickCover(BuildContext context, {String? selected}) => Navigator.of(
  context,
  rootNavigator: true,
).push<String>(MaterialPageRoute(builder: (_) => CoverPickerScreen(selected: selected)));

/// « Choisir un avatar »: the avatars of the catalog by license, round; the one chosen has a green
/// ring and the focus on arrival. A press chooses and goes back.
class AvatarPickerScreen extends ConsumerWidget {
  const AvatarPickerScreen({super.key, this.selected});

  final String? selected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalog = ref.watch(avatarCatalogProvider);
    return _PickerPage(
      title: 'Choisir un avatar',
      body: AsyncView(
        value: catalog,
        onRetry: () => ref.invalidate(avatarCatalogProvider),
        data: (licenses) => _PickerList(
          children: [
            for (final (i, license) in licenses.indexed)
              _Group(
                name: license.name,
                first: i == 0,
                children: [
                  for (final (j, avatar) in license.avatars.indexed)
                    _AvatarChoice(
                      avatar: avatar,
                      selected: avatar.id == selected,
                      // The one chosen, else the first one (TV: something has the focus).
                      autofocus: _hasAvatar(licenses, selected) ? avatar.id == selected : i == 0 && j == 0,
                      onPressed: () => Navigator.of(context).pop(avatar.id),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  static bool _hasAvatar(List<AvatarLicense> licenses, String? id) =>
      id != null && licenses.any((l) => l.avatars.any((a) => a.id == id));
}

/// « Choisir une couverture »: the covers of the catalog by style, 3:1; the one chosen has a green
/// ring and the focus on arrival. A press chooses and goes back.
class CoverPickerScreen extends ConsumerWidget {
  const CoverPickerScreen({super.key, this.selected});

  final String? selected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalog = ref.watch(coverCatalogProvider);
    return _PickerPage(
      title: 'Choisir une couverture',
      body: AsyncView(
        value: catalog,
        onRetry: () => ref.invalidate(coverCatalogProvider),
        data: (styles) {
          final known = selected != null && styles.any((s) => s.covers.any((c) => c.id == selected));
          return _PickerList(
            children: [
              for (final (i, style) in styles.indexed)
                _Group(
                  name: style.name,
                  first: i == 0,
                  // Two in a row on a phone, three elsewhere.
                  columns: Layout.of(context).isPhone ? 2 : 3,
                  children: [
                    for (final (j, cover) in style.covers.indexed)
                      _CoverChoice(
                        cover: cover,
                        selected: cover.id == selected,
                        autofocus: known ? cover.id == selected : i == 0 && j == 0,
                        onPressed: () => Navigator.of(context).pop(cover.id),
                      ),
                  ],
                ),
            ],
          );
        },
      ),
    );
  }
}

/// The page: the header of every page (back arrow, title), then [body].
class _PickerPage extends StatelessWidget {
  const _PickerPage({required this.title, required this.body});

  final String title;
  final Widget body;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          VxPageHeader(title: title, back: true, onBack: () => Navigator.of(context).maybePop()),
          Expanded(child: body),
        ],
      ),
    ),
  );
}

/// The groups in a column of reading width (720, TV 1200), at the page's margins.
class _PickerList extends StatelessWidget {
  const _PickerList({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    return ListView(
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
  }
}

/// A license or a style: its name in small capitals, then its images, [columns] in a row (or as
/// many as fit when null).
class _Group extends StatelessWidget {
  const _Group({required this.name, required this.children, this.first = false, this.columns});

  final String name;
  final List<Widget> children;
  final bool first;
  final int? columns;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final gap = layout.size(12, tv: 20);
    final columns = this.columns;
    return Padding(
      padding: EdgeInsets.only(top: first ? 0 : layout.sectionGap),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            name.toUpperCase(),
            style: VxText.body(layout.captionSize, weight: FontWeight.w600, color: VxColors.textSecondary),
          ),
          SizedBox(height: layout.titleGap),
          FocusTraversalGroup(
            policy: vxTraversalPolicy,
            child: columns == null
                ? Wrap(spacing: gap, runSpacing: gap, children: children)
                : LayoutBuilder(
                    builder: (context, constraints) {
                      final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
                      return Wrap(
                        spacing: gap,
                        runSpacing: gap,
                        children: [for (final child in children) SizedBox(width: width, child: child)],
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _AvatarChoice extends StatelessWidget {
  const _AvatarChoice({required this.avatar, required this.selected, required this.autofocus, required this.onPressed});

  final AvatarDef avatar;
  final bool selected;
  final bool autofocus;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final size = layout.size(64, tv: 110);
    final ring = layout.size(3, tv: 5);
    return VxFocusable(
      autofocus: autofocus,
      borderRadius: size,
      focusScale: 1.08,
      semanticLabel: '${avatar.name}${selected ? ', choisi' : ''}',
      onPressed: onPressed,
      child: Container(
        padding: EdgeInsets.all(ring),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: selected ? VxColors.accent : Colors.transparent, width: ring),
        ),
        child: AvatarTile(avatarId: avatar.id, initial: '?', size: size, radius: size / 2),
      ),
    );
  }
}

class _CoverChoice extends StatelessWidget {
  const _CoverChoice({required this.cover, required this.selected, required this.autofocus, required this.onPressed});

  final CoverDef cover;
  final bool selected;
  final bool autofocus;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final radius = layout.size(VxRadius.button, tv: VxRadius.buttonTv);
    final ring = layout.size(3, tv: 5);
    return VxFocusable(
      autofocus: autofocus,
      borderRadius: radius + ring,
      focusScale: 1.04,
      semanticLabel: 'Couverture ${cover.name}${selected ? ', choisie' : ''}',
      onPressed: onPressed,
      child: Container(
        padding: EdgeInsets.all(ring),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius + ring),
          border: Border.all(color: selected ? VxColors.accent : Colors.transparent, width: ring),
        ),
        child: AspectRatio(
          aspectRatio: coverAspectRatio,
          child: ProfileCover(coverId: cover.id, borderRadius: radius),
        ),
      ),
    );
  }
}
