import 'package:material_ui/material_ui.dart';

import '../device/layout.dart';
import '../theme.dart';
import 'choice.dart';
import 'focusable.dart';
import 'page_header.dart';

// The same filters and order on every page that has them (developer's request, 09/12/2026): two
// icons at the top right of the page, « Filtrer » (green when a filter is on) and « Trier ».
// « Filtrer » opens the list of the filters with their value (« Genre : Drame »); a press opens
// that filter's own choice (a list, a two-thumb slider…). « Trier » opens the orders offered.

/// A line of « Filtrer »: [label] and its [value] now; [onPressed] opens its own choice.
@immutable
class FilterMenuItem {
  const FilterMenuItem(this.label, this.value, this.onPressed);

  final String label;
  final String value;
  final Future<void> Function() onPressed;
}

/// « Filtrer »: the lines of [items], then « Réinitialiser les filtres » when [onReset] gives an
/// action (a filter is on). **The menu stays open** (developer's request, 09/12/2026): a line opens
/// its own choice over it, then the menu shows the new values ([items] and [onReset] are read
/// again); « Réinitialiser » too. Only Retour or a tap outside closes it.
Future<void> showFilterMenu(
  BuildContext context, {
  required List<FilterMenuItem> Function() items,
  VoidCallback? Function()? onReset,
}) {
  final layout = Layout.of(context);
  final large = !layout.isPhone;
  final sheet = _FilterSheet(items: items, onReset: onReset, large: large);
  if (!large) {
    return showModalBottomSheet<void>(
      useRootNavigator: true,
      context: context,
      backgroundColor: VxColors.surface,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.7),
        child: sheet,
      ),
    );
  }
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => Dialog(
      backgroundColor: VxColors.surface,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: layout.isLarge ? layout.tv(620) : 420,
          maxHeight: MediaQuery.sizeOf(dialogContext).height * 0.8,
        ),
        child: sheet,
      ),
    ),
  );
}

class _FilterSheet extends StatefulWidget {
  const _FilterSheet({required this.items, required this.onReset, required this.large});

  final List<FilterMenuItem> Function() items;
  final VoidCallback? Function()? onReset;
  final bool large;

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  /// The line whose choice was just made: it keeps the focus (TV).
  int _last = 0;

  Future<void> _open(int index, FilterMenuItem item) async {
    _last = index;
    await item.onPressed();
    // The page has its new filters: the menu shows them, still open.
    if (mounted) setState(() {});
  }

  void _reset(VoidCallback reset) {
    reset();
    setState(() => _last = 0);
  }

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final s = layout.isLarge ? layout.tv(1) * 1.6 : 1.0;
    final items = widget.items();
    final reset = widget.onReset?.call();
    Widget line(String label, {required VoidCallback onPressed, bool autofocus = false, bool accent = false}) =>
        VxFocusable(
          key: ValueKey(label),
          autofocus: autofocus,
          borderRadius: 12 * s,
          semanticLabel: label,
          onPressed: onPressed,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 12 * s, vertical: 13 * s),
            child: Row(
              children: [
                Expanded(
                  child: Text(label, style: VxText.body(16 * s, color: accent ? VxColors.accent : VxColors.text)),
                ),
                if (!accent) Icon(Icons.chevron_right_rounded, size: 22 * s, color: VxColors.textMuted),
              ],
            ),
          ),
        );
    return ListView(
      shrinkWrap: true,
      padding: EdgeInsets.fromLTRB(12 * s, 0, 12 * s, 16 * s),
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(12 * s, widget.large ? 20 * s : 0, 12 * s, 12 * s),
          child: Text('Filtrer', style: VxText.title(20 * s)),
        ),
        for (final (i, item) in items.indexed)
          line(
            '${item.label} : ${item.value}',
            autofocus: i == _last.clamp(0, items.length - 1),
            onPressed: () => _open(i, item),
          ),
        if (reset != null) line('Réinitialiser les filtres', accent: true, onPressed: () => _reset(reset)),
      ],
    );
  }
}

/// « Filtrer » at the top right of a page: green when a filter is on.
class FilterAction extends StatelessWidget {
  const FilterAction({super.key, required this.active, required this.onPressed});

  final bool active;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => VxHeaderAction(
    icon: Icons.tune_rounded,
    label: active ? 'Filtrer, filtres actifs' : 'Filtrer',
    active: active,
    onPressed: onPressed,
  );
}

/// « Trier » at the top right of a page, with the order now ([current]); green when it isn't the
/// default one.
class SortAction extends StatelessWidget {
  const SortAction({super.key, required this.current, required this.active, required this.onPressed});

  final String current;
  final bool active;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) =>
      VxHeaderAction(icon: Icons.sort_rounded, label: 'Trier : $current', active: active, onPressed: onPressed);
}

/// « Trier » opened: [options] (value, label), [selected] checked; the order chosen, or null.
Future<T?> showSortMenu<T>(BuildContext context, {required List<(T, String)> options, required T selected}) async {
  final choice = await showVxChoice<T>(context, title: 'Trier par', options: options, selected: selected);
  return choice?.$1;
}
