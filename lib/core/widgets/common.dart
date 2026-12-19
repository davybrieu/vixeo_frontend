import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_exception.dart';
import '../device/layout.dart';
import '../design.dart';
import '../theme.dart';
import 'focusable.dart';
import 'logo_shapes.dart';
import 'page_header.dart';

/// The Vixeo logo (brand/vixeo-logo.svg, developer's logo of 30/11/2026): the green V folded
/// around a play button, then « ixeo » in white, drawn from the shapes of brand/tools/make_logo.py
/// ([LogoShapes]) so it stays sharp at every size. [size]: the size of the former logo's word,
/// kept so every logo keeps its height; the logo is about 4.4 × [size] wide and 1.05 × [size] high.
class VxLogo extends StatelessWidget {
  const VxLogo({super.key, this.size = 22});

  final double size;

  /// Logo units per [size] (the former logo: its 80 high mark for a word set at 76.1).
  static const _unitsPerSize = 76.1;

  @override
  Widget build(BuildContext context) {
    final scale = size / _unitsPerSize;
    return Semantics(
      label: 'Vixeo',
      image: true,
      child: CustomPaint(
        size: Size(LogoShapes.width * scale, LogoShapes.height * scale),
        painter: _LogoPainter(scale),
      ),
    );
  }
}

class _LogoPainter extends CustomPainter {
  _LogoPainter(this.scale);

  final double scale;

  static Paint _gradient((Offset, Offset, List<Color>) gradient) =>
      Paint()..shader = ui.Gradient.linear(gradient.$1, gradient.$2, gradient.$3);

  @override
  void paint(Canvas canvas, Size size) {
    final band = _gradient(LogoShapes.band);
    canvas
      ..save()
      ..scale(scale)
      // The band, then the left arm over it (its own gradient: the fold shows), then the play button.
      ..drawPath(LogoShapes.mark, band)
      ..save()
      ..clipPath(LogoShapes.armClip)
      ..drawPath(LogoShapes.mark, _gradient(LogoShapes.arm))
      ..restore()
      ..drawPath(LogoShapes.play, band)
      ..drawPath(LogoShapes.word, Paint()..color = LogoShapes.wordColor)
      ..restore();
  }

  @override
  bool shouldRepaint(_LogoPainter old) => old.scale != scale;
}

/// Network image with a toned placeholder; [fallback] shows when there is no image.
class NetImage extends StatelessWidget {
  const NetImage({
    super.key,
    required this.url,
    this.seed = 0,
    this.fallback,
    this.fit = BoxFit.cover,
    this.alignment = Alignment.center,
    this.animated = false,
    this.plain = false,
  });

  final String? url;
  final int seed;
  final Widget? fallback;
  final BoxFit fit;

  /// The part of a covering image kept in view (a face near the top of a portrait).
  final Alignment alignment;

  /// A GIF (or an animated WebP) that plays on its own (developer's request, 02/12/2026): decoded
  /// at its own size, every frame kept (no [decodeWidth]).
  final bool animated;

  /// The image alone (a logo): nothing behind it while it loads, and only [fallback] without it.
  final bool plain;

  @override
  Widget build(BuildContext context) {
    final placeholder = plain
        ? (fallback ?? const SizedBox.expand())
        : ColoredBox(color: VxColors.tone(seed), child: fallback ?? const SizedBox.expand());
    if (url == null || url!.isEmpty) return placeholder;
    return LayoutBuilder(
      builder: (context, constraints) => CachedNetworkImage(
        imageUrl: url!,
        fit: fit,
        alignment: alignment,
        memCacheWidth: animated ? null : decodeWidth(constraints, MediaQuery.devicePixelRatioOf(context), fit),
        fadeInDuration: const Duration(milliseconds: 200),
        placeholder: (_, _) => plain ? const SizedBox.expand() : ColoredBox(color: VxColors.tone(seed)),
        errorWidget: (_, _, _) => placeholder,
      ),
    );
  }

