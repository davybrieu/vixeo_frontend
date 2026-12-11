import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vixeo/core/local_store.dart';
import 'package:vixeo/core/theme.dart';
import 'package:vixeo/core/widgets/focusable.dart';
import 'package:vixeo/features/auth/intro_screen.dart';
import 'package:vixeo/features/auth/models.dart';
import 'package:vixeo/features/auth/session.dart';
import 'package:vixeo/features/catalog/models.dart';
import 'package:vixeo/features/library/add_titles_screen.dart';
import 'package:vixeo/features/library/library.dart';
import 'package:vixeo/features/network/network.dart';
import 'package:vixeo/features/network/onboarding_screen.dart';
import 'package:vixeo/features/profiles/avatars.dart';
import 'package:vixeo/features/profiles/covers.dart';
import 'package:vixeo/features/social/find_friends.dart';

// The presentation of the app before signing in, and the first launch of an account in five
// skippable steps (developer's request, 11/12/2026).

Finder _pressable(String label) =>
    find.byWidgetPredicate((widget) => widget is VxFocusable && widget.semanticLabel == label);

class _Session extends SessionController {
  @override
  SessionState build() => const SessionState(
    status: SessionStatus.signedIn,
    token: 't',
    profile: Profile(id: 2, name: 'Léa', username: 'lea', onboarded: false),
  );
}

final _calls = <String>[];

class _Library extends LibraryController {
  @override
  Future<LibraryState> build() async => const LibraryState({});

  @override
  Future<void> setWatched(MediaItem item, bool value) async => _calls.add('watched ${item.id} $value');

  @override
  Future<void> setLiked(MediaItem item, bool value) async => _calls.add('liked ${item.id} $value');
}

void main() {
  testWidgets('the presentation: « Suivant », then « Commencer » marks it seen', (tester) async {
    final store = MemoryLocalStore();
    final container = ProviderContainer(overrides: [localStoreProvider.overrideWithValue(store)]);
    addTearDown(container.dispose);
    expect(await container.read(introSeenProvider.future), isFalse);

    var done = 0;
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildVixeoTheme(),
          home: Scaffold(
            body: IntroView(
              onDone: () {
                done++;
                container.read(introSeenProvider.notifier).markSeen();
              },
            ),
          ),
        ),
      ),
    );

    expect(find.text('Bienvenue sur Vixeo'), findsOneWidget);
    expect(find.text('Passer'), findsOneWidget);
    for (var i = 1; i < introPages.length; i++) {
      await tester.tap(find.text('Suivant'));
      await tester.pumpAndSettle();
      expect(find.text(introPages[i].title), findsOneWidget);
    }
    await tester.tap(find.text('Commencer'));
    await tester.pump();
    expect(done, 1);
    expect(store.values[IntroSeen.key], '1');
    expect(container.read(introSeenProvider).value, isTrue);
  });

  testWidgets('the first launch: five steps, each one skippable', (tester) async {
    _calls.clear();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionProvider.overrideWith(_Session.new),
          libraryProvider.overrideWith(_Library.new),
          coverCatalogProvider.overrideWith((ref) async => const <CoverStyle>[]),
          avatarCatalogProvider.overrideWith((ref) async => const <AvatarLicense>[]),
          contactsReaderProvider.overrideWithValue(null),
          suggestionsProvider.overrideWith((ref) async => const <Suggestion>[]),
          addTitlesPageProvider.overrideWith(
            (ref, key) async => const Paged(
              items: [MediaItem(id: 550, type: MediaType.movie, title: 'Fight Club', year: 1999)],
            ),
          ),
        ],
        child: MaterialApp(theme: buildVixeoTheme(), home: const OnboardingScreen()),
      ),
    );
    await tester.pumpAndSettle();

    // 1. The profile.
    expect(find.text('Bienvenue, Léa'), findsOneWidget);
    await tester.dragUntilVisible(find.text('Modifier mon profil'), find.byType(ListView), const Offset(0, -200));
    expect(find.text('Modifier mon profil'), findsOneWidget);
    expect(find.bySemanticsLabel('Étape 1 sur 5'), findsOneWidget);
    await tester.tap(find.text('Passer'));
    await tester.pumpAndSettle();

    // 2. The titles watched: a press marks one.
    expect(find.text('Ce que vous avez vu'), findsOneWidget);
    await tester.tap(_pressable('Fight Club, marquer comme vu'));
    await tester.pump();
    expect(_calls, ['watched 550 true']);
    await tester.tap(find.text('Continuer'));
    await tester.pumpAndSettle();

    // 3. The likes.
    expect(find.text('Vos coups de cœur'), findsOneWidget);
    await tester.tap(_pressable('Fight Club, J’aime'));
    await tester.pump();
    expect(_calls.last, 'liked 550 true');
    await tester.tap(find.text('Passer'));
    await tester.pumpAndSettle();

    // 4. The friends (no contacts here: the search of members only).
    expect(find.text('Retrouvez vos amis'), findsOneWidget);
    expect(find.text('Rechercher dans mes contacts'), findsNothing);
    await tester.tap(find.text('Passer'));
    await tester.pumpAndSettle();

    // 5. The accounts suggested, and « Terminer ».
    expect(find.text('Des comptes pour vous'), findsOneWidget);
    expect(find.text('Aucun compte à suggérer'), findsOneWidget);
    expect(find.text('Terminer'), findsOneWidget);
    expect(find.bySemanticsLabel('Étape 5 sur 5'), findsOneWidget);
  });
}
