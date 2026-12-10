import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../design.dart';
import '../device/layout.dart';
import '../theme.dart';
import 'focusable.dart';

/// The top of every page (developer's request, 30/11/2026: the same header everywhere, like the
/// settings of iOS): on one line, the back arrow on the left ([back]: a page opened over another
/// one), the title just after it, and the page's [actions] on the right ([VxHeaderAction]). Then,
/// on the main pages, a search field and a filter bar (docs/charte-graphique.md, « En-tête de
/// page »): 8 above the line (TV 12), 16 before the field, 12 before the filters, 16 before the
/// content (×1.5 on TV). The arrow and the actions' icons line up on the page margins, and the
/// title is at the same height on every page, with or without the arrow.
class VxPageHeader extends StatelessWidget {
  const VxPageHeader({
    super.key,
    required this.title,
    this.search,
    this.filters,
    this.back = false,
    this.onBack,
    this.backAutofocus = false,
    this.actions = const [],
  });

  final String title;

  /// On the right of the title: [VxHeaderAction]s (« Nouvelle liste », « ⋮ »…).
  final List<Widget> actions;
  final Widget? search;
  final Widget? filters;

  /// The back arrow on the left of the title: a page opened over another one (« À voir » from the
  /// profile page). The tabs have none.
  final bool back;

  /// What the arrow does instead of going back (a page opened by a link, with nothing under it).
  final VoidCallback? onBack;

  /// The arrow takes the focus on arrival (TV: a page with nothing else to focus at its top).
  final bool backAutofocus;

  /// Widest search field on tablets and large screens.
  static double searchMaxWidth(Layout layout) => layout.isPhone ? double.infinity : layout.size(720, tv: 1100);

  /// Height of the title line: the back arrow's.
  static double barHeightOf(Layout layout) => VxBackButton.sizeOf(layout);

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    // The arrow and the icons are drawn in the middle of their buttons: the buttons go past the
    // page margins so that what is drawn is on them.
    final inset = VxBackButton.insetOf(layout);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(
            layout.gutter - (back ? inset : 0),
            layout.space(VxSpace.xs),
            layout.gutter - (actions.isEmpty ? 0 : inset),
            0,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: barHeightOf(layout)),
            child: Row(
              children: [
                if (back) ...[
                  VxBackButton(onPressed: onBack, autofocus: backAutofocus),
                  SizedBox(width: layout.space(VxSpace.xxs)),
                ],
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: VxText.title(layout.pageTitleSize),
                    ),
                  ),
                ),
                ...actions,
              ],
            ),
          ),
        ),
        if (search != null)
          Padding(
            padding: EdgeInsets.fromLTRB(layout.gutter, layout.space(VxSpace.m), layout.gutter, 0),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: searchMaxWidth(layout)),
              child: search,
            ),
          ),
        if (filters != null) ...[SizedBox(height: layout.space(VxSpace.s)), filters!],
        SizedBox(height: layout.space(VxSpace.m)),
      ],
    );
  }
}

/// Padding of the content under a [VxPageHeader] (grid, list): the page's side margins; on top,
/// only the room for the focus zoom on TV (the header already spaces it); at the bottom, 32 plus
/// what the tab bar covers.
EdgeInsets pageContentPadding(BuildContext context) {
  final layout = Layout.of(context);
  return EdgeInsets.fromLTRB(layout.gutter, layout.size(0, tv: 16), layout.gutter, pageBottomPadding(context));
}

/// Under the last element of a scrolling page: 32 (TV 48), plus what the phone's tab bar covers
/// (in the media padding), so nothing ends under it.
double pageBottomPadding(BuildContext context) =>
    Layout.of(context).space(VxSpace.xl) + MediaQuery.paddingOf(context).bottom;

/// The back arrow at the top of a page opened over another one: back, or to the home page.
/// Plain in a [VxPageHeader]; on a dark round [backdrop] over an image or a video ([VxFloatingBar],
/// the player).
class VxBackButton extends StatelessWidget {
  const VxBackButton({super.key, this.onPressed, this.autofocus = false, this.backdrop = false});

  /// What the button does instead of the usual back (the player has its own).
  final VoidCallback? onPressed;

  /// Takes the focus on arrival (TV: a page with nothing else at its top).
  final bool autofocus;

  /// On a dark round backdrop, readable over an image.
  final bool backdrop;

  /// The button (its touch area and its focus ring): 44 (TV 76).
  static double sizeOf(Layout layout) => layout.size(44, tv: 76);

  /// The arrow drawn in it, and the icons of [VxHeaderAction]: 24 (TV 40).
  static double iconSizeOf(Layout layout) => layout.size(24, tv: 40);

  /// From the edge of the button to its arrow.
  static double insetOf(Layout layout) => (sizeOf(layout) - iconSizeOf(layout)) / 2;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final size = sizeOf(layout);
    return VxFocusable(
      borderRadius: size / 2,
      semanticLabel: 'Retour',
      autofocus: autofocus,
      onPressed:
          onPressed ??
          () {
            final router = GoRouter.maybeOf(context);
            if (router == null) {
              Navigator.of(context).maybePop();
            } else if (router.canPop()) {
              router.pop();
            } else {
              router.go('/home');
            }
          },
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: backdrop ? const BoxDecoration(color: VxColors.scrim, shape: BoxShape.circle) : null,
        child: Icon(Icons.arrow_back_rounded, color: VxColors.text, size: iconSizeOf(layout)),
      ),
    );
  }
}

