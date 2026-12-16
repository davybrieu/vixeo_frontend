import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/design.dart';
import '../../core/device/layout.dart';
import '../../core/theme.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/focus_navigation.dart';
import '../../core/widgets/focusable.dart';
import '../library/actions.dart';
import '../library/library.dart';
import '../profiles/avatars.dart';
import '../ratings/rating_view.dart';
import 'models.dart';
import 'person_screen.dart';

String titlePath(MediaType type, int id) => '/title/${type.name}/$id';

/// Title card: the vertical poster (2:3; the only format since 25/11/2026, developer's request:
/// the poster already shows the title, no logo to load). On phones, under the image: the name on one line, then the year on the left and the
/// rating on the right (developer's choice): IMDb's when given with the title, else TMDb's
/// ([CardRating]). Elsewhere (tablet, TV) the image alone; the name is then written only for a
/// title without any image. Screen readers get the name from the label.
class PosterCard extends ConsumerWidget {
  const PosterCard({
    super.key,
    required this.item,
    required this.width,
    this.onFocused,
    this.onHovered,
    this.autofocus = false,
    this.extras,
  });

  final MediaItem item;
  final double width;
  final VoidCallback? onFocused;
  final VoidCallback? onHovered;
  final bool autofocus;

  /// The next showtime instead of the date, labels on the poster, a query for the title page.
  final PosterExtras? extras;

  /// Height of the image.
  static double heightFor(double width) => width * 1.5;

  // The caption of a phone card. Its lines follow the text size of the system settings.
  static const _captionGap = 6.0;
  static double _nameHeight(BuildContext context) => MediaQuery.textScalerOf(context).scale(VxText.size(13)) * 1.3;
  /// The widest a rating's logo gets under a card (IMDb's, about 21; TMDb's lower).
  static const _cardLogoMaxWidth = 22.0;

  static double _factsHeight(BuildContext context) => MediaQuery.textScalerOf(context).scale(VxText.size(11)) * 1.6;

  /// Height of the name, year and rating under the image: phones only, 0 elsewhere. Rows and
  /// grids add it to [heightFor].
  static double captionHeightOf(BuildContext context) =>
      Layout.of(context).isPhone ? _captionGap + _nameHeight(context) + _factsHeight(context) : 0;

  /// The friends' avatars under the date and the rating (developer's request, 16/12/2026: a line of
  /// their own, larger, the date kept): phones only.
  static const watchersSize = 24.0;

  /// The room their line takes under a phone card; rows with friends add it to [captionHeightOf].
  static double watchersHeightOf(BuildContext context) => Layout.of(context).isPhone ? 6 + watchersSize : 0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final itemState = ref.watch(libraryProvider.select((state) => state.value?.forItem(item)));
    final watched = itemState?.isWatched ?? false;
    final favorite = itemState?.isFavorite ?? false;
    final radius = width * 0.086;
    final image = item.posterUrl;
    final withCaption = Layout.of(context).isPhone;
    // Only for a title without any image.
    final noImage = Align(
      alignment: Alignment.bottomLeft,
      child: Padding(
        padding: EdgeInsets.all(width * 0.08),
        child: Text(item.title, maxLines: 3, overflow: TextOverflow.ellipsis, style: VxText.title(width * 0.12)),
      ),
    );

