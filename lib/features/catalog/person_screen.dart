import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/design.dart';
import '../../core/device/layout.dart';
import '../../core/theme.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/page_header.dart';
import '../auth/session.dart';
import 'artwork_screen.dart' show PersonPortraitsScreen;
import 'catalog_repository.dart';
import 'list_screen.dart';
import 'description_screen.dart';
import 'models.dart';
import 'widgets.dart';

String personPath(int id) => '/person/$id';

/// Actor / director page: photo, biography, best-known titles and filmography.
class PersonScreen extends ConsumerWidget {
  const PersonScreen({super.key, required this.id});

  final int id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final person = ref.watch(personProvider(id));
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: AsyncView(
          value: person,
          onRetry: () => ref.invalidate(personProvider(id)),
          data: (p) => _PersonView(person: p),
        ),
      ),
    );
  }
}

class _PersonView extends ConsumerStatefulWidget {
  const _PersonView({required this.person});

  final PersonDetails person;

  @override
  ConsumerState<_PersonView> createState() => _PersonViewState();
}

class _PersonViewState extends ConsumerState<_PersonView> {
  /// Number of posters shown in each row; the rest is behind « Voir tout ».
  static const _rowLength = 20;

  @override
  Widget build(BuildContext context) {
    final p = widget.person;
    final layout = Layout.of(context);
    final s = layout.isLarge ? layout.scale * 2 : 1.0;

    // The name, what the person is known for and their life, at the bottom of the banner.
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          p.name,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: VxText.title(layout.isLarge ? layout.tv(72) : 32, weight: FontWeight.w800),
        ),
        if (p.department != null) ...[
          SizedBox(height: layout.space(VxSpace.xxs)),
          Text(p.department!, style: VxText.body(15 * s, weight: FontWeight.w600, color: VxColors.accent)),
        ],
        if (p.lifeLine != null) ...[
          SizedBox(height: layout.space(VxSpace.xxs)),
          Text(p.lifeLine!, style: VxText.body(14 * s, color: VxColors.textSecondary)),
        ],
      ],
    );

    final page = CustomScrollView(
      slivers: [
        // The photo as a banner, the name at its bottom (developer's request, 19/12/2026): the
        // banner goes under « Retour », which stays at the top (below).
        SliverToBoxAdapter(child: _PersonBanner(person: p, info: info)),
        if (p.biography != null)
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(layout.gutter, layout.space(VxSpace.m), layout.gutter, layout.sectionGap),
              child: DescriptionLink(
                title: p.name,
                description: p.biography!,
                maxWidth: layout.isPhone ? null : layout.tv(1000),
              ),
            ),
          )
        else
          SliverToBoxAdapter(child: SizedBox(height: layout.sectionGap)),
        // Rows scrolled left to right like the home's, each with « Voir tout » (every title of
        // the person, most voted or newest first).
        if (p.movies.isNotEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.only(bottom: layout.sectionGap),
              child: PosterRow(
                title: 'Films',
                items: p.movies.take(_rowLength).toList(),
                onSeeAll: () => context.push(PersonTitlesScreen.location(p.id, PersonCreditsType.movie)),
                count: p.moviesCount,
              ),
            ),
          ),
        if (p.shows.isNotEmpty)
          SliverToBoxAdapter(
            child: PosterRow(
              title: 'Séries',
              items: p.shows.take(_rowLength).toList(),
              onSeeAll: () => context.push(PersonTitlesScreen.location(p.id, PersonCreditsType.tv)),
              count: p.showsCount,
            ),
          ),
        if (p.movies.isEmpty && p.shows.isEmpty)
          const SliverToBoxAdapter(
            child: EmptyState(icon: Icons.movie_filter_outlined, title: 'Aucun titre disponible pour ce profil'),
          ),
        // The end of the page clear of the tab bar.
        SliverToBoxAdapter(child: SizedBox(height: pageBottomPadding(context))),
      ],
    );
    // « Retour » stays at the top while the page scrolls under it (TV: the focus on arrival).
    return Stack(
      children: [
        page,
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: VxFloatingBar(
            backAutofocus: layout.isLarge,
            // « Personnaliser », like a title's (developer's request, 19/12/2026): its portrait.
            actions: [
              if (ref.watch(sessionProvider.select((s) => s.profile != null)))
                VxHeaderAction(
                  icon: Icons.palette_outlined,
                  label: 'Personnaliser',
                  onPressed: () => context.push(PersonPortraitsScreen.location(p.id)),
                ),
            ],
          ),
        ),
      ],
    );
  }

  static String initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    return parts.take(2).map((w) => String.fromCharCode(w.runes.first).toUpperCase()).join();
  }
}

/// The person's photo as the page's banner (developer's request, 19/12/2026), the name at its
/// bottom on a fade into the page. TMDb only has portraits (2:3) of a person: on a phone the photo
/// fills the width (4:5, the face kept near the top); on a wider screen it sits on the right,
/// fading into its own blurred copy on the left, where the name is.
class _PersonBanner extends StatelessWidget {
  const _PersonBanner({required this.person, required this.info});

  final PersonDetails person;
  final Widget info;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final width = MediaQuery.sizeOf(context).width;
    final url = person.photo('original');
    final fallback = Center(
      child: Text(
        _PersonViewState.initials(person.name),
        style: VxText.title(layout.isLarge ? layout.tv(120) : 72, color: VxColors.textSecondary),
      ),
    );
    // A fade from nothing to the page's background, under the name.
    const fade = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: [0.35, 0.75, 1],
          colors: [Color(0x000C1B16), Color(0xB30C1B16), VxColors.background],
        ),
      ),
    );
    final name = Positioned(
      left: layout.gutter,
      right: layout.gutter,
      bottom: layout.space(VxSpace.s),
      child: info,
    );

    if (layout.isPhone) {
      final height = math.min(width * 1.25, MediaQuery.sizeOf(context).height * 0.7);
      return SizedBox(
        height: height,
        child: Stack(
          fit: StackFit.expand,
          children: [
            NetImage(url: url, seed: person.id, alignment: const Alignment(0, -0.6), fallback: fallback),
            const IgnorePointer(child: fade),
            name,
          ],
        ),
      );
    }

    final height = layout.isLarge ? layout.tv(640) : 460.0;
    final photoWidth = height / 1.5;
    return SizedBox(
      height: height,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // The same photo, blurred and darkened, behind it all.
          if (url != null)
            ImageFiltered(
              imageFilter: ImageFilter.blur(sigmaX: 40, sigmaY: 40, tileMode: TileMode.decal),
              child: Opacity(opacity: 0.45, child: NetImage(url: person.photo('w185'), seed: person.id)),
            )
          else
            ColoredBox(color: VxColors.tone(person.id)),
          // The sharp photo on the right, fading into the blur on its left.
          Positioned(
            top: 0,
            bottom: 0,
            right: layout.gutter,
            width: photoWidth,
            child: ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (rect) => const LinearGradient(
                colors: [Color(0x00000000), Color(0xFF000000)],
                stops: [0, 0.3],
              ).createShader(rect),
              child: NetImage(url: url, seed: person.id, alignment: Alignment.topCenter, fallback: fallback),
            ),
          ),
          const IgnorePointer(child: fade),
          Positioned(
            left: layout.gutter,
            right: layout.gutter + photoWidth * 0.6,
            bottom: layout.space(VxSpace.m),
            child: info,
          ),
        ],
      ),
    );
  }
}
