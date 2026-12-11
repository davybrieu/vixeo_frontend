import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/api_exception.dart';
import '../../core/design.dart';
import '../../core/device/layout.dart';
import '../../core/theme.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/focusable.dart';
import '../../core/widgets/page_header.dart';
import '../auth/session.dart';
import '../catalog/models.dart';
import '../library/add_titles_screen.dart' show addTitlesPageProvider;
import '../library/library.dart';
import '../notifications/inbox.dart' show socialAvailable;
import '../profiles/avatars.dart';
import '../profiles/covers.dart';
import '../search/search_filters.dart';
import '../social/find_friends.dart';
import '../social/social_repository.dart';
import 'feed_screen.dart' show SuggestionCard;
import 'network.dart';
import 'widgets.dart';

/// The steps of the first launch, in order.
enum OnboardingStep {
  profile('Votre profil'),
  watched('Ce que vous avez vu'),
  liked('Vos coups de cœur'),
  friends('Retrouvez vos amis'),
  suggestions('Des comptes pour vous');

  const OnboardingStep(this.title);

  final String title;
}

/// The first launch of an account (`/welcome`, developer's request, 11/12/2026): five steps, each
/// skippable (« Passer » at the top right moves to the next one): complete its profile, the movies
/// and TV shows already watched, those liked (« J’aime »), find its friends (contacts of the phone,
/// search of members) and accounts to follow chosen from its tastes (`GET /social/suggestions`: the
/// same titles watched or liked). Once finished, never again (`onboarded`). Not on a TV.
///
/// Flutter: a wizard as in Vue, one state ([_step]) chooses the step drawn; Back of the phone goes
/// back one step ([PopScope]).
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  static const location = '/welcome';

  /// The router opens this page after sign-in (and after the sign-up) while the profile hasn't seen it.
  static bool needed(SessionState session) =>
      socialAvailable(session) && !DeviceInfo.isTv && session.profile?.onboarded == false;

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  var _step = OnboardingStep.profile;
  bool _finishing = false;

  bool get _last => _step == OnboardingStep.values.last;

  void _go(OnboardingStep step) {
    // The suggestions follow what was chosen on the previous steps.
    if (step == OnboardingStep.suggestions) ref.invalidate(suggestionsProvider);
    setState(() => _step = step);
  }

  /// « Continuer » and « Passer »: the next step, or the end.
  void _next() => _last ? _finish() : _go(OnboardingStep.values[_step.index + 1]);

  void _back() {
    if (_step.index > 0) _go(OnboardingStep.values[_step.index - 1]);
  }

  /// Done: never again for this profile, then the home page.
  Future<void> _finish() async {
    if (_finishing) return;
    setState(() => _finishing = true);
    final router = GoRouter.of(context);
    final profile = ref.read(sessionProvider).profile;
    if (profile != null) {
      try {
        final updated = await ref.read(authRepositoryProvider).updateProfile(profile.id, {'onboarded': true});
        ref.read(sessionProvider.notifier).updateProfile(updated);
      } catch (_) {
        // Asked again at the next launch: nothing is lost.
      }
    }
    ref.invalidate(feedProvider);
    router.go('/home');
  }

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final library = ref.watch(libraryProvider).value;
    final count = switch (_step) {
      OnboardingStep.watched => library?.watched.length ?? 0,
      OnboardingStep.liked => library?.liked.length ?? 0,
      _ => 0,
    };
    final label = _last ? 'Terminer' : (count == 0 ? 'Continuer' : 'Continuer ($count)');
    return PopScope(
      canPop: _step.index == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        body: SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _StepBar(step: _step, onBack: _step.index > 0 ? _back : null, onSkip: _finishing ? null : _next),
              Expanded(
                child: switch (_step) {
                  OnboardingStep.profile => const _ProfileStep(),
                  OnboardingStep.watched => const _TitlesStep(liked: false),
                  OnboardingStep.liked => const _TitlesStep(liked: true),
                  OnboardingStep.friends => const _FriendsStep(),
                  OnboardingStep.suggestions => const _SuggestionsStep(),
                },
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  layout.gutter,
                  layout.space(VxSpace.s),
                  layout.gutter,
                  layout.space(VxSpace.m) + MediaQuery.paddingOf(context).bottom,
                ),
                child: VxButton(
                  label: label,
                  icon: _last ? Icons.check_rounded : Icons.arrow_forward_rounded,
                  expand: true,
                  loading: _finishing,
                  onPressed: _next,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The top of each step: back (after the first), the progress (one bar a step), « Passer ».
class _StepBar extends StatelessWidget {
  const _StepBar({required this.step, required this.onBack, required this.onSkip});

  final OnboardingStep step;
  final VoidCallback? onBack;
  final VoidCallback? onSkip;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final total = OnboardingStep.values.length;
    return Padding(
      padding: EdgeInsets.fromLTRB(layout.gutter, layout.space(VxSpace.s), layout.gutter, 0),
      child: Row(
        children: [
          SizedBox(
            width: VxBackButton.sizeOf(layout),
            child: onBack == null ? null : VxBackButton(onPressed: onBack),
          ),
          SizedBox(width: layout.space(VxSpace.s)),
          Expanded(
            child: Semantics(
              label: 'Étape ${step.index + 1} sur $total',
              child: ExcludeSemantics(
                child: Row(
                  children: [
                    for (var i = 0; i < total; i++) ...[
                      if (i > 0) SizedBox(width: layout.space(VxSpace.xxs)),
                      Expanded(
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 250),
                          height: layout.size(4, tv: 6),
                          decoration: BoxDecoration(
                            color: i <= step.index ? VxColors.accent : VxColors.line,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          SizedBox(width: layout.space(VxSpace.s)),
          VxButton(label: 'Passer', kind: VxButtonKind.outline, dense: true, onPressed: onSkip),
        ],
      ),
    );
  }
}

/// The title and the sentence of a step.
class _StepIntro extends StatelessWidget {
  const _StepIntro({required this.title, required this.message});

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: VxText.title(layout.pageTitleSize)),
        SizedBox(height: layout.space(VxSpace.xs)),
        Text(message, style: VxText.body(layout.bodySize, color: VxColors.textSecondary, height: 1.35)),
      ],
    );
  }
}

/// Step 1: the profile as the others will see it, and « Modifier mon profil » (photo, cover,
/// biography, social networks: the page of the « ⋮ » of « Profil »).
class _ProfileStep extends ConsumerWidget {
  const _ProfileStep();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = Layout.of(context);
    final profile = ref.watch(sessionProvider.select((s) => s.profile));
    if (profile == null) return const SizedBox.shrink();
    final avatar = layout.size(84, tv: 140);
    final bio = profile.bio?.trim() ?? '';
    return ListView(
      padding: EdgeInsets.fromLTRB(layout.gutter, layout.space(VxSpace.l), layout.gutter, layout.space(VxSpace.m)),
      children: [
        _StepIntro(
          title: profile.name.isEmpty ? 'Bienvenue sur Vixeo' : 'Bienvenue, ${profile.name}',
          message: 'Ajoutez une photo, une couverture, une biographie et vos réseaux sociaux : c’est ce que '
              'verront les membres qui visitent votre page.',
        ),
        SizedBox(height: layout.sectionGap),
        // A preview of the top of its page: the cover, the avatar half over it, then the name.
        ClipRRect(
          borderRadius: BorderRadius.circular(layout.size(VxRadius.card, tv: VxRadius.cardTv)),
          child: ColoredBox(
            color: VxColors.surface,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    AspectRatio(
                      aspectRatio: 3,
                      child: ProfileCover(coverId: profile.cover, imageUrl: profile.coverUrl),
                    ),
                    Positioned(
                      left: layout.space(VxSpace.m),
                      bottom: -avatar / 2,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: VxColors.surface, width: 3),
                        ),
                        child: AvatarTile(
                          avatarId: profile.avatar,
                          photoUrl: profile.photoUrl,
                          initial: profile.initial,
                          size: avatar,
                        ),
                      ),
                    ),
                  ],
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    layout.space(VxSpace.m),
                    avatar / 2 + layout.space(VxSpace.s),
                    layout.space(VxSpace.m),
                    layout.space(VxSpace.m),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(profile.name, style: VxText.title(layout.size(20, tv: 32))),
                      if (profile.username != null)
                        Text(
                          '@${profile.username}',
                          style: VxText.body(layout.captionSize, color: VxColors.textSecondary),
                        ),
                      SizedBox(height: layout.space(VxSpace.xs)),
                      Text(
                        bio.isEmpty ? 'Pas encore de biographie.' : bio,
                        style: VxText.body(
                          layout.bodySize,
                          color: bio.isEmpty ? VxColors.textMuted : VxColors.text,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        SizedBox(height: layout.sectionGap),
        Align(
          alignment: Alignment.centerLeft,
          child: VxButton(
            label: 'Modifier mon profil',
            icon: Icons.edit_rounded,
            kind: VxButtonKind.secondary,
            autofocus: true,
            onPressed: () => context.push('/profiles/edit/${profile.id}'),
          ),
        ),
      ],
    );
  }
}

/// Steps 2 and 3: the movies and TV shows watched, then liked (« J’aime »): the most popular, or
/// those searched; a press marks or unmarks the title at once (the synchronisation).
class _TitlesStep extends ConsumerStatefulWidget {
  const _TitlesStep({required this.liked});

  final bool liked;

  @override
  ConsumerState<_TitlesStep> createState() => _TitlesStepState();
}

class _TitlesStepState extends ConsumerState<_TitlesStep> {
  final _search = TextEditingController();
  Timer? _typing;
  String _query = '';

  @override
  void dispose() {
    _typing?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onChanged(String text) {
    _typing?.cancel();
    _typing = Timer(const Duration(milliseconds: 350), () {
      final query = text.trim();
      if (mounted) setState(() => _query = query.length >= 2 ? query : '');
    });
  }

  void _clear() {
    _typing?.cancel();
    _search.clear();
    setState(() => _query = '');
  }

  void _toggle(MediaItem title, bool chosen) {
    final library = ref.read(libraryProvider.notifier);
    unawaited(widget.liked ? library.setLiked(title, !chosen) : library.setWatched(title, !chosen));
    HapticFeedback.selectionClick();
  }

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final page = ref.watch(addTitlesPageProvider((_query, const SearchFilters(), 1)));
    final state = ref.watch(libraryProvider).value;
    final seen = <String>{};
    final titles = [
      for (final item in page.value?.items ?? const <MediaItem>[])
        if (seen.add(itemIdOf(item.type, item.id))) item,
    ];
    final radius = layout.size(VxRadius.poster, tv: 16);
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(layout.gutter, layout.space(VxSpace.l), layout.gutter, layout.space(VxSpace.m)),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _StepIntro(
                  title: widget.liked ? OnboardingStep.liked.title : OnboardingStep.watched.title,
                  message: widget.liked
                      ? 'Touchez les films et les séries que vous aimez : ils iront dans vos J’aime et aideront '
                            'Vixeo à vous proposer des membres qui ont les mêmes goûts.'
                      : 'Touchez les films et les séries que vous avez déjà vus : ils iront dans vos titres vus.',
                ),
                SizedBox(height: layout.space(VxSpace.m)),
                VxSearchField(
                  controller: _search,
                  fontSize: layout.size(16, tv: 24),
                  hintText: 'Rechercher un film, une série…',
                  onChanged: _onChanged,
                  onClear: _clear,
                ),
              ],
            ),
          ),
        ),
        if (page.value == null)
          SliverToBoxAdapter(
            child: NetworkLoading(
              error: page.error,
              onRetry: () => ref.invalidate(addTitlesPageProvider((_query, const SearchFilters(), 1))),
            ),
          )
        else if (titles.isEmpty)
          const SliverFillRemaining(
            hasScrollBody: false,
            child: EmptyState(
              icon: Icons.search_off_rounded,
              title: 'Aucun résultat',
              message: 'Aucun film ni aucune série ne correspond à cette recherche.',
            ),
          )
        else
          SliverPadding(
            padding: EdgeInsets.fromLTRB(layout.gutter, 0, layout.gutter, layout.space(VxSpace.m)),
            sliver: SliverGrid(
              gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: layout.size(120, tv: 200),
                mainAxisSpacing: layout.cardGap,
                crossAxisSpacing: layout.cardGap,
                childAspectRatio: 2 / 3,
              ),
              delegate: SliverChildBuilderDelegate(childCount: titles.length, (context, i) {
                final title = titles[i];
                final saved = state?.forItem(title);
                final chosen = (widget.liked ? saved?.isLiked : saved?.isWatched) ?? false;
                return VxFocusable(
                  borderRadius: radius,
                  semanticLabel: widget.liked
                      ? '${title.title}, ${chosen ? 'aimé' : 'J’aime'}'
                      : '${title.title}, ${chosen ? 'vu' : 'marquer comme vu'}',
                  onPressed: () => _toggle(title, chosen),
                  child: _ChoicePoster(title: title, chosen: chosen, liked: widget.liked, radius: radius),
                );
              }),
            ),
          ),
      ],
    );
  }
}