    final picture = ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox(
        width: width,
        height: heightFor(width),
        child: Stack(
          fit: StackFit.expand,
          children: [
            NetImage(url: image, seed: item.id, fallback: noImage),
            if (favorite)
              Positioned(
                top: width * 0.06,
                left: width * 0.06,
                child: Container(
                  width: (width * 0.13).clamp(22, 32).toDouble(),
                  height: (width * 0.13).clamp(22, 32).toDouble(),
                  decoration: const BoxDecoration(color: Color(0xB80C1B16), shape: BoxShape.circle),
                  child: const Icon(Icons.bookmark_added_rounded, color: VxColors.accent, size: 17),
                ),
              ),
            if (watched && item.type == MediaType.movie)
              Positioned(
                top: width * 0.06,
                right: width * 0.06,
                child: Container(
                  width: (width * 0.13).clamp(22, 32).toDouble(),
                  height: (width * 0.13).clamp(22, 32).toDouble(),
                  decoration: const BoxDecoration(color: Color(0xB80C1B16), shape: BoxShape.circle),
                  child: const Icon(Icons.check_circle_rounded, color: VxColors.accent, size: 17),
                ),
              ),
            // Tablet and TV (no caption): the friends who watched it at the bottom of the poster.
            if (!withCaption && (extras?.watchers.isNotEmpty ?? false))
              Positioned(
                left: width * 0.05,
                bottom: width * 0.05,
                child: CardWatchers(watchers: extras!.watchers, size: (width * 0.16).clamp(20, 44).toDouble()),
              ),
            if (extras?.badges case final badges? when badges.isNotEmpty)
              Positioned(
                left: width * 0.05,
                right: width * 0.05,
                bottom: width * 0.05,
                child: Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: [
                    for (final (i, badge) in badges.indexed)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          // The first one (« Nouveau ») in the accent, the others dark.
                          color: i == 0 && badge == 'Nouveau' ? VxColors.accent : const Color(0xCC0C1B16),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          badge,
                          style: VxText.body(
                            10,
                            weight: FontWeight.w700,
                            color: i == 0 && badge == 'Nouveau' ? VxColors.onAccent : VxColors.text,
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
    final caption = extras?.caption;
    final shown = item.shownRating;

    return VxFocusable(
      autofocus: autofocus,
      borderRadius: radius,
      semanticLabel:
          '${item.title}, ${item.type.label.toLowerCase()}${item.released != null ? ', ${item.released}' : ''}'
          '${caption != null ? ', $caption' : ''}${extras == null ? '' : extras!.badges.map((badge) => ', $badge').join()}'
          '${extras?.watchers.isNotEmpty ?? false ? ', vu par ${extras!.watchers.map((w) => w.name).join(', ')}' : ''}'
          '${watched ? ', vu' : ''}',
      onFocused: onFocused,
      onHovered: onHovered,
      onPressed: () => context.push(
        extras?.query == null ? titlePath(item.type, item.id) : '${titlePath(item.type, item.id)}?${extras!.query}',
      ),
      onLongPress: () => showTitleMenu(context, item),
      child: !withCaption
          ? picture
          : SizedBox(
              width: width,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  picture,
                  const SizedBox(height: _captionGap),
                  // Fixed heights: every card of a row or a grid is as high as the others.
                  SizedBox(
                    height: _nameHeight(context),
                    child: Text(
                      item.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: VxText.body(13, weight: FontWeight.w600, height: 1.3),
                    ),
                  ),
                  SizedBox(
                    height: _factsHeight(context),
                    // The date (or the next showtime) and the rating in the same size, both made
                    // smaller together when they don't fit: never « … » (developer's request,
                    // 10/12/2026), the rating's logo never wider than [_cardLogoMaxWidth].
                    child: _CardFacts(
                      text: caption ?? item.released ?? '',
                      highlighted: caption != null,
                      rating: shown,
                    ),
                  ),
                  // The friends who watched it, at the bottom, on a line of their own.
                  if (extras?.watchers.isNotEmpty ?? false) ...[
                    const SizedBox(height: 6),
                    CardWatchers(watchers: extras!.watchers, size: watchersSize),
                  ],
                ],
              ),
            ),
    );
  }
}

/// The line under a phone card: the date (or [highlighted], the next showtime, in green) on the
/// left, the rating on the right, both at 11; when they don't fit side by side, the whole line is
/// made smaller (same size for both), never cut.
class _CardFacts extends StatelessWidget {
  const _CardFacts({required this.text, required this.highlighted, required this.rating});

  final String text;
  final bool highlighted;
  final (RatingSite, SiteRating)? rating;

  static const _size = 11.0;
  static const _gap = 6.0;

  double _width(BuildContext context, String text, TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      maxLines: 1,
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    return painter.width;
  }

  @override
  Widget build(BuildContext context) {
    final style = VxText.body(
      _size,
      weight: highlighted ? FontWeight.w600 : FontWeight.w400,
      color: highlighted ? VxColors.accent : VxColors.textSecondary,
      height: 1.2,
    );
    final shown = rating;
    // The rating as [RatingLabel] lays it out: star, gaps, value, logo (at most [_cardLogoMaxWidth]).
    final ratingWidth = shown == null
        ? 0.0
        : _gap +
              _size * (1.2 + 0.25 + 0.45) +
              _width(context, formatRating(shown.$2.value), VxText.body(_size, weight: FontWeight.w600)) +
              math.min(
                _size * (shown.$1 == RatingSite.tmdb ? 0.7 : shown.$1.logoHeight) * shown.$1.logoAspect,
                PosterCard._cardLogoMaxWidth,
              );
    final natural = _width(context, text, style) + ratingWidth + 1;
    return LayoutBuilder(
      builder: (context, constraints) => FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: SizedBox(
          width: math.max(constraints.maxWidth, natural),
          child: Row(
            children: [
              Expanded(
                child: Text(text, maxLines: 1, softWrap: false, style: style),
              ),
              if (shown != null)
                RatingLabel(
                  site: shown.$1,
                  value: shown.$2.value,
                  fontSize: _size,
                  color: VxColors.textSecondary,
                  logoMaxWidth: PosterCard._cardLogoMaxWidth,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Card width in rows, by screen.
double rowCardWidth(Layout layout) => layout.isLarge ? layout.tv(220) : (layout.isPhone ? 116.0 : 140.0);

/// Horizontal row of title cards, with its title.
class PosterRow extends ConsumerWidget {
  const PosterRow({
    super.key,
    required this.title,
    required this.items,
    this.onFocused,
    this.onHovered,
    this.onSeeAll,
    this.count,
    this.autofocusFirst = false,
    this.extras = const {},
  });

  final String title;
  final List<MediaItem> items;

  /// What some cards show besides the usual, by title id ([Section.extras]).
  final Map<int, PosterExtras> extras;

  /// Every title « Voir tout » opens, written next to its button (null: unknown).
  final int? count;

  /// The first card takes the focus on arrival (first row of a screen).
  final bool autofocusFirst;

  /// The remote / keyboard focus, or the mouse, is on [item] (TV home: the hero follows).
  final void Function(MediaItem item)? onFocused;
  final void Function(MediaItem item)? onHovered;
  final VoidCallback? onSeeAll;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = Layout.of(context);
    final width = rowCardWidth(layout);
    final gap = layout.cardGap;
    // Room for the focus zoom on TV.
    final vPad = layout.isLarge ? layout.tv(16) : 0.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(title, onSeeAll: onSeeAll, count: count),
        FocusTraversalGroup(
          policy: vxTraversalPolicy,
          child: SizedBox(
            height:
                PosterCard.heightFor(width) +
                PosterCard.captionHeightOf(context) +
                (extras.values.any((e) => e.watchers.isNotEmpty) ? PosterCard.watchersHeightOf(context) : 0) +
                vPad * 2,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              padding: EdgeInsets.symmetric(horizontal: layout.gutter, vertical: vPad),
              itemCount: items.length,
              separatorBuilder: (_, _) => SizedBox(width: gap),
              itemBuilder: (context, i) => PosterCard(
                item: items[i],
                width: width,
                onFocused: onFocused == null ? null : () => onFocused!(items[i]),
                onHovered: onHovered == null ? null : () => onHovered!(items[i]),
                autofocus: autofocusFirst && i == 0,
                extras: extras[items[i].id],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// "Continuer à regarder" card: backdrop 16:9 + progress bar.
class ResumeCard extends StatelessWidget {
  const ResumeCard({
    super.key,
    required this.item,
    required this.width,
    this.autofocus = false,
    this.onFocused,
    this.onHovered,
  });

  final ProfileItem item;
  final double width;
  final bool autofocus;
  final VoidCallback? onFocused;
  final VoidCallback? onHovered;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final title = item.tmdbTitle;
    final radius = layout.isLarge ? layout.tv(18) : 12.0;
    final image = ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox(
        width: width,
        height: width * 9 / 16,
        child: Stack(
          fit: StackFit.expand,
          children: [
            NetImage(url: item.backdropUrl ?? item.posterUrl, seed: item.title.hashCode),
            if (layout.isLarge)
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.transparent, Color(0xD90C1B16)],
                    stops: [0.45, 1],
                  ),
                ),
              ),
            if (layout.isLarge)
              Positioned(
                left: layout.tv(20),
                right: layout.tv(20),
                bottom: layout.tv(22),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: VxText.title(layout.tv(24))),
                    if (item.resumeLabel.isNotEmpty)
                      Text(item.resumeLabel, style: VxText.body(layout.tv(18), color: VxColors.textSoft)),
                  ],
                ),
              )
            else
              Center(
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: const BoxDecoration(color: Color(0x990C1B16), shape: BoxShape.circle),
                  child: const Icon(Icons.play_arrow_rounded, color: VxColors.text),
                ),
              ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: VxProgressBar(value: item.progress ?? 0, height: layout.isLarge ? layout.tv(6) : 4),
            ),
          ],
        ),
      ),
    );

    return VxFocusable(
      autofocus: autofocus,
      borderRadius: radius,
      semanticLabel: '${item.title}, reprendre. ${item.resumeLabel}',
      onFocused: onFocused,
      onHovered: onHovered,
      onPressed: title == null ? null : () => context.push(titlePath(title.type, title.id)),
      onLongPress: () => showResumeMenu(context, item),
      child: layout.isLarge
          ? image
          : SizedBox(
              width: width,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  image,
                  const SizedBox(height: 8),
                  Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: VxText.body(14, weight: FontWeight.w600),
                  ),
                  if (item.resumeLabel.isNotEmpty)
                    Text(item.resumeLabel, style: VxText.body(13, color: VxColors.textSecondary)),
                ],
              ),
            ),
    );
  }
}

/// A title written with TMDb's logo when there is one (title page, hero, phone carousel): sized
/// before it loads, so nothing jumps. Without a logo, or if it can't be loaded, the name is written
/// as text. Screen readers always get the name.
class TitleLogo extends StatelessWidget {
  const TitleLogo({
    super.key,
    required this.name,
    required this.logoUrl,
    required this.size,
    required this.style,
    this.maxLines,
    this.shrinkToFit = false,
  });

