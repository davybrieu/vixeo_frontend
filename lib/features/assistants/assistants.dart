import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../../core/config.dart';
import '../auth/session.dart';

/// « Assistants IA » (« Paramètres » → « Assistants IA », developer's request, 15/12/2026, after
/// Bingers; API: vixeo_backend/docs/assistants-ia.md): the member connects Vixeo to their own AI
/// assistant through its MCP server, then asks it what to watch or to mark an episode as watched,
/// in the chat. Vixeo calls no AI model itself.

/// The address given to the assistants: the MCP server of the API (`https://api.vixeo.app/mcp`).
String get mcpAddress => '${AppConfig.apiUrl.replaceAll(RegExp(r'/+$'), '')}/mcp';

/// Questions to ask once connected, on the list and on each assistant's page.
const assistantExamples = [
  'Qu’est-ce que je regarde ce soir ?',
  'Marque le dernier épisode de Severance comme vu.',
  'Quelles séries j’ai laissées en plein milieu ?',
];

/// Colors of the assistants' tiles: like the icons of the settings (`SettingsColors`), the only
/// colors other than the charter's, so that each assistant is recognized at a glance.
abstract final class AssistantColors {
  static const claude = Color(0xFFD97757);
  static const chatgpt = Color(0xFF000000);
  static const gemini = Color(0xFF3B82F6);
  static const grok = Color(0xFF000000);
  static const leChat = Color(0xFFFA500F);
  static const other = Color(0xFF8E8E93);
}

/// The assistants of the page, in its order, with how to add Vixeo in each (their own menus keep
/// their names, often in English). Generic icons: no brand logo is drawn by the app.
enum Assistant {
  claude(
    label: 'Claude',
    icon: Icons.flare_rounded,
    color: AssistantColors.claude,
    url: 'https://claude.ai/customize/connectors',
    info: 'Avec un compte gratuit, Claude accepte un connecteur personnalisé. Dans une organisation (Team, '
        'Enterprise), seul un propriétaire peut l’ajouter.',
    steps: [
      'Dans Claude, sur le web ou dans l’appli, ouvrez Customize › Connectors, puis touchez « Add custom connector ».',
      'Nommez-le Vixeo, collez l’adresse, touchez Add, puis Connect : connectez-vous avec Vixeo et autorisez l’accès.',
    ],
  ),
  chatgpt(
    label: 'ChatGPT',
    icon: Icons.chat_bubble_rounded,
    color: AssistantColors.chatgpt,
    url: 'https://chatgpt.com/#settings/Connectors',
    info: 'Sur chatgpt.com, avec le mode développeur. Selon votre abonnement, ChatGPT peut se limiter à la '
        'lecture : il répond à vos questions, sans marquer de titres comme vus.',
    steps: [
      'Sur chatgpt.com, ouvrez Settings › Apps › Advanced settings et activez Developer mode.',
      'Touchez « Create app », nommez-la Vixeo, collez l’adresse, choisissez OAuth, puis connectez-vous avec Vixeo '
          'et autorisez l’accès.',
    ],
  ),
  gemini(
    label: 'Gemini',
    icon: Icons.auto_awesome_rounded,
    color: AssistantColors.gemini,
    url: 'https://gemini.google.com',
    info: 'Pour l’instant, Gemini ajoute des apps personnalisées sur le web, pour les comptes personnels aux '
        'États-Unis, avec l’activité des applis Gemini activée.',
    steps: [
      'Dans Gemini sur le web, ouvrez Settings › Connected Apps.',
      'Sous Custom apps, collez l’adresse, puis connectez-vous avec Vixeo et autorisez l’accès.',
    ],
  ),
  grok(
    label: 'Grok',
    icon: Icons.bolt_rounded,
    color: AssistantColors.grok,
    url: 'https://grok.com/connectors',
    info: 'Les connecteurs personnalisés sont réservés aux abonnements payants de Grok.',
    steps: [
      'Sur grok.com, ouvrez Connectors, touchez « New Connector », puis Custom.',
      'Nommez-le Vixeo, collez l’adresse, touchez Add Connector, puis connectez-vous avec Vixeo et autorisez '
          'l’accès.',
    ],
  ),
  leChat(
    label: 'Le Chat',
    icon: Icons.pets_rounded,
    color: AssistantColors.leChat,
    url: 'https://chat.mistral.ai',
    info: 'Dans un espace d’équipe, seul un admin peut ajouter un connecteur personnalisé.',
    steps: [
      'Dans Le Chat, ouvrez Connectors, touchez Add Connector, puis Custom MCP Connector.',
      'Nommez-le Vixeo, collez l’adresse, touchez Connect, puis connectez-vous avec Vixeo et autorisez l’accès.',
    ],
  ),
  other(
    label: 'Autre assistant',
    icon: Icons.more_horiz_rounded,
    color: AssistantColors.other,
    url: null,
    info: null,
    steps: [
      'Dans votre assistant, ajoutez un connecteur personnalisé ou un serveur MCP, collez l’adresse, puis '
          'connectez-vous avec Vixeo et autorisez l’accès.',
    ],
  );