  /// Width the image is decoded at: the size it is shown, not the file's (a TMDb backdrop is up to
  /// 3840 pixels wide, decoded for a 300-pixel card on a TV it filled the memory and slowed the
  /// rows down). Rounded up to 128 pixels, so close sizes share one decoded copy. A covering
  /// image may be wider than its box (a 16:9 backdrop in a tall box): wide enough for that too.
  /// Null when the box has no width (the file's size).
  @visibleForTesting
  static int? decodeWidth(BoxConstraints constraints, double pixelRatio, BoxFit fit) {
    var width = constraints.maxWidth;
    if (fit == BoxFit.cover && constraints.maxHeight.isFinite) {
      width = width.isFinite ? math.max(width, constraints.maxHeight * 16 / 9) : constraints.maxHeight * 16 / 9;
    }
    if (!width.isFinite || width <= 0) return null;
    return ((width * pixelRatio) / 128).ceil() * 128;
  }
}

enum VxButtonKind { primary, secondary, outline, danger }

/// Button with the Vixeo look and a TV focus state.
class VxButton extends StatelessWidget {
  const VxButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.kind = VxButtonKind.primary,
    this.expand = false,
    this.loading = false,
    this.autofocus = false,
    this.dense = false,
    this.focusNode,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final VxButtonKind kind;
  final bool expand;
  final bool loading;
  final bool autofocus;

  /// Smaller, for a bar (update banner…).
  final bool dense;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final large = layout.isLarge;
    final height = dense ? (large ? layout.tv(56) : 40.0) : (large ? layout.tv(76) : 52.0);
    final fontSize = dense ? (large ? layout.tv(20) : 14.0) : (large ? layout.tv(24) : 16.0);
    final radius = dense ? (large ? layout.tv(14) : 10.0) : (large ? layout.tv(18) : 12.0);
    final padding = dense ? (large ? layout.tv(24) : 16.0) : (large ? layout.tv(36) : 24.0);

    final (bg, fg, border) = switch (kind) {
      VxButtonKind.primary => (VxColors.accent, VxColors.onAccent, null),
      VxButtonKind.secondary => (VxColors.text.withValues(alpha: 0.14), VxColors.text, null),
      VxButtonKind.outline => (Colors.transparent, VxColors.text, Border.all(color: VxColors.lineStrong, width: 1.5)),
      VxButtonKind.danger => (VxColors.danger, Colors.white, null),
    };
    final enabled = onPressed != null && !loading;