  final String name;
  final String? logoUrl;

  /// From [sizeFor]; null = no logo.
  final Size? size;
  final TextStyle style;
  final int? maxLines;

  /// The name (no logo) gets smaller, down to half of [style]'s size, until it fits in [maxLines]
  /// and in the height it is given, instead of being cut with « … » (the hero of a large screen: a
  /// slot of fixed height). Lot 1 of the design review, 16/12/2026.
  final bool shrinkToFit;

  /// Logo size within [maxWidth] × [maxHeight], keeping its proportions; null without a logo.
  static Size? sizeFor(String? logoUrl, double? aspectRatio, {required double maxWidth, required double maxHeight}) {
    if (logoUrl == null) return null;
    final ratio = (aspectRatio ?? 0) > 0 ? aspectRatio! : 3.0;
    final width = math.min(maxWidth, maxHeight * ratio);
    return Size(width, width / ratio);
  }

  @override
  Widget build(BuildContext context) {
    final text = shrinkToFit
        ? _FittedName(name: name, style: style, maxLines: maxLines ?? 2)
        : Text(name, maxLines: maxLines, overflow: TextOverflow.ellipsis, style: style);
    final size = this.size;
    if (logoUrl == null || size == null) return text;

    // A node of its own: the title is never merged with what is next to it (a disabled button).
    return Semantics(
      container: true,
      header: true,
      label: name,
      child: ExcludeSemantics(
        child: CachedNetworkImage(
          imageUrl: logoUrl!,
          fadeInDuration: const Duration(milliseconds: 200),
          imageBuilder: (_, image) => Image(
            image: image,
            width: size.width,
            height: size.height,
            fit: BoxFit.contain,
            alignment: Alignment.bottomLeft,
          ),
          placeholder: (_, _) => SizedBox(width: size.width, height: size.height),
          errorWidget: (_, _, _) => text,
        ),
      ),
    );
  }
}

/// A title's name at the largest size (from [style]'s down to half of it) that fits in [maxLines]
/// and in the height it is given; still too long at half the size: cut with « … ».
class _FittedName extends StatelessWidget {
  const _FittedName({required this.name, required this.style, required this.maxLines});

