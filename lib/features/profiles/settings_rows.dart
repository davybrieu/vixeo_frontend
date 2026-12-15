import 'package:material_ui/material_ui.dart';

import '../../core/design.dart';
import '../../core/device/layout.dart';
import '../../core/theme.dart';
import '../../core/widgets/focusable.dart';

// The settings pages (developer's request, 30/11/2026: « comme Apple ou l’appli Bingers »):
// groups of rows on a rounded background, each group with its title in small capitals above it
// and, if needed, a sentence under it; each row with a colored icon, its name, its value in grey
// and a chevron, or a switch. Used by « Paramètres », « Lecture », « Notifications », « Mon
// compte », « Appareils connectés », « Rangées de l’accueil » and « Modifier le profil ».

/// Colors of the settings' icons, like iOS: a colored tile with a white icon. The only place
/// where colors other than the green of the charter are used.
abstract final class SettingsColors {
  static const blue = Color(0xFF0A84FF);
  static const green = Color(0xFF30C46C);
  static const red = Color(0xFFFF453A);
  static const orange = Color(0xFFFF9F0A);
  static const purple = Color(0xFFBF5AF2);
  static const indigo = Color(0xFF5E5CE6);
  static const pink = Color(0xFFFF375F);
  static const teal = Color(0xFF32ADE6);
  static const gray = Color(0xFF8E8E93);
}

/// A row of a [SettingsGroup]: its [icon] decides where the line between two rows starts (under
/// the name, like iOS).
abstract interface class SettingsRow {
  IconData? get icon;
}

/// A group of settings: its [title] in small capitals, the rows on a rounded background with a
/// thin line between two of them, then a [footer] sentence that explains them. 24 (TV 36) before
/// the next group, nothing after the [last] one. Compact (developer's request, 01/12/2026: the
/// texts and the margins were too big).
class SettingsGroup extends StatelessWidget {
  const SettingsGroup({super.key, this.title, required this.children, this.footer, this.last = false});

  final String? title;
  final List<Widget> children;
  final String? footer;
  final bool last;

  /// From the edges of the group to what its rows show; the title and the footer start there too.
  static double insetOf(Layout layout) => layout.size(14, tv: 24);

  /// Between two groups.
  static double gapOf(Layout layout) => layout.space(VxSpace.l);

  /// Corners of the group (and of the focus ring of its rows).
  static double radiusOf(Layout layout) => layout.size(VxRadius.card, tv: VxRadius.cardTv);

  // An Object, not a Widget: `is` only promotes to a subtype of the declared type.
  static bool _hasIcon(Object row) => row is SettingsRow && row.icon != null;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final inset = insetOf(layout);
    return Padding(
      padding: EdgeInsets.only(bottom: last ? 0 : gapOf(layout)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null)
            Padding(
              padding: EdgeInsets.fromLTRB(inset, 0, inset, layout.space(VxSpace.xs)),
              child: Semantics(
                header: true,
                child: Text(
                  title!.toUpperCase(),
                  style: VxText.body(
                    layout.size(12, tv: 18),
                    weight: FontWeight.w600,
                    color: VxColors.textMuted,
                  ).copyWith(letterSpacing: 0.6),
                ),
              ),
            ),
          DecoratedBox(
            decoration: BoxDecoration(color: VxColors.grouped, borderRadius: BorderRadius.circular(radiusOf(layout))),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, row) in children.indexed) ...[
                  if (i > 0)
                    Padding(
                      // Under the name of the row below (after its icon), to the right edge.
                      padding: EdgeInsets.only(left: inset + (_hasIcon(row) ? SettingsIcon.withGapOf(layout) : 0)),
                      child: const SizedBox(height: 1, child: ColoredBox(color: VxColors.line)),
                    ),
                  row,
                ],
              ],
            ),
          ),
          if (footer != null)
            Padding(
              padding: EdgeInsets.fromLTRB(inset, layout.space(VxSpace.xs), inset, 0),
              child: Text(
                footer!,
                style: VxText.body(layout.size(12.5, tv: 18), color: VxColors.textMuted, height: 1.35),
              ),
            ),
        ],
      ),
    );
  }
}

/// The colored tile of a setting, with its white icon.
class SettingsIcon extends StatelessWidget {
  const SettingsIcon(this.icon, {super.key, required this.color});

  final IconData icon;
  final Color color;

  static double sizeOf(Layout layout) => layout.size(26, tv: 44);

  /// The tile and the gap after it: where the name of the row starts.
  static double withGapOf(Layout layout) => sizeOf(layout) + layout.size(12, tv: 20);

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final size = sizeOf(layout);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(layout.size(7, tv: 12))),
      child: Icon(icon, size: layout.size(16, tv: 27), color: Colors.white),
    );
  }
}

/// The frame of a row: its height, its margins, its icon, then [content] and [trailing]. Pressed
/// (or OK on a remote) when [onPressed] is given, else not focusable (a value to read).
class _RowFrame extends StatelessWidget {
  const _RowFrame({
    required this.icon,
    required this.color,
    required this.content,
    required this.trailing,
    required this.onPressed,
    required this.semanticLabel,
    required this.autofocus,
    this.enabled = true,
    this.leading,
  });

  final IconData? icon;