    return VxFocusable(
      onPressed: enabled ? onPressed : null,
      autofocus: autofocus,
      focusNode: focusNode,
      borderRadius: radius,
      onAccent: kind == VxButtonKind.primary || kind == VxButtonKind.danger,
      focusScale: 1.04,
      semanticLabel: label,
      child: Opacity(
        opacity: onPressed == null ? 0.5 : 1,
        child: Container(
          height: height,
          padding: EdgeInsets.symmetric(horizontal: padding),
          // The main button: the jade gradient of the logo (Jade palette, 01/12/2026).
          decoration: BoxDecoration(
            color: kind == VxButtonKind.primary ? null : bg,
            gradient: kind == VxButtonKind.primary ? VxColors.accentGradient : null,
            borderRadius: BorderRadius.circular(radius),
            border: border,
          ),
          child: Row(
            mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (loading)
                SizedBox.square(
                  dimension: fontSize,
                  child: CircularProgressIndicator(strokeWidth: 2.4, color: fg),
                )
              else if (icon != null)
                Icon(icon, size: fontSize * 1.15, color: fg),
              if (loading || icon != null) SizedBox(width: fontSize * 0.5),
              Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: VxText.body(fontSize, weight: FontWeight.w600, color: fg, height: 1.2),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Round icon-only button, the same for every title action (À voir, Vu, Bande-annonce).
/// [label] is read by screen readers only. [active] = the state is on (in my list, watched).
class VxIconAction extends StatelessWidget {
  const VxIconAction({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.active = false,
    this.dense = false,
    this.autofocus = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final bool active;

  /// Takes the focus on arrival (the first action of a page whose main button is disabled).
  final bool autofocus;

  /// Smaller, in a list row (episodes, "Mes notes").
  final bool dense;

  /// Diameter of the button, for a layout that leaves room for it (episode cards).
  static double sizeOf(Layout layout, {bool dense = false}) =>
      dense ? (layout.isLarge ? layout.tv(56) : 40.0) : (layout.isLarge ? layout.tv(76) : 52.0);

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final size = sizeOf(layout, dense: dense);
    return VxFocusable(
      onPressed: onPressed,
      autofocus: autofocus,
      borderRadius: size,
      semanticLabel: label,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: active ? VxColors.accent.withValues(alpha: 0.16) : VxColors.text.withValues(alpha: 0.12),
          shape: BoxShape.circle,
        ),
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 180),
          transitionBuilder: (child, animation) => ScaleTransition(scale: animation, child: child),
          child: Icon(icon, key: ValueKey(icon), color: active ? VxColors.accent : VxColors.text, size: size * 0.46),
        ),
      ),
    );
  }
}

/// "12+", "4K HDR"… [outlined] for age ratings.
class VxBadge extends StatelessWidget {
  const VxBadge(this.label, {super.key, this.outlined = false, this.accent = false, this.fontSize = 12});

  final String label;
  final bool outlined;
  final bool accent;
  final double fontSize;

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.symmetric(horizontal: fontSize * 0.5, vertical: fontSize * 0.2),
    decoration: BoxDecoration(
      color: accent ? VxColors.accent : (outlined ? null : VxColors.surfaceHigh),
      border: outlined ? Border.all(color: const Color(0xFF576B63)) : null,
      borderRadius: BorderRadius.circular(fontSize * 0.4),
    ),
    child: Text(
      label,
      style: VxText.body(
        fontSize,
        weight: FontWeight.w700,
        color: accent ? VxColors.onAccent : VxColors.text,
        height: 1.2,
      ),
    ),
  );
}

/// Thin progress bar for "Continuer à regarder".
class VxProgressBar extends StatelessWidget {
  const VxProgressBar({super.key, required this.value, this.height = 4});

  final double value;
  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    child: Stack(
      children: [
        Positioned.fill(child: ColoredBox(color: VxColors.text.withValues(alpha: 0.22))),
        FractionallySizedBox(
          widthFactor: value.clamp(0, 1).toDouble(),
          child: const DecoratedBox(decoration: BoxDecoration(gradient: VxColors.accentGradientHorizontal)),
        ),
      ],
    ),
  );
}

/// Row title, with an optional « Voir tout » on the right: the number of what it opens ([count],
/// « 99+ » above 99) then an arrow, without a circle (developer's request, 30/11/2026), both pressed
/// together.
class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.padding, this.onSeeAll, this.count});

  final String title;
  final EdgeInsetsGeometry? padding;
  final VoidCallback? onSeeAll;

  /// Everything « Voir tout » opens, written just left of its arrow (developer's request,
  /// 30/11/2026); null when unknown.
  final int? count;

  /// « 12 », « 99+ » above 99.
  static String formatCount(int count) => count > 99 ? '99+' : '$count';

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final large = layout.isLarge;
    final heading = Text(title, style: VxText.title(large ? layout.tv(30) : 18));
    // The height of the round button it replaces: the rows don't move.
    final seeAllHeight = large ? layout.tv(48) : 28.0;
    final count = this.count;
    final withCount = count != null && count > 0;
    return Padding(
      padding: padding ?? EdgeInsets.fromLTRB(layout.gutter, 0, layout.gutter, layout.titleGap),
      child: onSeeAll == null
          ? heading
          : Row(
              children: [
                Expanded(child: heading),
                SizedBox(width: large ? layout.tv(12) : 8),
                // The number and the arrow: one button, its focus ring around both.
                VxFocusable(
                  borderRadius: seeAllHeight / 2,
                  semanticLabel: 'Voir tout : $title',
                  onPressed: onSeeAll,
                  child: SizedBox(
                    height: seeAllHeight,
                    child: Padding(
                      padding: EdgeInsets.only(left: withCount ? (large ? layout.tv(12) : 8) : 0),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (count != null && count > 0)
                            Text(
                              formatCount(count),
                              style: VxText.body(
                                large ? layout.tv(21) : 14,
                                weight: FontWeight.w600,
                                color: VxColors.textSecondary,
                              ),
                            ),
                          Icon(Icons.chevron_right_rounded, size: large ? layout.tv(42) : 26, color: VxColors.text),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

/// Error with a "Réessayer" button. Shows the API's French message.
class ErrorPanel extends StatelessWidget {
  const ErrorPanel({super.key, required this.error, this.onRetry});

  final Object error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final message = error is ApiException ? (error as ApiException).message : 'Une erreur est survenue.';
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_rounded, size: 40, color: VxColors.textMuted),
            const SizedBox(height: 16),
            Text(
              message,
              textAlign: TextAlign.center,
              style: VxText.body(16, color: VxColors.textSoft),
            ),
            if (onRetry != null) ...[
              const SizedBox(height: 20),
              VxButton(label: 'Réessayer', onPressed: onRetry, kind: VxButtonKind.secondary, autofocus: true),
            ],
          ],
        ),
      ),
    );
  }
}

