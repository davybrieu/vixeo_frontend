import 'package:material_ui/material_ui.dart';

import '../device/layout.dart';
import 'chips.dart';
import 'focus_navigation.dart';

/// Tabs of a page: « Pour toi » / « Abonnements » of the « Fil d'actualité », the five tabs of a
/// profile page, « Affiches » / « Arrière-plans » / « Logos », « Tous » / « Abonnements » of the
/// comments. **The same chips everywhere, those of the days of « Sorties »** (developer's request,
/// 02/12/2026): [FilterChipButton]s side by side ([FilterBar.gapOf] apart), the selected one green;
/// they scroll sideways when they don't fit. A press (or OK with the remote) changes the tab; each
/// tab is read « Pour toi, onglet 1 sur 2 », selected or not.
///
/// Flutter: a widget without state of its own (like a Vue component with a `v-model`): the page
/// keeps [selected] and changes it in [onSelected]. The page gives its own side margins.
class VxTabs extends StatelessWidget {
  const VxTabs({
    super.key,
    required this.labels,
    required this.selected,
    required this.onSelected,
    this.autofocus = false,
  });

  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelected;

  /// The selected tab takes the focus on arrival (TV), when nothing above it does.
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    return FocusTraversalGroup(
      policy: vxTraversalPolicy,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        child: FilterBar.chips(layout, [
          for (final (i, label) in labels.indexed)
            FilterChipButton(
              label: label,
              selected: i == selected,
              autofocus: autofocus && i == selected,
              semanticLabel: '$label, onglet ${i + 1} sur ${labels.length}',
              onPressed: () => onSelected(i),
            ),
        ]),
      ),
    );
  }
}