  const Assistant({
    required this.label,
    required this.icon,
    required this.color,
    required this.url,
    required this.info,
    required this.steps,
  });

  /// Its name, shown (« Le Chat »).
  final String label;
  final IconData icon;
  final Color color;

  /// Where its connectors are added (« Ouvrir … »); null for « Autre assistant ».
  final String? url;

  /// A limit of the assistant, in a card above the steps.
  final String? info;

  /// What to do after copying the address (step 1).
  final List<String> steps;

  /// The address of its page, in English (`/settings/assistants/le-chat`): the enum's own name
  /// (`claude`, `chatgpt`…), with a dash for « Le Chat ».
  String get slug => switch (this) {
    leChat => 'le-chat',
    _ => name,
  };

  /// Its official logo, when one was added (`assets/images/assistants/claude.png`…: a square PNG,
  /// see the README of the folder); else the generic [icon] on [color].
  String get logoAsset => 'assets/images/assistants/$slug.png';

  static Assistant? parse(String? value) {
    for (final assistant in values) {
      if (assistant.slug == value) return assistant;
    }
    return null;
  }
}

/// An assistant connected to the account (`GET /me/assistants`).
class AssistantConnection {
  const AssistantConnection({required this.id, required this.name, this.connectedAt, this.lastUsedAt});

  final int id;

  /// As the assistant named itself (« Claude », « ChatGPT »…).
  final String name;
  final DateTime? connectedAt;
  final DateTime? lastUsedAt;

  factory AssistantConnection.fromJson(Map<String, dynamic> json) => AssistantConnection(
    id: (json['id'] as num).toInt(),
    name: json['name'] as String? ?? 'Assistant IA',
    connectedAt: DateTime.tryParse(json['connected_at'] as String? ?? '')?.toLocal(),
    lastUsedAt: DateTime.tryParse(json['last_used_at'] as String? ?? '')?.toLocal(),
  );
}

/// An assistant asking to use the account (`POST /assistants/authorizations/lookup`).
class AssistantRequest {
  const AssistantRequest({required this.clientName, this.redirectHost});

  final String clientName;

  /// The site it goes back to (« claude.ai »); null for an app of the computer.
  final String? redirectHost;

  factory AssistantRequest.fromJson(Map<String, dynamic> json) => AssistantRequest(
    clientName: json['client_name'] as String? ?? 'Assistant IA',
    redirectHost: json['redirect_host'] as String?,
  );
}

class AssistantsRepository {
  AssistantsRepository(this._api);

  final ApiClient _api;

  Future<List<AssistantConnection>> connections() async {
    final json = await _api.get('/me/assistants');
    return [
      for (final raw in (json['data'] as List? ?? const []).whereType<Map<String, dynamic>>())
        AssistantConnection.fromJson(raw),
    ];
  }

  Future<void> disconnect(int id) => _api.delete('/me/assistants/$id');

  Future<AssistantRequest> lookup(String request) async {
    final json = await _api.post('/assistants/authorizations/lookup', body: {'request': request});
    return AssistantRequest.fromJson(json['data'] as Map<String, dynamic>);
  }

  /// Where the browser goes next: back to the assistant, with the code or the refusal.
  Future<String> answer(String request, {required bool allow}) async {
    final json = await _api.post(
      '/assistants/authorizations/${allow ? 'approve' : 'deny'}',
      body: {'request': request},
    );
    return (json['data'] as Map<String, dynamic>)['redirect_url'] as String;
  }
}

final assistantsRepositoryProvider = Provider<AssistantsRepository>(
  (ref) => AssistantsRepository(ref.read(apiClientProvider)),
);

final assistantConnectionsProvider = FutureProvider.autoDispose<List<AssistantConnection>>(
  (ref) => ref.read(assistantsRepositoryProvider).connections(),
);
