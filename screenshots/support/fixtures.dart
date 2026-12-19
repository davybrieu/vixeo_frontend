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

/// Camille's statistics (`/social/profiles/camille/statistics`).
Map<String, Object?> statistics() {
  final year = DateTime.now().year;
  return {
    'data': {
      'year': null,
      'period': 'all',
      'type': null,
      'figures': {
        'titles': 148,
        'movies': 96,
        'shows': 52,
        'episodes': 1214,
        'minutes': (3 * 30 * 24 + 21 * 24 + 9) * 60,
        'rewatches': 14,
        'reviews': 63,
        'comments': 21,
        'average_rating': 7.4,
        'liked': 88,
        'to_watch': 41,
        'active_days': 210,
        'longest_streak': 18,
      },
      'genres': [
        {'name': 'Science-Fiction', 'count': 41, 'share': 0.28},
        {'name': 'Drame', 'count': 36, 'share': 0.24},
        {'name': 'Thriller', 'count': 22, 'share': 0.15},
        {'name': 'Comédie', 'count': 18, 'share': 0.12},
        {'name': 'Animation', 'count': 9, 'share': 0.06},
      ],
      'months': [
        for (var m = 1; m <= 12; m++) {'month': '$year-${m.toString().padLeft(2, '0')}', 'count': [8, 12, 9, 15, 11, 7, 14, 18, 10, 13, 16, 9][m - 1]},
      ],
      'timeline': [
        for (var m = 1; m <= 12; m++) {'date': '$year-${m.toString().padLeft(2, '0')}', 'count': [8, 12, 9, 15, 11, 7, 14, 18, 10, 13, 16, 9][m - 1]},
      ],
      'timeline_unit': 'month',
      'weekdays': [9, 7, 11, 8, 14, 22, 19],
      'hours': [3, 1, 0, 0, 0, 0, 0, 1, 2, 1, 1, 2, 3, 2, 2, 3, 4, 5, 7, 9, 14, 16, 12, 6],
      'decades': [
        {'decade': 1990, 'count': 12},
        {'decade': 2000, 'count': 21},
        {'decade': 2010, 'count': 48},
        {'decade': 2020, 'count': 67},
      ],
      'ratings': [0, 1, 2, 3, 6, 9, 14, 16, 8, 4],
      'top_shows': [
        {'id': 201, 'title': 'Station Hélios', 'poster_url': null, 'episodes': 42},
        {'id': 202, 'title': 'Les Veilleurs', 'poster_url': null, 'episodes': 30},
      ],
      'best_rated': [],
      'personality': null,
      'styles': [
        {'key': 'cinephile', 'name': 'Cinéphile', 'emoji': '🎬', 'description': 'Vous regardez plus de films que de séries.', 'top_percent': 3},
        {'key': 'night_owl', 'name': 'Oiseau de nuit', 'emoji': '🦉', 'description': 'Vos visionnages commencent quand tout le monde dort.', 'top_percent': 12},
        {'key': 'weekend_watcher', 'name': 'Spectateur du week-end', 'emoji': '🛋️', 'description': 'Le week-end, c’est canapé et écran.', 'top_percent': 27},
      ],
    },
  };
}

/// `GET /cinemas/{id}`: the page of a cinema (19/12/2026).
Map<String, dynamic> cinema(String id) {
  final now = DateTime.now();
  String day(int i) {
    final d = DateTime(now.year, now.month, now.day + i);
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  Map<String, dynamic> showtime(String id, String time, String end, String version, String format, String room) => {
    'id': id,
    'starts_at': '${day(0)}T$time:00',
    'time': time,
    'version': version,
    'format': format,
    'is_3d': false,
    'room': room,
    'end_time': end,
    'ads_minutes': 15,
    'booking_url': 'https://example.test/booking/$id',
  };

  return {
    'data': {
      'id': id,
      'name': 'Le Grand Écran Bastille',
      'address': '4 boulevard Beaumarchais',
      'city': 'Paris',
      'postal_code': '75011',
      'lat': 48.8533,
      'lng': 2.3692,
      'distance_km': 1.2,
      'website': 'https://example.test',
      'logo_url': null,
      'image': null,
      'chain': 'UGC',
      'technologies': ['IMAX', 'DOLBY', 'SCREENX'],
      'formats': ['2D', '3D'],
      'accepted_passes': ['UGC Illimité', 'Carte Cinéma 5 places'],
      'screens': null,
      'art_et_essai': true,
      'date': day(0),
      'dates': [day(0), day(1), day(2), day(4)],
      'movies': [
        {
          'id': 'm1',
          'title': 'Le Dernier Horizon',
          'duration_min': 132,
          'tmdb_id': 101,
          'genres': ['Science-fiction', 'Aventure'],
          'showtimes': [
            showtime('a', '14:15', '16:47', 'VF', '2D', 'Salle 3'),
            showtime('b', '20:30', '23:02', 'VOSTFR', 'IMAX', 'Salle 1'),
          ],
        },
        {
          'id': 'm2',
          'title': 'Les Jours tranquilles',
          'duration_min': 98,
          'genres': ['Comédie'],
          'showtimes': [showtime('c', '18:00', '19:53', 'VF', 'DOLBY', 'Salle 5')],
        },
      ],
      'neighbours': [
        {'id': 'n1', 'name': 'Cinéma du Faubourg', 'city': 'Paris', 'distance_km': 0.8, 'logo_url': null},
        {'id': 'n2', 'name': 'Studio des Arcades', 'city': 'Paris', 'distance_km': 2.4, 'logo_url': null},
      ],
    },
  };
}

/// `GET /catalog/person/{id}`.
Map<String, dynamic> person(int id) => {
  'data': {
    'id': id,
    'name': 'Léa Morel',
    'biography':
        'Née à Lyon, Léa Morel se forme au théâtre avant de rejoindre le cinéma, où elle enchaîne les '
        'premiers rôles dans des films d’aventure et des drames. Elle partage aujourd’hui son temps '
        'entre les plateaux et la mise en scène, et prépare son premier long métrage.',
    'birthday': '1991-09-01',
    'place_of_birth': 'Lyon, France',
    'known_for_department': 'Acting',
    'profile_url': null,
    'movies': _movies,
    'shows': _shows,
    'movies_count': 39,
    'shows_count': 6,
  },
};
