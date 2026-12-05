import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/device/layout.dart';
import '../../core/links.dart';
import '../../core/theme.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/focusable.dart';
import '../catalog/catalog_repository.dart';
import '../catalog/models.dart';
import 'rating_view.dart';

/// The rating of a title page (IMDb's, else TMDb's): a press shows every rating ([showAllRatings]).
/// A small arrow says it opens something. Nothing when neither rates it.
class RatingButton extends StatelessWidget {
  const RatingButton({super.key, required this.ratings, required this.name, this.title, this.fontSize = 14});

  final TitleRatings ratings;

  /// The title's name, written under « Notes ».
  final String name;

  /// The movie or show: « Notes » also asks the other sites' ratings (MDBList) when it opens.
  final ({MediaType type, int id})? title;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final shown = ratings.shown;
    if (shown == null) return const SizedBox.shrink();
    final (site, rating) = shown;
    return VxFocusable(
      borderRadius: fontSize * 0.5,
      semanticLabel: 'Note ${site.label} : ${formatRating(rating.value)} sur 10. Voir les notes',
      onPressed: () => showAllRatings(context, ratings: ratings, name: name, title: title),
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            RatingLabel(site: site, value: rating.value, fontSize: fontSize),
            SizedBox(width: fontSize * 0.1),
            Icon(Icons.chevron_right_rounded, size: fontSize * 1.3, color: VxColors.textSecondary),
          ],
        ),
      ),
    );
  }
}

/// Compact ratings under a film title. A press opens the exact same ratings table as the title detail page.
class CompactTitleRatings extends StatelessWidget {
  const CompactTitleRatings({
    super.key,
    required this.ratings,
    required this.externalRatings,
    required this.name,
    required this.title,
    this.fontSize = 12,
  });

  final TitleRatings ratings;
  final Map<RatingSite, SiteRating> externalRatings;
  final String name;
  final ({MediaType type, int id}) title;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final shown = ratings.shown;
    if (shown == null && externalRatings.isEmpty) return const SizedBox.shrink();

    final labels = <String>[
      if (shown case (final site, final rating)) 'Note ${site.label} : ${site.format(rating.value)} sur ${site.scale}',
      for (final site in RatingSite.external)
        if (externalRatings[site] case final rating?)
          'Note ${site.label} : ${site.format(rating.value)} sur ${site.scale}',
    ];

    return VxFocusable(
      borderRadius: fontSize * 0.5,
      semanticLabel: '${labels.join(', ')}. Voir toutes les notes',
      onPressed: () => showAllRatings(
        context,
        ratings: ratings,
        name: name,
        title: title,
        externalRatings: externalRatings,
      ),
      child: ExcludeSemantics(
        child: Wrap(
          spacing: fontSize * 0.8,
          runSpacing: fontSize * 0.5,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (shown case (final site, final rating))
              RatingLabel(site: site, value: rating.value, fontSize: fontSize),
            for (final site in RatingSite.external)
              if (externalRatings[site] case final rating?)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    RatingLogo(site, size: fontSize),
                    SizedBox(width: fontSize * 0.3),
                    Text(
                      site.format(rating.value),
                      style: VxText.body(fontSize, color: VxColors.textSecondary, weight: FontWeight.w600),
                    ),
                  ],
                ),
            Icon(Icons.chevron_right_rounded, size: fontSize * 1.3, color: VxColors.textSecondary),
          ],
        ),
      ),
    );
  }
}

/// « Notes »: a table (developer's request, 30/11/2026: « Plateforme », « Votants », « Note » at
/// the top of its columns) of IMDb's and TMDb's ratings of a title or an episode ([name]), then,
/// for a movie or a show ([title]), those of the other sites (Trakt, Letterboxd, Rotten Tomatoes,
/// Metacritic, MyAnimeList; MDBList, asked only now, on their own scales). Only the logo names the
/// site, the number of votes is written alone (« – » when it isn't known); a press on a site opens
/// the title's page there (not on a TV). [tmdbUrl]:
/// the TMDb page of an episode. A sheet on a phone (above the tab bar), a window elsewhere (with
/// « Fermer », focused for the remote).
Future<void> showAllRatings(
  BuildContext context, {
  required TitleRatings ratings,
  required String name,
  ({MediaType type, int id})? title,
  String? tmdbUrl,
  Map<RatingSite, SiteRating>? externalRatings,
}) {
  final layout = Layout.of(context);
  final content = _AllRatings(ratings: ratings, name: name, title: title, tmdbUrl: tmdbUrl, externalRatings: externalRatings);
  if (layout.isPhone) {
    return showModalBottomSheet<void>(
      // Above the phone's tab bar, drawn over the pages' navigator (AppShell).
      useRootNavigator: true,
      context: context,
      backgroundColor: VxColors.surface,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.8),
        child: content,
      ),
    );
  }
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => Dialog(
      backgroundColor: VxColors.surface,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: layout.isLarge ? layout.tv(620) : 480,
          maxHeight: MediaQuery.sizeOf(dialogContext).height * 0.85,
        ),
        child: content,
      ),
    ),
  );
}