/// Builds [data] once an async value has loaded; spinner meanwhile, [ErrorPanel] on error.
class AsyncView<T> extends StatelessWidget {
  const AsyncView({super.key, required this.value, required this.data, this.onRetry, this.loading});

  final AsyncValue<T> value;
  final Widget Function(T data) data;
  final VoidCallback? onRetry;
  final Widget? loading;

  @override
  Widget build(BuildContext context) => switch (value) {
    AsyncData(:final value) => data(value),
    AsyncError(:final error) => ErrorPanel(error: error, onRetry: onRetry),
    _ => loading ?? const Center(child: CircularProgressIndicator()),
  };
}

/// The empty state of the app (developer's request, 23/11/2026: the design of the « Fil
/// d'actualité » when it is empty, everywhere): an icon, a title and a sentence, centered. Used by
/// the feed, « Notifications », the tabs of a profile page and every page with nothing to show.
///
/// **Always centered like « Page introuvable »** (developer's request, 02/12/2026): with a bounded
/// height it is centered in it; in a page that scrolls (a list, a sliver), it takes the room left
/// under it on the screen (less the page's bottom margin) and is centered there, so a page is
/// never empty with its message stuck at the top. [fill] false: something follows it on the page
/// (the feed's suggested accounts, a list's comments), it keeps its own height.
class EmptyState extends StatefulWidget {
  const EmptyState({super.key, required this.icon, required this.title, this.message, this.action, this.fill = true});

  final IconData icon;
  final String title;
  final String? message;

  /// A button under the message ("Réessayer"…).
  final Widget? action;

  /// In a page that scrolls, takes the room left under it on the screen (see the class).
  final bool fill;

  @override
  State<EmptyState> createState() => _EmptyStateState();
}

class _EmptyStateState extends State<EmptyState> {
  /// In a page that scrolls: the room left under the empty state on the screen.
  double _room = 0;
  bool _measuring = false;