  final String name;
  final TextStyle style;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final full = style.fontSize ?? 14;
        var fontSize = full;
        while (fontSize > full / 2) {
          final painter = TextPainter(
            text: TextSpan(text: name, style: style.copyWith(fontSize: fontSize)),
            maxLines: maxLines,
            textDirection: direction,
            textScaler: scaler,
          )..layout(maxWidth: constraints.maxWidth);
          final fits = !painter.didExceedMaxLines && painter.height <= constraints.maxHeight;
          painter.dispose();
          if (fits) break;
          fontSize -= 2;
        }
        return Text(
          name,
          maxLines: maxLines,
          overflow: TextOverflow.ellipsis,
          style: style.copyWith(fontSize: math.max(fontSize, full / 2)),
        );
      },
    );
  }
}

/// Portrait card for cast, crew and search results. The name and role sit over the image.
class PersonCard extends StatelessWidget {
  const PersonCard({super.key, required this.person, this.role, this.expanded = false});

  final Person person;

  /// Character, or "Réalisation" / "Création"; null = name only.
  final String? role;

  /// Keeps the larger dimensions used by the dedicated « Voir tout » grid.
  final bool expanded;

  static double widthOf(Layout layout, {bool expanded = false}) => expanded
      ? (layout.isLarge ? layout.tv(280) : (layout.isPhone ? 156 : 180))
      : (layout.isLarge ? layout.tv(250) : (layout.isPhone ? 140 : 160));

