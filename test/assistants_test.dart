import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vixeo/core/api/api_client.dart';
import 'package:vixeo/core/api/api_exception.dart';
import 'package:vixeo/core/theme.dart';
import 'package:vixeo/features/assistants/assistants.dart';
import 'package:vixeo/features/assistants/assistants_screen.dart';
import 'package:vixeo/features/assistants/authorize_screen.dart';
import 'package:vixeo/features/auth/models.dart';
import 'package:vixeo/features/auth/session.dart';

/*
 * « Assistants IA » (vixeo_backend/docs/assistants-ia.md): the list, the page of an assistant,
 * and « Autoriser l’accès ».
 */

class _Signed extends SessionController {
  @override
  SessionState build() => SessionState(
    status: SessionStatus.signedIn,
    token: 't',
    user: const User(id: 1, name: 'Davy', email: 'davy@exemple.fr'),
    profile: Profile.fromJson({'id': 1, 'name': 'Léa', 'username': 'lea'}),
  );
}

class _Repository extends AssistantsRepository {
  _Repository() : super(ApiClient(token: () => null));

  final calls = <String>[];
  bool expired = false;
  final connected = [
    AssistantConnection(id: 4, name: 'Claude', connectedAt: DateTime(2026, 12, 14), lastUsedAt: DateTime(2026, 12, 15)),
  ];

  @override
  Future<List<AssistantConnection>> connections() async => [...connected];

  @override
  Future<void> disconnect(int id) async {
    calls.add('disconnect $id');
    connected.removeWhere((connection) => connection.id == id);
  }

  @override
  Future<AssistantRequest> lookup(String request) async {
    calls.add('lookup $request');
    if (expired) throw const ApiException('Cette demande a expiré.', status: 410);
    return const AssistantRequest(clientName: 'Claude', redirectHost: 'claude.ai');
  }

  @override
  Future<String> answer(String request, {required bool allow}) async {
    calls.add('${allow ? 'approve' : 'deny'} $request');
    return 'https://claude.ai/api/mcp/auth_callback?code=abc&state=xyz';
  }
}

Widget _app(String initial, _Repository repository, {List<Override> overrides = const []}) {
  final router = GoRouter(
    initialLocation: initial,
    routes: [
      GoRoute(path: AssistantsScreen.location, builder: (_, _) => const AssistantsScreen()),
      GoRoute(
        path: '${AssistantsScreen.location}/:assistant',
        builder: (_, state) => AssistantScreen(assistant: Assistant.parse(state.pathParameters['assistant'])!),
      ),
      GoRoute(
        path: AssistantAuthorizeScreen.location,
        builder: (_, state) => AssistantAuthorizeScreen(request: state.uri.queryParameters['request'] ?? ''),
      ),
    ],
  );
  return ProviderScope(
    overrides: [
      sessionProvider.overrideWith(_Signed.new),
      assistantsRepositoryProvider.overrideWithValue(repository),
      ...overrides,
    ],
    child: MaterialApp.router(theme: buildVixeoTheme(), routerConfig: router),
  );
}