/// A button of a page's header, on the right of its title ([VxPageHeader.actions],
/// [VxFloatingBar.actions]): an icon, the same size as the back arrow, no text (its [label] is
/// read by screen readers). Green when [active] (« Cette semaine »), dimmed without [onPressed].
class VxHeaderAction extends StatelessWidget {
  const VxHeaderAction({
    super.key,
    this.icon,
    this.child,
    required this.label,
    required this.onPressed,
    this.active = false,
  }) : assert(icon != null || child != null);

  final IconData? icon;

  /// Drawn instead of [icon], in its place (the flag of « Où regarder »).
  final Widget? child;
  final String label;
  final VoidCallback? onPressed;
  final bool active;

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
        alignment: Alignment.center,
        child:
            child ??
            Icon(
              icon,
              size: VxBackButton.iconSizeOf(layout),
              color: active
                  ? VxColors.accent
                  : onPressed == null
                  ? VxColors.textMuted
                  : VxColors.text,
            ),
      ),
    );
  }
}

/// The buttons at the top of a page whose content scrolls under them, over an image (a title, a
/// person, a profile and its cover): back on the left ([back], or [leading] instead), [actions] on
/// the right ([VxHeaderAction]s), **always visible** (developer's request, 25/11/2026: the back
/// button stays when the page scrolls). Each sits on a dark round backdrop, readable over an image
/// or over text. Put it last in a `Stack` over the page, `Positioned(top: 0, left: 0, right: 0)`;
/// [padding]: where it sits (default: the page margins, 8 (TV 12) under the status bar, or under
/// the top of the page without [safeArea]). Taps between the buttons reach the page. Pages without
/// an image at their top use a [VxPageHeader] instead.
///
/// Flutter: like a `position: fixed` bar in CSS, a `Stack` draws its last child over the others,
/// and a `Positioned` child doesn't move when the list under it scrolls.
class VxFloatingBar extends StatelessWidget {
  const VxFloatingBar({
    super.key,
    this.back = true,
    this.backAutofocus = false,
    this.leading,
    this.actions = const [],
    this.padding,
    this.safeArea = true,
  });

  final bool back;

  /// Room to leave at the top of the page for the bar with its default [padding] (under the
  /// status bar).
  static double heightOf(Layout layout) => layout.space(VxSpace.xs) + VxBackButton.sizeOf(layout);

  /// The back button takes the focus on arrival (TV).
  final bool backAutofocus;

  /// Instead of the round back button (« Retour » with its word on a large screen).
  final Widget? leading;
  final List<Widget> actions;
  final EdgeInsets? padding;
  final bool safeArea;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final row = Padding(
      padding: padding ?? EdgeInsets.fromLTRB(layout.gutter, layout.space(VxSpace.xs), layout.gutter, 0),
      child: Row(
        children: [
          if (leading != null) leading! else if (back) VxBackButton(autofocus: backAutofocus, backdrop: true),
          const Spacer(),
          for (final (i, action) in actions.indexed) ...[
            if (i > 0) SizedBox(width: layout.space(VxSpace.xs)),
            DecoratedBox(
              decoration: const BoxDecoration(color: VxColors.scrim, shape: BoxShape.circle),
              child: action,
            ),
          ],
        ],
      ),
    );
    return safeArea ? SafeArea(bottom: false, child: row) : row;
  }
}

/// A page's confirming action (« Publier », « Enregistrer », « Continuer »: developer's request,
/// 10/12/2026, in place of the green button with a word): a round jade button with a tick, the
/// size of the back arrow's round buttons; [label] for screen readers. Faded while [onPressed] is
/// null, a small circle while [loading].
class VxConfirmButton extends StatelessWidget {
  const VxConfirmButton({super.key, required this.label, required this.onPressed, this.loading = false});

  final String label;
  final VoidCallback? onPressed;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final size = VxBackButton.sizeOf(layout);
    final enabled = onPressed != null && !loading;
    return VxFocusable(
      borderRadius: size / 2,
      semanticLabel: label,
      onPressed: enabled ? onPressed : null,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 150),
        opacity: onPressed == null && !loading ? 0.4 : 1,
        child: Container(
          width: size,
          height: size,
          decoration: const BoxDecoration(gradient: VxColors.accentGradient, shape: BoxShape.circle),
          alignment: Alignment.center,
          child: loading
              ? SizedBox.square(
                  dimension: size * 0.42,
                  child: const CircularProgressIndicator(strokeWidth: 2.2, color: VxColors.onAccent),
                )
              : Icon(Icons.check_rounded, size: VxBackButton.iconSizeOf(layout), color: VxColors.onAccent),
        ),
      ),
    );
  }
}
