import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../auth/session.dart';

/// The apps whose history Vixeo imports (vixeo_backend/docs/import.md), with how to export it
/// from each (« Paramètres » → « Importer mes données », developer's request, 07/12/2026, like
/// Bingers).
enum ImportSource {
  letterboxd('Letterboxd', 'Films vus, notes, critiques, « À voir » et J’aime'),
  trakt('Trakt', 'Films et épisodes vus, notes et « À voir »'),
  tvtime('TV Time', 'Séries suivies et épisodes vus'),
  simkl('Simkl', 'Films, séries et animés, statut et notes'),
  betaseries('BetaSeries', 'Séries et films, statut et notes'),
  refract('Refract', 'Films vus et notes'),
  imdb('IMDb', 'Notes et liste de suivi'),
  other('Autre appli', 'Un fichier CSV ou JSON');

  const ImportSource(this.label, this.summary);

  /// The name of the app.
  final String label;

  /// What Vixeo reads from it.
  final String summary;

  /// The value of the API (`source`) and of the page's address.
  String get slug => name;

  static ImportSource? parse(String? value) {
    for (final source in values) {
      if (source.slug == value) return source;
    }
    return null;
  }

  /// How to get the file, step by step.
  List<String> get steps => switch (this) {
    letterboxd => const [
      'Sur un ordinateur, connectez-vous à letterboxd.com.',
      'Ouvrez « Settings », puis l’onglet « Data ».',
      'Appuyez sur « Export your data » : Letterboxd prépare un fichier ZIP.',
      'Téléchargez le ZIP et choisissez-le ici, sans l’ouvrir ni le décompresser.',
    ],
    trakt => const [
      'Connectez-vous à trakt.tv dans un navigateur.',
      'Ouvrez « Settings », puis « Data ».',
      'Dans « Export », demandez l’export de vos données : Trakt prépare un fichier ZIP.',
      'Téléchargez le ZIP (ou ses fichiers JSON) et choisissez-le ici.',
    ],
    tvtime => const [
      'TV Time n’a pas de bouton d’export : demandez une copie de vos données à TV Time (droit d’accès du RGPD), '
          'depuis le formulaire « Privacy » de son site ou en écrivant à son support.',
      'Indiquez l’adresse e-mail de votre compte TV Time.',
      'Vous recevez un e-mail avec un fichier ZIP (fichiers CSV, dont « seen_episode.csv »).',
      'Choisissez ce ZIP ici, sans le décompresser.',
    ],
    simkl => const [
      'Connectez-vous à simkl.com.',
      'Ouvrez « Settings », puis « Data » (« Export / Backup »).',
      'Exportez vos listes en CSV ou en JSON.',
      'Choisissez le fichier ici.',
    ],
    betaseries => const [
      'Connectez-vous à betaseries.com.',
      'Ouvrez « Mon compte », puis « Paramètres ».',
      'Dans « Mes données », exportez vos séries et vos films (CSV).',
      'Choisissez le fichier ici.',
    ],
    refract => const [
      'Ouvrez l’appli Refract.',
      'Dans ses réglages, exportez vos données (CSV ou JSON).',
      'Enregistrez le fichier sur l’appareil, puis choisissez-le ici.',
    ],
    imdb => const [
      'Connectez-vous à imdb.com.',
      'Ouvrez « Vos notes » (« Your ratings »), puis le menu « … » et « Exporter » : IMDb prépare un CSV.',
      'Faites de même depuis votre liste de suivi (« Watchlist ») si vous le souhaitez.',
      'Téléchargez chaque fichier depuis « Exports » et choisissez-le ici, un à la fois.',
    ],
    other => const [
      'Exportez vos données depuis l’autre appli, en CSV ou en JSON.',
      'Vixeo reconnaît les colonnes par leur nom : titre, année, type (film ou série), identifiant IMDb ou '
          'TMDb, saison et épisode, note, date et statut.',
      'Choisissez le fichier ici.',
    ],
  };
}

/// An import of a file (`GET /me/imports/{id}`).
class ProfileImport {
  const ProfileImport({
    required this.id,
    required this.source,
    required this.status,
    this.fileName,
    this.counts = const {},
    this.error,
    this.createdAt,
  });

  factory ProfileImport.fromJson(Map<String, dynamic> json) => ProfileImport(
    id: (json['id'] as num).toInt(),
    source: ImportSource.parse(json['source'] as String?) ?? ImportSource.other,
    status: json['status'] as String? ?? 'pending',
    fileName: json['file_name'] as String?,
    counts: {
      for (final entry in (json['counts'] is Map ? json['counts'] as Map : const {}).entries)
        if (entry.value is num) '${entry.key}': (entry.value as num).toInt(),
    },
    error: json['error'] as String?,
    createdAt: DateTime.tryParse(json['created_at'] as String? ?? '')?.toLocal(),
  );

  final int id;
  final ImportSource source;

  /// `pending`, `running`, `done` or `failed`.
  final String status;
  final String? fileName;

  /// `rows`, `found`, `not_found`, `watched`, `episodes`, `ratings`, `watchlist`, `liked`.
  final Map<String, int> counts;

  /// Why it failed, in French.
  final String? error;
  final DateTime? createdAt;

  bool get isDone => status == 'done';
  bool get isFailed => status == 'failed';
  bool get isFinished => isDone || isFailed;

  int count(String key) => counts[key] ?? 0;

  /// One line: where it stands.
  String get statusLabel => switch (status) {
    'done' => 'Terminé',
    'failed' => 'Échec',
    'running' => 'En cours',
    _ => 'En attente',
  };
}

class ImportRepository {
  ImportRepository(this._api);

  final ApiClient _api;

  /// The 10 latest imports of the profile.
  Future<List<ProfileImport>> list() async => [
    for (final item in (await _api.get('/me/imports'))['data'] as List? ?? const [])
      if (item is Map<String, dynamic>) ProfileImport.fromJson(item),
  ];

  Future<ProfileImport> get(int id) async =>
      ProfileImport.fromJson((await _api.get('/me/imports/$id'))['data'] as Map<String, dynamic>);

  /// Sends the file; the API imports it in the background (`pending`).
  Future<ProfileImport> upload({
    required ImportSource source,
    required Stream<List<int>> Function() stream,
    required int length,
    required String filename,
  }) async => ProfileImport.fromJson(
    (await _api.upload(
          '/me/imports',
          stream: stream,
          length: length,
          filename: filename,
          fields: {'source': source.slug},
        ))['data']
        as Map<String, dynamic>,
  );
}

final importRepositoryProvider = Provider<ImportRepository>((ref) => ImportRepository(ref.watch(apiClientProvider)));

/// The latest imports (« Importer mes données »).
final importsProvider = FutureProvider.autoDispose<List<ProfileImport>>(
  (ref) => ref.watch(importRepositoryProvider).list(),
);
