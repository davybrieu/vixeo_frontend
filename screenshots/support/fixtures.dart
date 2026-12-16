/// Fake answers of the Vixeo API for the screenshots: invented titles and members, no network.
library;

/// A title of a list (home rows, search, recommendations).
Map<String, dynamic> title(
  int id,
  String name, {
  String type = 'movie',
  int year = 2025,
  double imdb = 7.4,
  int votes = 182000,
  List<String> genres = const ['Drame', 'Aventure'],
  int? runtime = 118,
  int? seasons,
}) => {
  'id': id,
  'type': type,
  'title': name,
  'overview':
      'Quand un phare isolé cesse de répondre, une ingénieure part seule sur l’île pour comprendre '
      'ce qui s’y passe, et découvre que le temps ne s’y écoule plus comme ailleurs.',
  'year': year,
  'date': '$year-03-14',
  'vote_average': imdb - 0.3,
  'ratings': {
    'imdb': {'id': 'tt$id', 'rating': imdb, 'votes': votes},
    'tmdb': {'rating': imdb - 0.3, 'votes': votes ~/ 9},
  },
  'summary': {
    'runtime': type == 'movie' ? runtime : null,
    'number_of_seasons': type == 'tv' ? (seasons ?? 3) : null,
    'genres': genres,
    'age_rating': 12,
  },
};

final _movies = [
  title(101, 'Le Phare du bout du monde', imdb: 7.8),
  title(102, 'Orbite 9', imdb: 6.9, genres: ['Science-Fiction', 'Thriller']),
  title(103, 'Les Heures claires', imdb: 8.1, genres: ['Drame']),
  title(104, 'Nord sauvage', imdb: 7.2, genres: ['Aventure']),
  title(105, 'Minuit à Lisbonne', imdb: 6.6, genres: ['Romance', 'Drame']),
  title(106, 'La Dernière Course', imdb: 7.0, genres: ['Action']),
  title(107, 'Sous la glace', imdb: 6.4, genres: ['Horreur']),
  title(108, 'Ce que la mer garde', imdb: 7.5),
];

final _shows = [
  title(201, 'Station Hélios', type: 'tv', imdb: 8.4, seasons: 4, genres: ['Science-Fiction', 'Drame']),
  title(202, 'Les Enquêtes de Margaux', type: 'tv', imdb: 7.6, seasons: 6, genres: ['Policier']),
  title(203, 'Haute Saison', type: 'tv', imdb: 7.1, seasons: 2, genres: ['Comédie']),
  title(204, 'Le Royaume d’ambre', type: 'tv', imdb: 8.7, seasons: 3, genres: ['Fantastique']),
  title(205, 'Brigade Nord', type: 'tv', imdb: 6.8, seasons: 5, genres: ['Action', 'Policier']),
  title(206, 'Les Sœurs Varenne', type: 'tv', imdb: 7.9, seasons: 1, genres: ['Drame']),
];

Map<String, dynamic> _section(String key, String name, String type, String list, List<Map<String, dynamic>> items) =>
    {'key': key, 'title': name, 'type': type, 'list': list, 'items': items, 'total': 480};

/// `GET /catalog/home`.
Map<String, dynamic> home() => {
  'featured': [_movies[0], _shows[0], _movies[2]],
  'sections': [
    _section('movie_trending', 'Films tendance', 'movie', 'trending', _movies),
    _section('tv_trending', 'Séries tendance', 'tv', 'trending', _shows),
    _section('movie_top_rated', 'Films les mieux notés', 'movie', 'top_rated', _movies.reversed.toList()),
    _section('tv_popular', 'Séries populaires', 'tv', 'popular', _shows.reversed.toList()),
  ],
};

/// The signed-in member (`GET /me`).
Map<String, dynamic> me() => {
  'data': {
    'id': 7,
    'name': 'Camille Roux',
    'email': 'camille@example.com',
    'providers': ['google'],
    'profile': {
      'id': 7,
      'name': 'Camille Roux',
      'username': 'camille',
      'bio': 'Films de science-fiction, séries policières et beaucoup trop de café.',
      'avatar': null,
      'cover': 'aurora',
      'onboarded': true,
      'registration_completed': true,
    },
  },
};