  static double heightOf(Layout layout, {bool withRole = true, bool expanded = false}) =>
      widthOf(layout, expanded: expanded) * 1.5;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final large = layout.isLarge;
    final scale = large ? layout.scale * 2 : 1.0;
    final width = widthOf(layout, expanded: expanded);
    final radius = VxRadius.poster * scale;
    final imageHeight = heightOf(layout, expanded: expanded);

    return VxFocusable(
      borderRadius: radius,
      semanticLabel: role == null ? person.name : '${person.name}, $role',
      onPressed: () => context.push(personPath(person.id)),
      child: SizedBox(
        width: width,
        height: imageHeight,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          child: ExcludeSemantics(
            child: Stack(
              fit: StackFit.expand,
              children: [
                NetImage(
                  url: person.profileUrl,
                  seed: person.id,
                  fallback: ColoredBox(
                    color: VxColors.surface,
                    child: Center(child: Text(person.initials, style: VxText.title(width * 0.2))),
                  ),
                ),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.transparent, Color(0x000C1B16), Color(0xE60C1B16)],
                      stops: [0.35, 0.58, 1],
                    ),
                  ),
                ),
                Positioned(
                  left: 10 * scale,
                  right: 10 * scale,
                  bottom: 10 * scale,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        person.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.left,
                        style: VxText.body(large ? layout.tv(24) : 14, weight: FontWeight.w700, height: 1.15)
                            .copyWith(color: Colors.white),
                      ),
                      if (role != null) ...[
                        SizedBox(height: 3 * scale),
                        Text(
                          role!.toUpperCase(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.left,
                          style: VxText.body(large ? layout.tv(17) : 11, weight: FontWeight.w600, height: 1.1)
                              .copyWith(color: const Color(0xFFB8BDBA), letterSpacing: 0.5),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Grid layout for title cards, by screen. [captionHeight] is the room under each image for the
/// caption of a phone card ([PosterCard.captionHeightOf]).
SliverGridDelegate posterGridDelegate(Layout layout, {double captionHeight = 0}) => _PosterGridDelegate(
      maxCrossAxisExtent: rowCardWidth(layout) * 1.15,
      imageAspectRatio: 2 / 3,
      spacing: layout.cardGap,
      captionHeight: captionHeight,
    );

/// Grid of images of one shape ([imageAspectRatio], width / height), [captionHeight] under each
/// (« Affiches, arrière-plans, logos »).
SliverGridDelegate imageGridDelegate({
  required double maxCrossAxisExtent,
  required double imageAspectRatio,
  required double spacing,
  double captionHeight = 0,
}) => _PosterGridDelegate(
  maxCrossAxisExtent: maxCrossAxisExtent,
  imageAspectRatio: imageAspectRatio,
  spacing: spacing,
  captionHeight: captionHeight,
);

/// As `SliverGridDelegateWithMaxCrossAxisExtent` (as many columns as fit, [maxCrossAxisExtent]
/// wide at most), but a tile is as high as its image plus a fixed [captionHeight]: an aspect
/// ratio alone can't say "the image, then two lines of text".
class _PosterGridDelegate extends SliverGridDelegate {
  const _PosterGridDelegate({
    required this.maxCrossAxisExtent,
    required this.imageAspectRatio,
    required this.spacing,
    required this.captionHeight,
  });

  final double maxCrossAxisExtent;
  final double imageAspectRatio;
  final double spacing;
  final double captionHeight;

  @override
  SliverGridLayout getLayout(SliverConstraints constraints) {
    final count = math.max(1, (constraints.crossAxisExtent / (maxCrossAxisExtent + spacing)).ceil());
    final usable = math.max(0.0, constraints.crossAxisExtent - spacing * (count - 1));
    final tileWidth = usable / count;
    final tileHeight = tileWidth / imageAspectRatio + captionHeight;
    return SliverGridRegularTileLayout(
      crossAxisCount: count,
      mainAxisStride: tileHeight + spacing,
      crossAxisStride: tileWidth + spacing,
      childMainAxisExtent: tileHeight,
      childCrossAxisExtent: tileWidth,
      reverseCrossAxis: axisDirectionIsReversed(constraints.crossAxisDirection),
    );
  }

  @override
  bool shouldRelayout(_PosterGridDelegate old) =>
      old.maxCrossAxisExtent != maxCrossAxisExtent ||
      old.imageAspectRatio != imageAspectRatio ||
      old.spacing != spacing ||
      old.captionHeight != captionHeight;
}

/// Grid of title cards (À voir, genres).
class PosterGrid extends ConsumerWidget {
  const PosterGrid({
    super.key,
    required this.items,
    this.padding,
    this.alwaysScrollable = false,
    this.onBuild,
    this.footer,
  });

  final List<MediaItem> items;
  final EdgeInsetsGeometry? padding;
  final bool alwaysScrollable;

  /// Called with the index of each card built: near the end, the page reads the next titles.
  final void Function(int index)? onBuild;

  /// Under the cards: the next titles coming, « Réessayer »…
  final Widget? footer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = Layout.of(context);
    final resolved = (padding ?? EdgeInsets.all(layout.gutter)).resolve(Directionality.of(context));
    return CustomScrollView(
      physics: alwaysScrollable ? const AlwaysScrollableScrollPhysics() : null,
      slivers: [
        SliverPadding(
          padding: resolved.copyWith(bottom: 0),
          sliver: SliverGrid.builder(
            gridDelegate: posterGridDelegate(layout, captionHeight: PosterCard.captionHeightOf(context)),
            itemCount: items.length,
            itemBuilder: (context, i) {
              onBuild?.call(i);
              return LayoutBuilder(
                builder: (context, c) =>
                    PosterCard(item: items[i], width: c.maxWidth, autofocus: i == 0 && layout.isLarge),
              );
            },
          ),
        ),
        if (footer case final footer?) SliverToBoxAdapter(child: footer),
        SliverToBoxAdapter(child: SizedBox(height: resolved.bottom)),
      ],
    );
  }
}

/// Long press menu: « Ajouter à une liste » (or « À voir »), marquer vu / non vu.
Future<void> showTitleMenu(BuildContext context, MediaItem item) => showModalBottomSheet<void>(
  // Above the phone's tab bar, drawn over the pages' navigator (AppShell).
  useRootNavigator: true,
  context: context,
  backgroundColor: VxColors.surface,
  showDragHandle: true,
  builder: (sheetContext) => Consumer(
    builder: (sheetContext, ref, _) {
      final state = ref.watch(libraryProvider).value?.forItem(item);
      final favorite = state?.isFavorite ?? false;
      final watched = state?.isWatched ?? false;
      void then(Future<void> Function(BuildContext, MediaItem) action) {
        Navigator.of(sheetContext).pop();
        action(context, item);
      }

      return SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text(item.title, style: VxText.title(20)),
            ),
            _MenuTile(
              icon: favorite ? Icons.bookmark_added_rounded : Icons.bookmark_add_outlined,
              label: hasLists(ref)
                  ? 'Ajouter à une liste'
                  : favorite
                  ? 'Retirer de « À voir »'
                  : 'Ajouter à « À voir »',
              autofocus: true,
              onTap: () => then(addToList),
            ),
            if (item.type == MediaType.movie)
              _MenuTile(
                icon: watched ? Icons.remove_done_rounded : Icons.check_circle_outline_rounded,
                label: watched ? 'Marquer comme non vu' : 'Marquer comme vu',
                onTap: () => then(toggleWatched),
              ),
            const SizedBox(height: 12),
          ],
        ),
      );
    },
  ),
);