  /// Instead of the colored tile of [icon] (a logo), the same size.
  final Widget? leading;
  final Color color;
  final Widget content;
  final Widget? trailing;
  final VoidCallback? onPressed;
  final String semanticLabel;
  final bool autofocus;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final inset = SettingsGroup.insetOf(layout);
    return VxFocusable(
      autofocus: autofocus,
      borderRadius: SettingsGroup.radiusOf(layout),
      focusScale: 1.02,
      semanticLabel: semanticLabel,
      onPressed: onPressed,
      child: ExcludeSemantics(
        child: Opacity(
          opacity: enabled ? 1 : 0.5,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: layout.size(44, tv: 76)),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: inset, vertical: layout.size(8, tv: 14)),
              child: Row(
                children: [
                  if (icon != null) ...[
                    leading == null
                        ? SettingsIcon(icon!, color: color)
                        : SizedBox.square(dimension: SettingsIcon.sizeOf(layout), child: leading),
                    SizedBox(width: SettingsIcon.withGapOf(layout) - SettingsIcon.sizeOf(layout)),
                  ],
                  Expanded(child: content),
                  if (trailing != null) ...[SizedBox(width: layout.size(10, tv: 16)), trailing!],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The name of a row, and the sentence under it.
class _RowTexts extends StatelessWidget {
  const _RowTexts({required this.title, this.subtitle, this.color = VxColors.text});

  final String title;
  final String? subtitle;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: VxText.body(layout.size(15, tv: 23), weight: FontWeight.w500, color: color, height: 1.3),
        ),
        if (subtitle != null && subtitle!.isNotEmpty) ...[
          SizedBox(height: layout.size(1, tv: 3)),
          Text(
            subtitle!,
            style: VxText.body(layout.size(12, tv: 18), color: VxColors.textSecondary, height: 1.35),
          ),
        ],
      ],
    );
  }
}

/// A setting that opens something (a page, a choice, a confirmation), or a value to read: its
/// icon, its [title] (and a [subtitle] under it), its [value] in grey on the right, then a chevron
/// when it can be pressed. [destructive]: its name in red, no chevron (delete, sign out). [busy]:
/// a spinner instead of the chevron, while what it started runs. [trailing]: instead of the
/// chevron (a badge). Screen readers say « title : value ».
class SettingsTile extends StatelessWidget implements SettingsRow {
  const SettingsTile({
    super.key,
    required this.title,
    this.icon,
    this.color = SettingsColors.gray,
    this.subtitle,
    this.value,
    this.onPressed,
    this.trailing,
    this.destructive = false,
    this.busy = false,
    this.autofocus = false,
    this.semanticLabel,
    this.leading,
  });

  @override
  final IconData? icon;
  final Color color;

  /// A logo instead of the colored tile of [icon] (which still sets where the line starts).
  final Widget? leading;
  final String title;
  final String? subtitle;
  final String? value;
  final VoidCallback? onPressed;
  final Widget? trailing;
  final bool destructive;
  final bool busy;
  final bool autofocus;

  /// Default: « title : value », then the subtitle.
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final value = this.value;
    final chevronSize = layout.size(20, tv: 32);
    final Widget? end = busy
        ? SizedBox.square(dimension: chevronSize, child: const CircularProgressIndicator(strokeWidth: 2.4))
        : trailing ??
              (onPressed != null && !destructive
                  ? Icon(Icons.chevron_right_rounded, size: chevronSize, color: VxColors.textMuted)
                  : null);
    return _RowFrame(
      icon: icon,
      color: color,
      leading: leading,
      autofocus: autofocus,
      onPressed: busy ? null : onPressed,
      semanticLabel:
          semanticLabel ??
          [
            value == null || value.isEmpty ? title : '$title : $value',
            if (subtitle != null && subtitle!.isNotEmpty) subtitle!,
          ].join('. '),
      content: value == null || value.isEmpty
          ? _RowTexts(title: title, subtitle: subtitle, color: destructive ? VxColors.dangerText : VxColors.text)
          : Row(
              children: [
                Expanded(flex: 3, child: _RowTexts(title: title, subtitle: subtitle)),
                SizedBox(width: layout.size(10, tv: 16)),
                Flexible(
                  flex: 2,
                  child: Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.right,
                    style: VxText.body(layout.size(14, tv: 21), color: VxColors.textSecondary),
                  ),
                ),
              ],
            ),
      trailing: end,
    );
  }
}

/// An on / off setting: the whole row is the switch (remote: OK toggles it). Screen readers say
/// the title then [onLabel] or [offLabel]. Without [onChanged], greyed and unchangeable.
class SettingsSwitchTile extends StatelessWidget implements SettingsRow {
  const SettingsSwitchTile({
    super.key,
    required this.title,
    required this.value,
    required this.onChanged,
    this.icon,
    this.color = SettingsColors.gray,
    this.subtitle,
    this.onLabel = 'activé',
    this.offLabel = 'désactivé',
    this.autofocus = false,
  });

  @override
  final IconData? icon;
  final Color color;
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final String onLabel;
  final String offLabel;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final enabled = onChanged != null;
    return Semantics(
      toggled: value,
      child: _RowFrame(
        icon: icon,
        color: color,
        autofocus: autofocus,
        enabled: enabled,
        onPressed: enabled ? () => onChanged!(!value) : null,
        semanticLabel: '$title, ${value ? onLabel : offLabel}',
        content: _RowTexts(title: title, subtitle: subtitle),
        // The row handles taps and the remote: the switch only shows the state.
        trailing: IgnorePointer(
          child: ExcludeFocus(
            child: Transform.scale(
              scale: layout.isLarge ? layout.tv(1.4) : 0.8,
              child: Switch(value: value, onChanged: enabled ? (_) {} : null),
            ),
          ),
        ),
      ),
    );
  }
}