class _AllRatings extends ConsumerWidget {
  const _AllRatings({required this.ratings, required this.name, required this.title, this.tmdbUrl, this.externalRatings});

  final TitleRatings ratings;
  final String name;
  final ({MediaType type, int id})? title;
  final String? tmdbUrl;
  final Map<RatingSite, SiteRating>? externalRatings;

  /// The title's page on [site]: the API's link, else one made from the ids (IMDb, TMDb), else a
  /// search of the title on the site.
  String? _urlOf(RatingSite site, SiteRating? rating) {
    final title = this.title;
    final query = Uri.encodeComponent(name);
    return switch (site) {
      RatingSite.imdb => ratings.imdbId == null ? null : 'https://www.imdb.com/title/${ratings.imdbId}/',
      RatingSite.tmdb => tmdbUrl ?? (title == null ? null : 'https://www.themoviedb.org/${title.type.name}/${title.id}'),
      _ when rating?.url != null => rating!.url,
      RatingSite.trakt => 'https://trakt.tv/search?query=$query',
      RatingSite.letterboxd => 'https://letterboxd.com/search/$query/',
      RatingSite.tomatoes || RatingSite.audience => 'https://www.rottentomatoes.com/search?search=$query',
      RatingSite.metacritic => 'https://www.metacritic.com/search/$query/',
      RatingSite.mal => 'https://myanimelist.net/search/all?q=$query',
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = Layout.of(context);
    final phone = layout.isPhone;
    final s = layout.isLarge ? layout.tv(1) * 1.6 : 1.0;
    final title = this.title;
    // Watched first here: MDBList is never asked before « Notes » opens (an episode: never).
    final others = externalRatings == null && title != null
        ? ref.watch(externalRatingsProvider((title.type, title.id)))
        : null;
    final found = externalRatings ?? others?.value ?? const <RatingSite, SiteRating>{};
    final sites = [RatingSite.imdb, RatingSite.tmdb, ...RatingSite.external.where(found.containsKey)];

    return ListView(
      shrinkWrap: true,
      padding: EdgeInsets.fromLTRB(24 * s, phone ? 0 : 24 * s, 24 * s, 24 * s),
      children: [
        Text('Notes', style: VxText.title(20 * s)),
        SizedBox(height: 4 * s),
        Text(
          name,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: VxText.body(14 * s, color: VxColors.textSecondary),
        ),
        SizedBox(height: 12 * s),
        // No browser on a TV: no links, no column for their icon.
        _RatingsTableHeader(scale: s, links: !DeviceInfo.isTv),
        const Divider(height: 1, color: VxColors.line),
        for (final (i, site) in sites.indexed) ...[
          if (i > 0) const Divider(height: 1, color: VxColors.line),
          _RatingRow(
            site: site,
            rating: ratings[site] ?? found[site],
            scale: s,
            links: !DeviceInfo.isTv,
            url: DeviceInfo.isTv ? null : _urlOf(site, ratings[site] ?? found[site]),
          ),
        ],
        if (externalRatings == null && others != null && others.isLoading)
          Padding(
            padding: EdgeInsets.symmetric(vertical: 12 * s),
            child: Center(
              child: SizedBox.square(dimension: 24 * s, child: const CircularProgressIndicator(strokeWidth: 2.4)),
            ),
          )
        else if (externalRatings == null && others != null && others.hasError)
          Padding(
            padding: EdgeInsets.only(top: 12 * s),
            child: Text(
              'Les notes des autres sites ne sont pas disponibles pour le moment.',
              style: VxText.body(13 * s, color: VxColors.textSecondary),
            ),
          ),
        if (!phone) ...[
          SizedBox(height: 20 * s),
          VxButton(label: 'Fermer', autofocus: true, expand: true, onPressed: () => Navigator.of(context).pop()),
        ],
      ],
    );
  }
}

/// The columns of « Notes »: the same widths in the header and in every row, so they line up.
abstract final class _RatingsColumns {
  /// The site's logo.
  static double site(double s) => 104 * s;

  /// The rating and its scale, on the right of the votes.
  static double rating(double s) => 80 * s;

