import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design.dart';
import '../../core/device/layout.dart';
import '../../core/local_store.dart';
import '../../core/theme.dart';
import '../../core/widgets/common.dart';

/// Whether this device has seen the presentation of the app (developer's request, 11/12/2026: shown
/// once, before signing in or up): `vixeo.intro.seen` in the device's protected storage. Read as
/// soon as the app starts ([VixeoApp]), so the sign-in page knows it at once.
final introSeenProvider = AsyncNotifierProvider<IntroSeen, bool>(IntroSeen.new);

class IntroSeen extends AsyncNotifier<bool> {
  static const key = 'vixeo.intro.seen';

  @override
  Future<bool> build() async {
    try {
      return await ref.read(localStoreProvider).read(key) == '1';
    } catch (_) {
      // Unreadable storage: no presentation rather than one at every launch.
      return true;
    }
  }

  Future<void> markSeen() async {
    state = const AsyncData(true);
    try {
      await ref.read(localStoreProvider).write(key, '1');
    } catch (_) {
      // Seen for this launch anyway.
    }
  }
}

/// One page of the presentation.
class IntroPage {
  const IntroPage({required this.icon, required this.title, required this.message, this.logo = false});

  final IconData icon;
  final String title;
  final String message;

  /// The first page shows the logo instead of an icon.
  final bool logo;
}

const introPages = [
  IntroPage(
    icon: Icons.movie_filter_rounded,
    logo: true,
    title: 'Bienvenue sur Vixeo',
    message: 'Tous vos films et vos séries au même endroit : les tendances, les fiches, les bandes-annonces '
        'et où les regarder.',
  ),
  IntroPage(
    icon: Icons.star_rounded,
    title: 'Notez et partagez vos avis',
    message: 'Donnez une note, écrivez un avis, commentez celui des autres et créez vos listes, comme votre '
        'top 10 de l’année.',
  ),
  IntroPage(
    icon: Icons.people_alt_rounded,
    title: 'Suivez vos amis',
    message: 'Leurs avis et ce qu’ils regardent arrivent dans votre fil, en stories et dans vos messages. '
        'Vixeo vous propose aussi des membres qui ont les mêmes goûts que vous.',
  ),
  IntroPage(
    icon: Icons.theaters_rounded,
    title: 'Ne ratez plus rien',
    message: 'Les séances des cinémas près de chez vous et une notification à chaque nouvel épisode de vos '
        'séries.',
  ),
];

/// The presentation of the app, before the sign-in page (once per device): four pages to swipe
/// (or « Suivant »), « Passer » at the top right, « Commencer » on the last page; then [onDone]
/// (the sign-in page). On a TV, Left / Right change the page.
class IntroView extends StatefulWidget {
  const IntroView({super.key, required this.onDone});

  final VoidCallback onDone;

  @override
  State<IntroView> createState() => _IntroViewState();
}

class _IntroViewState extends State<IntroView> {
  final _pages = PageController();
  int _index = 0;

  bool get _last => _index == introPages.length - 1;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _show(int index) {
    if (index < 0 || index >= introPages.length) return;
    _pages.animateToPage(index, duration: const Duration(milliseconds: 300), curve: Curves.easeOutCubic);
  }

  void _next() => _last ? widget.onDone() : _show(_index + 1);

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final width = layout.isPhone ? double.infinity : layout.size(560, tv: 900);
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowRight): () => _show(_index + 1),
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () => _show(_index - 1),
      },
      child: Column(
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: Padding(
              padding: EdgeInsets.fromLTRB(layout.gutter, layout.space(VxSpace.s), layout.gutter, 0),
              child: AnimatedOpacity(
                opacity: _last ? 0 : 1,
                duration: const Duration(milliseconds: 200),
                child: IgnorePointer(
                  ignoring: _last,
                  child: VxButton(
                    label: 'Passer',
                    kind: VxButtonKind.outline,
                    dense: true,
                    onPressed: _last ? null : widget.onDone,
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: PageView.builder(
              controller: _pages,
              itemCount: introPages.length,
              onPageChanged: (index) => setState(() => _index = index),
              itemBuilder: (context, i) => Center(
                child: SingleChildScrollView(
                  padding: EdgeInsets.symmetric(horizontal: layout.gutter * 1.5),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: width),
                    child: _IntroPageView(page: introPages[i]),
                  ),
                ),
              ),
            ),
          ),
          // The dots: where we are.
          Semantics(
            label: 'Page ${_index + 1} sur ${introPages.length}',
            child: ExcludeSemantics(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < introPages.length; i++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 250),
                      margin: EdgeInsets.symmetric(horizontal: layout.size(3, tv: 5)),
                      width: layout.size(i == _index ? 22 : 7, tv: i == _index ? 36 : 12),
                      height: layout.size(7, tv: 12),
                      decoration: BoxDecoration(
                        color: i == _index ? VxColors.accent : VxColors.line,
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                ],
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              layout.gutter,
              layout.space(VxSpace.l),
              layout.gutter,
              layout.space(VxSpace.l) + MediaQuery.paddingOf(context).bottom,
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: layout.isPhone ? double.infinity : layout.size(420, tv: 640)),
              child: VxButton(
                label: _last ? 'Commencer' : 'Suivant',
                icon: _last ? Icons.check_rounded : Icons.arrow_forward_rounded,
                expand: true,
                autofocus: true,
                onPressed: _next,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A page: a round jade badge with its icon (the logo on the first one), the title, the text.
class _IntroPageView extends StatelessWidget {
  const _IntroPageView({required this.page});

  final IntroPage page;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final badge = layout.size(132, tv: 220);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ExcludeSemantics(
          child: page.logo
              ? SizedBox(height: badge, child: Center(child: VxLogo(size: layout.size(44, tv: 72))))
              : Container(
                  width: badge,
                  height: badge,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: VxColors.accent.withValues(alpha: 0.12),
                    boxShadow: [BoxShadow(color: VxColors.accent.withValues(alpha: 0.25), blurRadius: 60)],
                  ),
                  child: Center(
                    child: ShaderMask(
                      shaderCallback: (bounds) => VxColors.accentGradient.createShader(bounds),
                      child: Icon(page.icon, size: badge * 0.48, color: Colors.white),
                    ),
                  ),
                ),
        ),
        SizedBox(height: layout.space(VxSpace.xl)),
        Text(
          page.title,
          textAlign: TextAlign.center,
          style: VxText.title(layout.size(26, tv: 44)),
        ),
        SizedBox(height: layout.space(VxSpace.m)),
        Text(
          page.message,
          textAlign: TextAlign.center,
          style: VxText.body(layout.size(16, tv: 26), color: VxColors.textSecondary, height: 1.45),
        ),
      ],
    );
  }
}