/// Long press menu of a "Continuer à regarder" card.
Future<void> showResumeMenu(BuildContext context, ProfileItem item) => showModalBottomSheet<void>(
  // Above the phone's tab bar, drawn over the pages' navigator (AppShell).
  useRootNavigator: true,
  context: context,
  backgroundColor: VxColors.surface,
  showDragHandle: true,
  builder: (sheetContext) => SafeArea(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
          child: Text(item.title, style: VxText.title(20)),
        ),
        _MenuTile(
          icon: Icons.remove_circle_outline_rounded,
          label: 'Retirer de « Continuer à regarder »',
          autofocus: true,
          onTap: () async {
            Navigator.of(sheetContext).pop();
            final container = ProviderScope.containerOf(context, listen: false);
            try {
              await container.read(libraryProvider.notifier).removeFromContinueWatching(item);
              if (context.mounted) {
                showVxSnack(context, 'Retiré de « Continuer à regarder »', icon: Icons.remove_circle_outline_rounded);
              }
            } catch (e) {
              if (context.mounted) showVxSnack(context, '$e', icon: Icons.error_outline_rounded);
            }
          },
        ),
        const SizedBox(height: 12),
      ],
    ),
  ),
);

class _MenuTile extends StatelessWidget {
  const _MenuTile({required this.icon, required this.label, required this.onTap, this.autofocus = false});

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool autofocus;

