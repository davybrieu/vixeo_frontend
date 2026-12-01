import 'package:material_ui/material_ui.dart';

import '../design.dart';
import '../device/layout.dart';
import '../theme.dart';
import 'focus_navigation.dart';
import 'focusable.dart';

/// Row of filter chips under a page header (Recherche, À voir, Avis): scrolls sideways, with the
/// page's side margins and room for the focus zoom on TV (docs/charte-graphique.md).
class FilterBar extends StatelessWidget {
  const FilterBar({super.key, required this.child});

  final Widget child;

  /// Between two chips: 8 on phones, 14 on TV.
  static double gapOf(Layout layout) => layout.size(8, tv: 14);

  /// A row of chips, [gapOf] apart.
  static Widget chips(Layout layout, List<Widget> chips) => Row(
    children: [
      for (final (i, chip) in chips.indexed) ...[if (i > 0) SizedBox(width: gapOf(layout)), chip],
    ],
  );

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    return FocusTraversalGroup(
      policy: vxTraversalPolicy,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        padding: EdgeInsets.symmetric(horizontal: layout.gutter, vertical: layout.size(4, tv: 10)),
        child: child,
      ),
    );
  }
}

/// Chip of the filter bar: selected = green tint; [dropdown] adds an arrow (opens a list).
class FilterChipButton extends StatelessWidget {
  const FilterChipButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.semanticLabel,
    this.selected = false,
    this.dropdown = false,
    this.outlined = true,
    this.icon,
    this.autofocus = false,
  });

  final String label;
  final String? semanticLabel;
  final VoidCallback? onPressed;
  final bool selected;
  final bool dropdown;
  final bool outlined;
  final IconData? icon;

  /// Takes the focus on arrival (TV).
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final large = layout.isLarge;
    final height = large ? layout.tv(60) : 36.0;
    final color = selected ? VxColors.accent : (onPressed == null ? VxColors.textMuted : VxColors.text);
    final iconSize = large ? layout.tv(28) : 18.0;

    return Semantics(
      selected: selected,
      child: VxFocusable(
        borderRadius: height / 2,
        autofocus: autofocus,
        semanticLabel: semanticLabel ?? label,
        onPressed: onPressed ?? () {},
        // The label above is read once (not twice with the text below).
        child: ExcludeSemantics(
          child: Container(
            height: height,
            padding: EdgeInsets.symmetric(horizontal: large ? layout.tv(26) : 14),
            decoration: BoxDecoration(
              color: selected ? VxColors.accent.withValues(alpha: 0.14) : Colors.transparent,
              border: selected || !outlined ? null : Border.all(color: VxColors.lineStrong),
              borderRadius: BorderRadius.circular(height / 2),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: iconSize, color: color),
                  SizedBox(width: large ? layout.tv(8) : 6),
                ],
                Text(
                  label,
                  style: VxText.body(
                    large ? layout.tv(24) : 14,
                    weight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: color,
                  ),
                ),
                if (dropdown) ...[
                  SizedBox(width: large ? layout.tv(4) : 2),
                  Icon(Icons.expand_more_rounded, size: iconSize, color: color),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