  /// Where the empty state starts in its vertical scrolling page: the room left down to the bottom
  /// of the screen (the same at any scroll offset), once it has been laid out.
  void _measure() {
    _measuring = false;
    if (!mounted) return;
    final scrollable = Scrollable.maybeOf(context, axis: Axis.vertical);
    final box = context.findRenderObject();
    final viewport = scrollable?.context.findRenderObject();
    if (scrollable == null || box is! RenderBox || viewport is! RenderBox) return;
    final position = scrollable.position;
    // A bounded height (a page, an Expanded, SliverFillRemaining): centered in it already.
    if (!box.hasSize || box.constraints.hasBoundedHeight) return;
    if (scrollable.axisDirection != AxisDirection.down ||
        !viewport.hasSize ||
        !position.hasPixels ||
        !position.hasViewportDimension) {
      return;
    }
    final top = box.localToGlobal(Offset.zero, ancestor: viewport).dy + position.pixels;
    final room = math.max(0.0, position.viewportDimension - top - pageBottomPadding(context));
    if ((room - _room).abs() > 1) setState(() => _room = room);
  }

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final content = Padding(
      padding: EdgeInsets.all(layout.size(32, tv: 48)),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: layout.size(480, tv: 900)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(widget.icon, size: layout.size(44, tv: 72), color: VxColors.textMuted),
            SizedBox(height: layout.size(16, tv: 24)),
            Text(widget.title, textAlign: TextAlign.center, style: VxText.title(layout.size(20, tv: 32))),
            if (widget.message != null) ...[
              SizedBox(height: layout.size(8, tv: 12)),
              Text(
                widget.message!,
                textAlign: TextAlign.center,
                style: VxText.body(layout.size(15, tv: 24), color: VxColors.textSecondary),
              ),
            ],
            if (widget.action != null) ...[SizedBox(height: layout.size(24, tv: 36)), widget.action!],
          ],
        ),
      ),
    );
    // In a page that scrolls: measured once laid out, then centered in the room left (no
    // LayoutBuilder: SliverFillRemaining asks its child's intrinsic height).
    if (widget.fill && !_measuring) {
      _measuring = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
    }
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: widget.fill ? _room : 0),
      child: Center(child: content),
    );
  }
}

/// Short alert at the bottom of the screen (« Marqué comme vu »…).
void showVxSnack(BuildContext context, String message, {IconData? icon}) =>
    showVxSnackOn(ScaffoldMessenger.of(context), message, icon: icon);

/// Same, when the screen that asked may already be closed.
void showVxSnackOn(ScaffoldMessengerState messenger, String message, {IconData? icon}) {
  // Readable from the sofa: bigger and centered on TV / large screens.
  final layout = Layout.of(messenger.context);
  final textSize = layout.isLarge ? layout.tv(24) : 15.0;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        duration: const Duration(milliseconds: 2500),
        width: layout.isLarge ? layout.tv(760) : null,
        padding: layout.isLarge ? EdgeInsets.symmetric(horizontal: layout.tv(28), vertical: layout.tv(22)) : null,
        content: Row(
          children: [
            if (icon != null) ...[
              Icon(icon, color: VxColors.accent, size: textSize * 1.45),
              SizedBox(width: textSize * 0.8),
            ],
            Expanded(child: Text(message, style: VxText.body(textSize))),
          ],
        ),
      ),
    );
}

/// Shared search input used by catalog search and the personal library.
class VxSearchField extends StatelessWidget {
  const VxSearchField({
    super.key,
    required this.controller,
    this.autofocus = false,
    this.fontSize = 16,
    this.hintText = 'Films, séries, acteurs…',
    required this.onChanged,
    this.onSubmitted,
    required this.onClear,
  });

  final TextEditingController controller;
  final bool autofocus;
  final double fontSize;
  final String hintText;
  final ValueChanged<String> onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder border(Color color, [double width = 1]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(28),
      borderSide: BorderSide(color: color, width: width),
    );

    return ValueListenableBuilder(
      valueListenable: controller,
      builder: (_, value, _) => TextField(
        controller: controller,
        autofocus: autofocus,
        onChanged: onChanged,
        onSubmitted: onSubmitted,
        textInputAction: TextInputAction.search,
        style: VxText.body(fontSize),
        decoration: InputDecoration(
          hintText: hintText,
          filled: true,
          fillColor: VxColors.background.withValues(alpha: 0.6),
          prefixIcon: const Icon(Icons.search_rounded, color: VxColors.textSecondary),
          suffixIcon: value.text.isEmpty
              ? null
              : IconButton(tooltip: 'Effacer', icon: const Icon(Icons.close_rounded), onPressed: onClear),
          border: border(VxColors.line),
          enabledBorder: border(VxColors.line),
          focusedBorder: border(VxColors.accent, 2),
        ),
      ),
    );
  }
}