  /// The icon of the link to the site.
  static double link(double s) => 22 * s;

  /// Between two columns.
  static double gap(double s) => 10 * s;

  /// On each side of a row (its focus ring).
  static double inset(double s) => 6 * s;
}

/// The top of the table: « PLATEFORME », « VOTANTS », « NOTE ».
class _RatingsTableHeader extends StatelessWidget {
  const _RatingsTableHeader({required this.scale, required this.links});

  final double scale;
  final bool links;

  @override
  Widget build(BuildContext context) {
    final s = scale;
    final style = VxText.body(
      12 * s,
      weight: FontWeight.w600,
      color: VxColors.textMuted,
    ).copyWith(letterSpacing: 0.6);
    return ExcludeSemantics(
      child: Padding(
        padding: EdgeInsets.fromLTRB(_RatingsColumns.inset(s), 4 * s, _RatingsColumns.inset(s), 8 * s),
        child: Row(
          children: [
            SizedBox(width: _RatingsColumns.site(s), child: Text('PLATEFORME', style: style)),
            SizedBox(width: _RatingsColumns.gap(s)),
            Expanded(child: Text('VOTANTS', style: style)),
            SizedBox(width: _RatingsColumns.gap(s)),
            SizedBox(
              width: _RatingsColumns.rating(s),
              child: Text('NOTE', textAlign: TextAlign.right, style: style),
            ),
            if (links) SizedBox(width: _RatingsColumns.link(s)),
          ],
        ),
      ),
    );
  }
}

/// A site: its logo (the only thing naming it), its number of votes alone (« – » when it isn't
/// known) and its rating on its own scale (« 8,8 / 10 », « 79 / 100 »), « – » when it doesn't rate
/// the title. With [url], a press opens the title's page on the site. [links]: the table has a
/// column for the links' icon.
class _RatingRow extends ConsumerWidget {
  const _RatingRow({required this.site, required this.rating, required this.scale, required this.links, this.url});

  final RatingSite site;
  final SiteRating? rating;
  final double scale;
  final bool links;
  final String? url;

  Future<void> _open(BuildContext context, WidgetRef ref, String url) async {
    final messenger = ScaffoldMessenger.of(context);
    final uri = Uri.tryParse(url);
    final opened = uri != null && await ref.read(externalLinksProvider).open(uri);
    if (!opened) showVxSnackOn(messenger, 'Impossible d’ouvrir ${site.label}.', icon: Icons.error_outline_rounded);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = scale;
    final rating = this.rating;
    final url = this.url;
    final votes = rating == null || rating.votes <= 0 ? '–' : formatCount(rating.votes);
    final row = Semantics(
      container: true,
      label: rating == null
          ? '${site.label} : pas de note'
          : '${site.label} : ${site.format(rating.value)} sur ${site.scale}'
                '${rating.votes > 0 ? ', ${formatVotes(rating.votes)}' : ''}',
      excludeSemantics: true,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: 12 * s, horizontal: _RatingsColumns.inset(s)),
        child: Row(
          children: [
            SizedBox(
              width: _RatingsColumns.site(s),
              child: Align(alignment: Alignment.centerLeft, child: RatingLogo(site, size: 20 * s)),
            ),
            SizedBox(width: _RatingsColumns.gap(s)),
            Expanded(
              child: Text(
                votes,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: VxText.body(14 * s, color: VxColors.textSecondary),
              ),
            ),
            SizedBox(width: _RatingsColumns.gap(s)),
            SizedBox(
              width: _RatingsColumns.rating(s),
              child: Align(
                alignment: Alignment.centerRight,
                child: rating == null
                    ? Text('–', style: VxText.title(20 * s, color: VxColors.textSecondary))
                    : FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(text: site.format(rating.value), style: VxText.title(20 * s)),
                              TextSpan(
                                text: ' / ${site.scale}',
                                style: VxText.body(13 * s, color: VxColors.textSecondary),
                              ),
                            ],
                          ),
                        ),
                      ),
              ),
            ),
            if (links)
              SizedBox(
                width: _RatingsColumns.link(s),
                child: url == null
                    ? null
                    : Align(
                        alignment: Alignment.centerRight,
                        child: Icon(Icons.open_in_new_rounded, size: 16 * s, color: VxColors.textMuted),
                      ),
              ),
          ],
        ),
      ),
    );
    if (url == null) return row;
    return VxFocusable(
      borderRadius: 10 * s,
      semanticLabel: 'Voir la note sur ${site.label}',
      onPressed: () => _open(context, ref, url),
      child: row,
    );
  }
}