/// A poster to choose: darkened, with a check or a heart, once chosen.
class _ChoicePoster extends StatelessWidget {
  const _ChoicePoster({required this.title, required this.chosen, required this.liked, required this.radius});

  final MediaItem title;
  final bool chosen;
  final bool liked;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Stack(
        fit: StackFit.expand,
        children: [
          NetImage(url: title.posterUrl, seed: title.id),
          AnimatedOpacity(
            opacity: chosen ? 1 : 0,
            duration: const Duration(milliseconds: 150),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.black54,
                border: Border.all(color: VxColors.accent, width: 2.5),
                borderRadius: BorderRadius.circular(radius),
              ),
              child: Center(
                child: Icon(
                  liked ? Icons.favorite_rounded : Icons.check_circle_rounded,
                  color: VxColors.accent,
                  size: layout.size(36, tv: 56),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Step 4: find its friends: in the contacts of the phone (Android), or by their name.
class _FriendsStep extends ConsumerStatefulWidget {
  const _FriendsStep();

  @override
  ConsumerState<_FriendsStep> createState() => _FriendsStepState();
}

class _FriendsStepState extends ConsumerState<_FriendsStep> {
  final _search = TextEditingController();
  Timer? _typing;
  String _query = '';
  bool _searching = false;
  ContactsAccess? _access;
  List<SocialProfile>? _found;
  String? _error;

  @override
  void dispose() {
    _typing?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onChanged(String text) {
    _typing?.cancel();
    _typing = Timer(const Duration(milliseconds: 350), () {
      if (mounted) setState(() => _query = text.trim());
    });
  }

  void _clear() {
    _typing?.cancel();
    _search.clear();
    setState(() => _query = '');
  }

  Future<void> _searchContacts() async {
    final reader = ref.read(contactsReaderProvider);
    if (reader == null || _searching) return;
    setState(() {
      _searching = true;
      _error = null;
    });
    try {
      final (access, found) = await findContactFriends(ref, reader);
      if (!mounted) return;
      setState(() {
        _access = access;
        if (found != null) _found = found;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } on PlatformException {
      if (mounted) setState(() => _error = 'Impossible de lire vos contacts.');
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final reader = ref.watch(contactsReaderProvider);
    final members = _query.length >= 2 ? ref.watch(socialSearchProvider(_query)) : null;
    final found = _found;
    final rowGap = EdgeInsets.only(bottom: layout.space(VxSpace.xxs));
    return ListView(
      padding: EdgeInsets.fromLTRB(layout.gutter, layout.space(VxSpace.l), layout.gutter, layout.space(VxSpace.m)),
      children: [
        _StepIntro(
          title: OnboardingStep.friends.title,
          message: reader == null
              ? 'Cherchez vos amis par leur nom ou leur pseudo et suivez-les : leurs avis et leurs listes '
                    'arriveront dans votre fil.'
              : 'Retrouvez vos amis parmi vos contacts, ou cherchez-les par leur nom ou leur pseudo. Vixeo '
                    'compare vos contacts sous forme d’empreintes chiffrées, sans les garder.',
        ),
        SizedBox(height: layout.space(VxSpace.m)),
        if (reader != null) ...[
          Align(
            alignment: Alignment.centerLeft,
            child: VxButton(
              label: found == null ? 'Rechercher dans mes contacts' : 'Rechercher à nouveau',
              icon: Icons.contacts_rounded,
              kind: VxButtonKind.secondary,
              loading: _searching,
              onPressed: _searchContacts,
            ),
          ),
          SizedBox(height: layout.space(VxSpace.m)),
          if (_access == ContactsAccess.denied || _access == ContactsAccess.permanentlyDenied)
            ContactsAccessDenied(
              permanently: _access == ContactsAccess.permanentlyDenied,
              onAllow: _searchContacts,
              onSettings: () => reader.openSettings(),
            )
          else if (_error != null)
            Text(_error!, style: VxText.body(layout.size(14, tv: 21), color: VxColors.error))
          else if (found != null)
            if (found.isEmpty)
              Text(
                'Aucun de vos contacts n’est encore sur Vixeo.',
                style: VxText.body(layout.bodySize, color: VxColors.textSecondary),
              )
            else ...[
              Padding(
                padding: EdgeInsets.only(bottom: layout.space(VxSpace.xs)),
                child: Text(
                  found.length == 1 ? '1 ami sur Vixeo' : '${found.length} amis sur Vixeo',
                  style: VxText.body(layout.size(15, tv: 23), weight: FontWeight.w700),
                ),
              ),
              for (final profile in found) Padding(padding: rowGap, child: FriendRow(profile: profile)),
            ],
          SizedBox(height: layout.space(VxSpace.l)),
        ],
        VxSearchField(
          controller: _search,
          fontSize: layout.size(16, tv: 24),
          hintText: 'Rechercher un membre…',
          onChanged: _onChanged,
          onClear: _clear,
        ),
        SizedBox(height: layout.space(VxSpace.s)),
        if (members != null)
          if (members.value case final list?)
            if (list.isEmpty)
              Text('Aucun membre trouvé.', style: VxText.body(layout.bodySize, color: VxColors.textSecondary))
            else
              for (final profile in list) Padding(padding: rowGap, child: FriendRow(profile: profile))
          else
            NetworkLoading(error: members.error, onRetry: () => ref.invalidate(socialSearchProvider(_query))),
      ],
    );
  }
}

/// Step 5: accounts to follow, chosen from its tastes (the titles watched and liked on the steps
/// before, its ratings, the accounts followed by the accounts it follows).
class _SuggestionsStep extends ConsumerWidget {
  const _SuggestionsStep();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = Layout.of(context);
    final suggestions = ref.watch(suggestionsProvider);
    final value = suggestions.value;
    return ListView(
      padding: EdgeInsets.fromLTRB(layout.gutter, layout.space(VxSpace.l), layout.gutter, layout.space(VxSpace.m)),
      children: [
        _StepIntro(
          title: OnboardingStep.suggestions.title,
          message: 'Des membres qui aiment les mêmes films et les mêmes séries que vous : suivez-les pour voir '
              'leurs avis, leurs listes et ce qu’ils regardent dans votre fil.',
        ),
        SizedBox(height: layout.sectionGap),
        if (value == null)
          NetworkLoading(error: suggestions.error, onRetry: () => ref.invalidate(suggestionsProvider))
        else if (value.isEmpty)
          const EmptyState(
            icon: Icons.group_outlined,
            title: 'Aucun compte à suggérer',
            message: 'Cherchez des membres dans la recherche.',
            fill: false,
          )
        else
          // Three columns (developer's request, 11/12/2026): many accounts on one screen.
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: value.length,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              mainAxisSpacing: layout.space(VxSpace.xs),
              crossAxisSpacing: layout.space(VxSpace.xs),
              mainAxisExtent: SuggestionCard.compactHeightOf(layout),
            ),
            itemBuilder: (context, i) => SuggestionCard(suggestion: value[i], compact: true),
          ),
      ],
    );
  }
}