  @override
  Widget build(BuildContext context) => ListTile(
    autofocus: autofocus,
    leading: Icon(icon, color: VxColors.text),
    title: Text(label, style: VxText.body(16, weight: FontWeight.w500)),
    onTap: onTap,
    minTileHeight: 56,
    contentPadding: const EdgeInsets.symmetric(horizontal: 24),
  );
}

/// TMDb's average rating: star, "7,1" and the TMDb logo in small (the source of the rating).
/// Read as "Note TMDb : 7,1 sur 10" by screen readers. Shown when IMDb doesn't rate the title or
/// the episode ([RatingLabel]).
class TmdbRating extends StatelessWidget {
  const TmdbRating(this.value, {super.key, this.fontSize = 14, this.color = VxColors.text, this.logoMaxWidth});

  final double value;
  final double fontSize;
  final Color color;

  /// The logo no wider than this (a card): lower when it would be.
  final double? logoMaxWidth;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: 'Note TMDb : ${formatRating(value)} sur 10',
    excludeSemantics: true,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.star_rounded, color: VxColors.accent, size: fontSize * 1.2),
        SizedBox(width: fontSize * 0.25),
        Text(
          formatRating(value),
          style: VxText.body(fontSize, color: color, weight: FontWeight.w600),
        ),
        SizedBox(width: fontSize * 0.45),
        // As high as the capital letters of the rating.
        TmdbLogo(
          height: logoMaxWidth == null
              ? fontSize * 0.7
              : math.min(fontSize * 0.7, logoMaxWidth! / RatingSite.tmdb.logoAspect),
        ),
      ],
    ),
  );
}

/// Official TMDb logo ("Primary short", assets/images/tmdb_short.png), [height] high.
class TmdbLogo extends StatelessWidget {
  const TmdbLogo({super.key, required this.height});

  final double height;

  /// Width / height of the image.
  static const aspectRatio = 820 / 106;

  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/images/tmdb_short.png',
    height: height,
    width: height * aspectRatio,
    filterQuality: FilterQuality.medium,
    excludeFromSemantics: true,
  );
}

/// The friends who watched a title, under its poster (« Films vus par tes amis », developer's
/// request, 15/12/2026): their avatars (or photos) overlapping, the latest first, a ring of the
/// page's color around each.
class CardWatchers extends StatelessWidget {
  const CardWatchers({super.key, required this.watchers, required this.size});

  final List<CardWatcher> watchers;
  final double size;

  /// How far each avatar overlaps the one before.
  static const _overlap = 0.3;

  static double widthOf(int count, double size) => count == 0 ? 0 : size + (count - 1) * size * (1 - _overlap);

  @override
  Widget build(BuildContext context) {
    final ring = (size * 0.08).clamp(1.0, 3.0).toDouble();
    return ExcludeSemantics(
      child: SizedBox(
        width: widthOf(watchers.length, size),
        height: size,
        child: Stack(
          children: [
            // The first one on top: drawn last.
            for (final (i, watcher) in watchers.indexed.toList().reversed)
              Positioned(
                left: i * size * (1 - _overlap),
                child: Container(
                  width: size,
                  height: size,
                  padding: EdgeInsets.all(ring),
                  decoration: const BoxDecoration(color: VxColors.background, shape: BoxShape.circle),
                  child: AvatarTile(
                    avatarId: watcher.avatar,
                    photoUrl: watcher.photoUrl,
                    initial: watcher.name.isEmpty ? '?' : String.fromCharCode(watcher.name.runes.first).toUpperCase(),
                    size: size - ring * 2,
                    radius: (size - ring * 2) / 2,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