Map<String, dynamic> _person(int id, String name, String role, {bool crew = false}) => {
  'id': id,
  'name': name,
  if (crew) 'job': role else 'character': role,
  'known_for_department': crew ? 'Directing' : 'Acting',
  'profile_url': null,
};

/// `GET /catalog/movie/{id}`.
Map<String, dynamic> movie(int id) {
  final base = _movies.firstWhere((m) => m['id'] == id, orElse: () => _movies.first);
  return {
    'data': {
      ...base,
      'id': id,
      'tagline': 'Certaines lumières ne s’éteignent jamais.',
      'runtime': 118,
      'age_rating': 12,
      'vote_count': 20400,
      'genres': [
        {'id': 18, 'name': 'Drame'},
        {'id': 12, 'name': 'Aventure'},
        {'id': 9648, 'name': 'Mystère'},
      ],
      'cast': [
        _person(1, 'Léa Moreau', 'Anna Keller'),
        _person(2, 'Hugo Lambert', 'Le gardien'),
        _person(3, 'Inès Benali', 'Sarah'),
        _person(4, 'Paul Mercier', 'Le capitaine'),
        _person(5, 'Jeanne Dufour', 'Marthe'),
      ],
      'cast_count': 34,
      'crew': [
        {..._person(10, 'Claire Vasseur', 'Réalisation, Scénario', crew: true), 'jobs': ['Réalisation', 'Scénario']},
        {..._person(11, 'Malik Haddad', 'Musique', crew: true), 'jobs': ['Musique']},
        {..._person(12, 'Sofia Lind', 'Photographie', crew: true), 'jobs': ['Photographie']},
      ],
      'crew_count': 58,
      'recommended': _movies.where((m) => m['id'] != id).toList(),
      'recommended_count': 40,
      'trailers': [
        {'name': 'Bande-annonce officielle', 'url': 'https://www.youtube.com/watch?v=abc', 'type': 'Trailer'},
        {'name': 'Teaser', 'url': 'https://www.youtube.com/watch?v=def', 'type': 'Teaser'},
      ],
      'share_url': 'https://vixeo.app/title/movie/$id',
    },
  };
}

/// `GET /social/profiles/{username}`.
Map<String, dynamic> socialProfile() => {
  'data': {
    'id': 7,
    'username': 'camille',
    'name': 'Camille Roux',
    'bio': 'Films de science-fiction, séries policières et beaucoup trop de café.',
    'cover': 'aurora',
    'followers_count': 128,
    'following_count': 87,
    'is_self': true,
    'can_view': true,
    'reviews_count': 24,
    'watched_count': 312,
    'lists_count': 5,
    'episodes_count': 1840,
    'watch_minutes': 96000,
    'share_url': 'https://vixeo.app/member/camille',
  },
};

/// `GET /profiles/{id}/searches`.
Map<String, dynamic> recentSearches() => {
  'data': [
    {'id': 1, 'query': 'station hélios', 'searched_at': '2026-12-15T20:10:00+01:00'},
    {'id': 2, 'query': 'films d’horreur', 'searched_at': '2026-12-14T21:00:00+01:00'},
    {'id': 3, 'query': 'claire vasseur', 'searched_at': '2026-12-12T18:30:00+01:00'},
  ],
};

/// `GET /catalog/genres`.
Map<String, dynamic> genres() => {
  'movie': [
    {'id': 28, 'name': 'Action'},
    {'id': 12, 'name': 'Aventure'},
    {'id': 35, 'name': 'Comédie'},
    {'id': 18, 'name': 'Drame'},
    {'id': 27, 'name': 'Horreur'},
  ],
  'tv': [
    {'id': 18, 'name': 'Drame'},
    {'id': 80, 'name': 'Policier'},
  ],
};

/// Any list the screenshots don't fill: empty, with the counters set to zero.
Map<String, dynamic> emptyList() => {
  'data': <Object>[],
  'meta': {'page': 1, 'total_pages': 1, 'total_results': 0, 'total': 0},
  'unread_count': 0,
};
