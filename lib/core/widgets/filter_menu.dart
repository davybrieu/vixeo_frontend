import 'package:material_ui/material_ui.dart';

import 'choice.dart';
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

/// « Filtrer »: [items], then « Réinitialiser les filtres » when [onReset] is given (a filter is on).
Future<void> showFilterMenu(BuildContext context, {required List<FilterMenuItem> items, VoidCallback? onReset}) async {
  final choice = await showVxChoice<int>(
    context,
    title: 'Filtrer',
    options: [
      for (final (i, item) in items.indexed) (i, '${item.label} : ${item.value}'),
      if (onReset != null) (-1, 'Réinitialiser les filtres'),
    ],
    selected: null,
  );
  final index = choice?.$1;
  if (index == null || !context.mounted) return;
  if (index == -1) {
    onReset?.call();
  } else {
    await items[index].onPressed();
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