void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(430, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  test('each assistant has its English address', () {
    expect(Assistant.values.map((a) => a.slug), ['claude', 'chatgpt', 'gemini', 'grok', 'le-chat', 'other']);
    for (final assistant in Assistant.values) {
      expect(Assistant.parse(assistant.slug), assistant);
    }
    expect(Assistant.parse('bard'), isNull);
    expect(mcpAddress, endsWith('/mcp'));
  });

  test('the connected assistants and the requests are read from the API', () {
    final connection = AssistantConnection.fromJson({
      'id': 3,
      'name': 'ChatGPT',
      'connected_at': '2026-12-15T10:00:00+00:00',
      'last_used_at': null,
    });
    expect(connection.id, 3);
    expect(connection.name, 'ChatGPT');
    expect(connection.connectedAt, isNotNull);
    expect(connection.lastUsedAt, isNull);
    final request = AssistantRequest.fromJson({'client_name': 'Le Chat', 'redirect_host': null});
    expect(request.clientName, 'Le Chat');
    expect(request.redirectHost, isNull);
  });

  testWidgets('« Assistants IA »: the assistants, the connected ones, examples, then a page per assistant', (
    tester,
  ) async {
    _phone(tester);
    final repository = _Repository();
    await tester.pumpWidget(_app(AssistantsScreen.location, repository));
    await tester.pumpAndSettle();

    expect(find.text('Assistants IA'), findsOneWidget);
    for (final name in ['ChatGPT', 'Gemini', 'Grok', 'Le Chat', 'Autre assistant']) {
      expect(find.text(name), findsOneWidget, reason: name);
    }
    // « Claude » twice: an assistant of the list, and connected.
    expect(find.text('Claude'), findsNWidgets(2));
    expect(find.text('CONNECTÉS À VOTRE COMPTE'), findsOneWidget);
    expect(find.text('Ensuite, demandez par exemple'), findsOneWidget);
    expect(find.text('« Qu’est-ce que je regarde ce soir ? »'), findsOneWidget);
    // No button fixed at the bottom (developer's request, 15/12/2026).
    expect(find.text('Connecter un assistant IA'), findsNothing);

    // Disconnected after a confirmation.
    await tester.tap(find.text('Déconnecter'));
    await tester.pumpAndSettle();
    expect(find.text('Déconnecter « Claude » ?'), findsOneWidget);
    await tester.tap(find.text('Déconnecter').last);
    await tester.pumpAndSettle();
    expect(repository.calls, contains('disconnect 4'));
    expect(find.text('CONNECTÉS À VOTRE COMPTE'), findsNothing);

    await tester.tap(find.text('Le Chat'));
    await tester.pumpAndSettle();
    expect(find.text('Connecter Le Chat'), findsOneWidget);
    expect(find.text('COMMENT ÇA MARCHE'), findsOneWidget);
    expect(find.text('Copiez l’adresse de Vixeo :'), findsOneWidget);
    expect(find.text(mcpAddress), findsOneWidget);
    expect(find.textContaining('seul un admin'), findsOneWidget);
    // No « Ouvrir Le Chat » (developer's request, 15/12/2026): the address is copied from step 1.
    expect(find.text('Ouvrir Le Chat'), findsNothing);
  });

  testWidgets('« Autre assistant »: the address and what to do', (tester) async {
    _phone(tester);
    await tester.pumpWidget(_app('${AssistantsScreen.location}/other', _Repository()));
    await tester.pumpAndSettle();

    expect(find.text('Autre assistant'), findsOneWidget);
    expect(find.textContaining('Perplexity'), findsOneWidget);
    expect(find.text(mcpAddress), findsOneWidget);
    expect(find.text('COMMENT ÇA MARCHE'), findsNothing);
  });

  testWidgets('« Autoriser l’accès »: the assistant and what it may do, then back to it', (tester) async {
    _phone(tester);
    final repository = _Repository();
    await tester.pumpWidget(_app('${AssistantAuthorizeScreen.location}?request=r1', repository));
    await tester.pumpAndSettle();

    expect(find.text('Connecter Claude à Vixeo ?'), findsOneWidget);
    expect(find.textContaining('claude.ai'), findsOneWidget);
    expect(find.textContaining('Marquer des titres comme vus'), findsOneWidget);

    await tester.tap(find.text('Autoriser'));
    await tester.pumpAndSettle();
    expect(repository.calls, ['lookup r1', 'approve r1']);
    expect(find.text('Claude est connecté'), findsOneWidget);
  });

  testWidgets('« Autoriser l’accès »: refused', (tester) async {
    _phone(tester);
    final repository = _Repository();
    await tester.pumpWidget(_app('${AssistantAuthorizeScreen.location}?request=r2', repository));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Refuser'));
    await tester.pumpAndSettle();
    expect(repository.calls, ['lookup r2', 'deny r2']);
    expect(find.text('Accès refusé'), findsOneWidget);
  });

  testWidgets('« Autoriser l’accès »: an expired request', (tester) async {
    _phone(tester);
    final expired = _Repository()..expired = true;
    await tester.pumpWidget(_app('${AssistantAuthorizeScreen.location}?request=r3', expired));
    await tester.pumpAndSettle();
    expect(find.text('Demande expirée'), findsOneWidget);
  });
}
