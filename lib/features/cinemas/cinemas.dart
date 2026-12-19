import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../../core/local_store.dart';
import '../auth/session.dart';
import '../catalog/catalog_repository.dart';
import '../catalog/models.dart';
import '../search/search_filters.dart';
import 'location.dart';

// « Sorties »: the cinemas near a place, their films and their showtimes (developer's request,
// 30/11/2026). The API keeps a copy of MesSéances' showtimes (vixeo_backend/docs/cinemas.md):
// the app never talks to MesSéances.

/// A showtime: « 20:30 », its version (VF, VOST…), its format (IMAX, 3D…).
class CinemaShowtime {
  const CinemaShowtime({
    required this.id,
    required this.time,
    this.startsAt,
    this.version,
    this.audioLanguage,
    this.subtitleLanguage,
    this.format,
    this.is3d = false,
    this.room,
    this.bookingUrl,
    this.endTime,
    this.adsMinutes,
  });

  factory CinemaShowtime.fromJson(Map<String, dynamic> json) => CinemaShowtime(
    id: json['id']?.toString() ?? '',
    time: json['time'] as String? ?? '',
    startsAt: DateTime.tryParse(json['starts_at'] as String? ?? ''),
    version: json['version'] as String?,
    audioLanguage: json['audio_language'] as String?,
    subtitleLanguage: json['subtitle_language'] as String?,
    format: json['format'] as String?,
    is3d: json['is_3d'] == true,
    room: json['room'] as String?,
    bookingUrl: json['booking_url'] as String?,
    endTime: json['end_time'] as String?,
    adsMinutes: json['ads_minutes'] as int?,
  );

  final String id;

  /// At the cinema's clock: « 20:30 ».
  final String time;
  final DateTime? startsAt;

  /// MesSéances values: `VF`, `VOF`, `VO`, `VOSTFR`, `VF_SME`, `VFSTF`, `UNKNOWN`.
  final String? version;
  final String? audioLanguage;
  final String? subtitleLanguage;

  /// `2D`, `3D`, `IMAX`, `4DX`, `DOLBY`…
  final String? format;
  final bool is3d;
  final String? room;
  final String? bookingUrl;

  /// « 22:45 »: the end given by the cinema, else the one MesSéances estimates (film and ads);
  /// null: unknown.
  final String? endTime;

  /// Minutes of ads and trailers before the film, as estimated; null: unknown.
  final int? adsMinutes;

  /// What the chip shows after the time (nothing for an unknown version).
  String? get versionLabel => switch (version) {
    'VF' => 'VF',
    'VO' => 'VO',
    'VOF' => 'VOF',
    'VOSTFR' => 'VOSTFR',
    'VF_SME' => 'VF SME',
    'VFSTF' => 'VFSTF',
    _ => null,
  };

  /// For the screen readers: « version originale sous-titrée ».
  String? get versionName => switch (version) {
    'VF' => 'version française',
    'VO' => 'version originale',
    'VOF' => 'version originale française',
    'VOSTFR' => 'version originale sous-titrée en français',
    'VF_SME' => 'version française sous-titrée pour sourds et malentendants',
    'VFSTF' => 'version française sous-titrée',
    _ => null,
  };

  /// A special room or projection: « IMAX », « 3D », « Dolby » (nothing for an ordinary 2D).
  String? get formatLabel {
    final value = format?.toUpperCase();
    final label = switch (value) {
      null || '' || '2D' || 'UNKNOWN' => null,
      'DOLBY' => 'Dolby',
      'SCREENX' => 'ScreenX',
      _ => value,
    };
    if (label == null && is3d) return '3D';
    return label;
  }
}

/// A film shown by a cinema, with its showtimes of the day.
class CinemaFilm {
  const CinemaFilm({
    required this.id,
    required this.title,
    this.originalTitle,
    this.year,
    this.durationMin,
    this.director,
    this.posterUrl,
    this.tmdbId,
    this.genres = const [],
    this.minAge,
    this.showtimes = const [],
  });

  factory CinemaFilm.fromJson(Map<String, dynamic> json) => CinemaFilm(
    id: json['id']?.toString() ?? '',
    title: json['title'] as String? ?? '',
    originalTitle: json['original_title'] as String?,
    year: json['year'] as int?,
    durationMin: json['duration_min'] as int?,
    director: json['director'] as String?,
    posterUrl: json['poster_url'] as String?,
    tmdbId: json['tmdb_id'] as int?,
    genres: [
      for (final genre in json['genres'] is List ? json['genres'] as List : const [])
        if (genre is String && genre.isNotEmpty) genre,
    ],
    minAge: json['min_age'] as int?,
    showtimes: [
      for (final showtime in json['showtimes'] is List ? json['showtimes'] as List : const [])
        if (showtime is Map<String, dynamic>) CinemaShowtime.fromJson(showtime),
    ],
  );

  final String id;
  final String title;
  final String? originalTitle;
  final int? year;
  final int? durationMin;
  final String? director;
  final String? posterUrl;

  /// The film's page in Vixeo (`/title/movie/{tmdbId}`), when MesSéances knows it.
  final int? tmdbId;
  final List<String> genres;
  final int? minAge;
  final List<CinemaShowtime> showtimes;

  /// « 2 h 46 · Science-fiction · 12+ ».
  String get facts => [
    if (durationMin != null && durationMin! > 0) formatRuntime(durationMin),
    ...genres.take(2),
    if (minAge != null && minAge! > 0) '$minAge+',
  ].join(' · ');
}

/// A cinema near the place, with its films of the day.
class NearbyCinema {
  const NearbyCinema({
    required this.id,
    required this.name,
    required this.distanceKm,
    this.address,
    this.city,
    this.postalCode,
    this.website,
    this.ticketingUrl,
    this.logoUrl,
    this.films = const [],
  });

  factory NearbyCinema.fromJson(Map<String, dynamic> json) => NearbyCinema(
    id: json['id']?.toString() ?? '',
    name: json['name'] as String? ?? '',
    distanceKm: (json['distance_km'] as num?)?.toDouble() ?? 0,
    address: json['address'] as String?,
    city: json['city'] as String?,
    postalCode: json['postal_code'] as String?,
    website: json['website'] as String?,
    ticketingUrl: json['ticketing_url'] as String?,
    logoUrl: json['logo_url'] as String?,
    films: [
      for (final film in json['movies'] is List ? json['movies'] as List : const [])
        if (film is Map<String, dynamic>) CinemaFilm.fromJson(film),
    ],
  );

  final String id;
  final String name;
  final double distanceKm;
  final String? address;
  final String? city;
  final String? postalCode;
  final String? website;
  final String? ticketingUrl;

  /// The icon of the cinema's website, served by the API; null: its initials.
  final String? logoUrl;
  final List<CinemaFilm> films;

  /// « 1 rue du Faubourg · Paris ».
  String get where => [
    if (address != null && address!.isNotEmpty) address!,
    if (city != null && city!.isNotEmpty) city!,
  ].join(' · ');

  /// « UG » for « UGC Ciné Cité » (shown when there is no logo).
  String get initials {
    final words = name.split(RegExp(r'\s+')).where((w) => w.isNotEmpty && RegExp(r'[A-Za-zÀ-ÿ0-9]').hasMatch(w[0]));
    return words.take(2).map((w) => w[0].toUpperCase()).join();
  }
}

/// A cinema near another one, on the page of a cinema.
class NeighbourCinema {
  const NeighbourCinema({required this.id, required this.name, required this.distanceKm, this.city, this.logoUrl});

  factory NeighbourCinema.fromJson(Map<String, dynamic> json) => NeighbourCinema(
    id: json['id']?.toString() ?? '',
    name: json['name'] as String? ?? '',
    distanceKm: (json['distance_km'] as num?)?.toDouble() ?? 0,
    city: json['city'] as String?,
    logoUrl: json['logo_url'] as String?,
  );

  final String id;
  final String name;

  /// From the cinema of the page.
  final double distanceKm;
  final String? city;
  final String? logoUrl;

  /// For [CinemaLogo].
  NearbyCinema get asNearby => NearbyCinema(id: id, name: name, distanceKm: distanceKm, city: city, logoUrl: logoUrl);
}

/// The page of a cinema (`GET /cinemas/{id}`, developer's request, 19/12/2026): everything
/// MesSéances gives of it, its films of a day, the days of the week it shows something and the
/// cinemas near it. [from]: the place its distance is measured from (the map draws the way).
class CinemaDetails {
  const CinemaDetails({
    required this.cinema,
    required this.date,
    this.lat,
    this.lng,
    this.distanceKm,
    this.imageUrl,
    this.imageAspect,
    this.chain,
    this.technologies = const [],
    this.formats = const [],
    this.acceptedPasses = const [],
    this.artEtEssai,
    this.screens,
    this.dates = const [],
    this.neighbours = const [],
    this.from,
  });

  factory CinemaDetails.fromJson(Map<String, dynamic> json, {GeoPoint? from}) {
    List<String> strings(Object? value) => [
      for (final item in value is List ? value : const [])
        if (item is String && item.isNotEmpty) item,
    ];
    final image = json['image'] is Map ? json['image'] as Map : null;
    final width = image?['width'] as int?;
    final height = image?['height'] as int?;
    return CinemaDetails(
      cinema: NearbyCinema.fromJson({...json, 'distance_km': json['distance_km'] ?? 0}),
      date: DateTime.tryParse(json['date'] as String? ?? '') ?? DateTime.now(),
      lat: (json['lat'] as num?)?.toDouble(),
      lng: (json['lng'] as num?)?.toDouble(),
      distanceKm: (json['distance_km'] as num?)?.toDouble(),
      imageUrl: image?['url'] as String?,
      imageAspect: width != null && height != null && width > 0 && height > 0 ? width / height : null,
      chain: json['chain'] as String?,
      technologies: strings(json['technologies']),
      formats: strings(json['formats']),
      acceptedPasses: strings(json['accepted_passes']),
      artEtEssai: json['art_et_essai'] as bool?,
      screens: json['screens'] as int?,
      dates: [
        for (final day in strings(json['dates'])) ?DateTime.tryParse(day),
      ],
      neighbours: [
        for (final item in json['neighbours'] is List ? json['neighbours'] as List : const [])
          if (item is Map<String, dynamic>) NeighbourCinema.fromJson(item),
      ],
      from: from,
    );
  }

  /// Its name, address, website, logo and films of [date].
  final NearbyCinema cinema;
  final DateTime date;
  final double? lat;
  final double? lng;
  final double? distanceKm;
  final String? imageUrl;
  final double? imageAspect;

  /// « UGC », « Pathé »…
  final String? chain;
  final List<String> technologies;
  final List<String> formats;

  /// « UGC Illimité », « Pathé Cinépass »…
  final List<String> acceptedPasses;
  final bool? artEtEssai;
  final int? screens;

  /// Today and the 6 days after it when it has showtimes.
  final List<DateTime> dates;
  final List<NeighbourCinema> neighbours;
  final GeoPoint? from;

  /// Its projection technologies then its formats, once each, as people write them (« IMAX »,
  /// « Dolby », « 3D »); no plain « 2D ».
  List<String> get equipment {
    final seen = <String>{};
    return [
      for (final code in [...technologies, ...formats])
        if (cinemaFormatName(code) case final name? when seen.add(name)) name,
    ];
  }
}

/// « IMAX », « Dolby », « ScreenX », « Laser Ultra »… for a MesSéances code; null for an ordinary
/// 2D or an unknown value.
String? cinemaFormatName(String code) => switch (code.toUpperCase()) {
  '' || '2D' || 'UNKNOWN' || 'ALL' => null,
  'DOLBY' => 'Dolby',
  'SCREENX' => 'ScreenX',
  'LASER_ULTRA' => 'Laser Ultra',
  'INFINITY_VISION' => 'Infinity Vision',
  final value => value.replaceAll('_', ' '),
};

/// A page of cinemas, with what the API says about its copy of the showtimes.
class CinemasPage extends Paged<NearbyCinema> {
  const CinemasPage({
    required super.items,
    super.page,
    super.totalPages,
    super.totalResults,
    this.available = true,
    this.radiusKm = 20,
    this.syncedAt,
    this.syncing = false,
    this.dates,
  });

  factory CinemasPage.fromJson(Map<String, dynamic> json) {
    final meta = json['meta'] is Map ? json['meta'] as Map : const {};
    return CinemasPage(
      items: [
        for (final item in json['data'] is List ? json['data'] as List : const [])
          if (item is Map<String, dynamic>) NearbyCinema.fromJson(item),
      ],
      page: meta['page'] as int? ?? 1,
      totalPages: meta['total_pages'] as int? ?? 1,
      totalResults: meta['total_results'] as int?,
      available: meta['available'] != false,
      radiusKm: meta['radius_km'] as int? ?? 20,
      syncedAt: DateTime.tryParse(meta['synced_at'] as String? ?? '')?.toLocal(),
      syncing: meta['syncing'] == true,
      dates: meta['dates'] is List
          ? [
              for (final day in meta['dates'] as List)
                if (day is String) ?DateTime.tryParse(day),
            ]
          : null,
    );
  }

  /// False while the server has no showtimes (MesSéances not set up yet).
  final bool available;
  final int radiusKm;

  /// When the showtimes of this place were last copied.
  final DateTime? syncedAt;

  /// A first import is still running on the server.
  final bool syncing;

  /// With a film (`tmdb_id`): the days, today and the 6 after it, when it is shown nearby; else null.
  final List<DateTime>? dates;
}

/// A place chosen on « Lieu » (a town, an address), kept on the device.
class CinemaPlace {
  const CinemaPlace({required this.label, required this.lat, required this.lng, this.detail});

  factory CinemaPlace.fromJson(Map<String, dynamic> json) {
    final postcode = json['postcode'] as String?;
    final context = json['context'] as String?;
    final detail =
        json['detail'] as String? ??
        [
          if (postcode != null && postcode.isNotEmpty) postcode,
          if (context != null && context.isNotEmpty) context,
        ].join(' · ');
    return CinemaPlace(
      label: json['label'] as String? ?? '',
      lat: (json['lat'] as num?)?.toDouble() ?? 0,
      lng: (json['lng'] as num?)?.toDouble() ?? 0,
      detail: detail.isEmpty ? null : detail,
    );
  }

  final String label;

  /// « 75011 · 75, Paris, Île-de-France ».
  final String? detail;
  final double lat;
  final double lng;

  Map<String, dynamic> toJson() => {'label': label, 'detail': detail, 'lat': lat, 'lng': lng};

  @override
  bool operator ==(Object other) =>
      other is CinemaPlace && other.label == label && other.lat == lat && other.lng == lng;

  @override
  int get hashCode => Object.hash(label, lat, lng);
}

typedef NearbyQuery = ({double lat, double lng, String date, int page, int radiusKm});

class CinemasRepository {
  CinemasRepository(this._api);

  final ApiClient _api;

  /// `GET /cinemas/nearby`: the nearest first, 20 per page.
  Future<CinemasPage> nearby(NearbyQuery query) async => CinemasPage.fromJson(
    await _api.get(
      '/cinemas/nearby',
      query: {
        'lat': query.lat,
        'lng': query.lng,
        'date': query.date,
        'page': query.page,
        'radius_km': query.radiusKm,
      },
    ),
  );

  /// `GET /cinemas/nearby?tmdb_id=`: the cinemas near [point] that show this film on [date], the
  /// nearest first (20), each with this film's showtimes only.
  Future<CinemasPage> showing(int tmdbId, GeoPoint point, String date) async => CinemasPage.fromJson(
    await _api.get(
      '/cinemas/nearby',
      query: {'lat': point.lat, 'lng': point.lng, 'date': date, 'tmdb_id': tmdbId},
    ),
  );

  /// `GET /cinemas/nearby/movies`: the TMDb ids of the films shown near [point] this week (today
  /// and the 6 days after it), those of the most cinemas first (40 at most).
  Future<List<NearbyMovie>> moviesNearby(GeoPoint point) async {
    final json = await _api.get('/cinemas/nearby/movies', query: {'lat': point.lat, 'lng': point.lng});
    return [
      for (final item in json['data'] is List ? json['data'] as List : const [])
        if (item is Map<String, dynamic> && item['tmdb_id'] is int) NearbyMovie.fromJson(item),
    ];
  }

  /// `GET /cinemas/{id}`: the page of a cinema; its distance from [from] when given; [date]: the
  /// day of its films (the first day it has some when null or empty).
  Future<CinemaDetails> details(String id, {GeoPoint? from, String? date}) async {
    final json = await _api.get(
      '/cinemas/${Uri.encodeComponent(id)}',
      query: {'lat': ?from?.lat, 'lng': ?from?.lng, 'date': ?date},
    );
    return CinemaDetails.fromJson(json['data'] is Map<String, dynamic> ? json['data'] as Map<String, dynamic> : json, from: from);
  }

  /// `GET /cinemas/places`: towns and addresses of France.
  Future<List<CinemaPlace>> places(String search) async {
    final json = await _api.get('/cinemas/places', query: {'q': search});
    return [
      for (final item in json['data'] is List ? json['data'] as List : const [])
        if (item is Map<String, dynamic>) CinemaPlace.fromJson(item),
    ];
  }
}

final cinemasRepositoryProvider = Provider<CinemasRepository>(
  (ref) => CinemasRepository(ref.read(apiClientProvider)),
);

/// The place chosen on « Lieu », kept on the device; null: the device's position (by default).
final cinemaPlaceSettingProvider = AsyncNotifierProvider<CinemaPlaceSetting, CinemaPlace?>(CinemaPlaceSetting.new);

class CinemaPlaceSetting extends AsyncNotifier<CinemaPlace?> {
  static const key = 'vixeo.cinemas.place';

  @override
  Future<CinemaPlace?> build() async {
    try {
      final saved = await ref.read(localStoreProvider).read(key);
      if (saved == null || saved.isEmpty) return null;
      final json = jsonDecode(saved);
      return json is Map<String, dynamic> ? CinemaPlace.fromJson(json) : null;
    } catch (_) {
      return null;
    }
  }

  /// [place]: a town or an address, or null for « Ma position ».
  Future<void> set(CinemaPlace? place) async {
    state = AsyncData(place);
    try {
      await ref.read(localStoreProvider).write(key, place == null ? null : jsonEncode(place.toJson()));
    } catch (_) {
      // Not kept: for this launch only.
    }
  }
}

/// Where the cinemas are looked for.
class CinemaOrigin {
  const CinemaOrigin({required this.lat, required this.lng, required this.label, this.device = false});

  final double lat;
  final double lng;

  /// « Ma position », « Paris ».
  final String label;

  /// The device's position (not a place chosen).
  final bool device;
}

/// The place chosen, else the device's position (asked once per launch; again by pulling the page
/// down). Throws a [LocationFailure] when there is no position.
final cinemaOriginProvider = FutureProvider<CinemaOrigin>((ref) async {
  final place = await ref.watch(cinemaPlaceSettingProvider.future);
  if (place != null) return CinemaOrigin(lat: place.lat, lng: place.lng, label: place.label);
  final point = await ref.read(deviceLocatorProvider).locate();
  return CinemaOrigin(lat: point.lat, lng: point.lng, label: 'Ma position', device: true);
});

/// A page of the cinemas near a place on a day.
final nearbyCinemasProvider = FutureProvider.autoDispose.family<Paged<NearbyCinema>, NearbyQuery>((ref, query) {
  ref.watch(sessionProvider.select((session) => session.profile?.id));
  return ref.read(cinemasRepositoryProvider).nearby(query);
});

/// The device's position when the person already allowed it (never asks; once per launch, again
/// with [ref.invalidate]); null without it: the home row and the film's section are not shown.
final devicePositionProvider = FutureProvider<GeoPoint?>((ref) async {
  try {
    return await ref.read(deviceLocatorProvider).locateIfAllowed();
  } catch (_) {
    return null;
  }
});

/// The page of a cinema on a day (`null`: the first day it has showtimes). Its distance from the
/// place chosen on « Sorties au cinéma », else from the device when it already allowed it (never
/// asked here).
final cinemaDetailsProvider = FutureProvider.autoDispose.family<CinemaDetails, (String, String?)>((ref, key) async {
  ref.watch(sessionProvider.select((session) => session.profile?.id));
  final place = await ref.watch(cinemaPlaceSettingProvider.future);
  final GeoPoint? from = place != null ? (lat: place.lat, lng: place.lng) : await ref.watch(devicePositionProvider.future);
  return ref.read(cinemasRepositoryProvider).details(key.$1, from: from, date: key.$2);
});

/// The `list` of the « Au cinéma près de chez vous » row: its « Voir tout » is « Sorties ».
const nearbyCinemasList = 'cinemas';

/// « Au cinéma près de chez vous » (developer's request, 09/12/2026): a home row made by the app,
/// the films shown this week (not only today) in the cinemas near the device, those of the most cinemas first (20).
/// Null without the device's position (never asked here), or when nothing is shown nearby or it
/// fails: the home never waits for it. Its key (`cinemas_nearby`) is arranged and hidden like the
/// others (« Rangées de l’accueil »).
final cinemasNearbyRowProvider = FutureProvider.autoDispose<Section?>((ref) async {
  final session = ref.watch(sessionProvider);
  if (!session.isSignedIn || session.profile == null) return null;
  try {
    final movies = await ref.watch(nearbyMoviesProvider.future);
    if (movies.isEmpty) return null;
    final shown = movies.take(20).toList();
    final refs = [for (final movie in shown) (type: MediaType.movie, id: movie.tmdbId)];
    final titles = await ref.watch(titlesByIdProvider(titlesKey(refs)).future);
    final items = [
      for (final title in refs) ?titles[title],
    ];
    if (items.isEmpty) return null;
    final now = DateTime.now();
    return Section(
      key: 'cinemas_nearby',
      title: 'Au cinéma près de chez vous',
      type: MediaType.movie,
      list: nearbyCinemasList,
      items: items,
      total: movies.length,
      extras: {
        for (final movie in shown)
          movie.tmdbId: nearbyMovieExtras(movie, titles[(type: MediaType.movie, id: movie.tmdbId)], now),
      },
    );
  } catch (_) {
    return null;
  }
});

/// A film shown near the device this week (`GET /cinemas/nearby/movies`).
class NearbyMovie {
  const NearbyMovie({required this.tmdbId, this.cinemasCount = 0, this.nextShowtime});

  factory NearbyMovie.fromJson(Map<String, dynamic> json) => NearbyMovie(
    tmdbId: json['tmdb_id'] as int,
    cinemasCount: json['cinemas_count'] as int? ?? 0,
    // Paris time, without a zone: read as the device's local time (the apps are used in France).
    nextShowtime: json['next_showtime'] is String ? DateTime.tryParse(json['next_showtime'] as String) : null,
  );

  final int tmdbId;
  final int cinemasCount;
  final DateTime? nextShowtime;
}

/// « Auj. 20:30 », « Demain 14:00 », « Ven. 20:30 »: the next showtime under a card.
String nextShowtimeLabel(DateTime at, DateTime now) {
  final day = DateTime(at.year, at.month, at.day);
  final today = DateTime(now.year, now.month, now.day);
  final time = '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';
  final days = day.difference(today).inDays;
  if (days <= 0) return 'Auj. $time';
  if (days == 1) return 'Demain $time';
  const names = ['Lun.', 'Mar.', 'Mer.', 'Jeu.', 'Ven.', 'Sam.', 'Dim.'];
  return '${names[at.weekday - 1]} $time';
}

/// What a card of « Au cinéma près de chez vous » shows besides the usual (developer's request,
/// 10/12/2026): its next showtime instead of the release date, « Nouveau » when it came out this
/// week, the number of cinemas, and its page opens on the showtimes.
PosterExtras nearbyMovieExtras(NearbyMovie movie, MediaItem? item, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  final released = item?.date;
  final isNew = released != null && !released.isAfter(today) && today.difference(released).inDays < 7;
  return PosterExtras(
    caption: movie.nextShowtime == null ? null : nextShowtimeLabel(movie.nextShowtime!, now),
    badges: [
      if (isNew) 'Nouveau',
      if (movie.cinemasCount > 0) '${movie.cinemasCount} cinéma${movie.cinemasCount > 1 ? 's' : ''}',
    ],
  );
}

/// The films shown this week near the device (the home row and its « Voir tout »), those of the
/// most cinemas first; empty without the device's position.
final nearbyMoviesProvider = FutureProvider.autoDispose<List<NearbyMovie>>((ref) async {
  final point = await ref.watch(devicePositionProvider.future);
  if (point == null) return const [];
  return ref.read(cinemasRepositoryProvider).moviesNearby(point);
});

/// « Voir tout » of « Au cinéma près de chez vous »: the films 20 at a time, in the row's order
/// (the most cinemas first), like the other « Voir tout » (developer's request, 10/12/2026). With
/// filters or an order (`filters`): every film (40 at most, asked 20 at a time) filtered and
/// sorted by the app, then 20 at a time.
final nearbyMoviesPageProvider = FutureProvider.autoDispose.family<Paged<MediaItem>, (int, SearchFilters)>((
  ref,
  key,
) async {
  final (page, filters) = key;
  final ids = [for (final movie in await ref.watch(nearbyMoviesProvider.future)) movie.tmdbId];
  Future<List<MediaItem>> titlesOf(Iterable<int> chunk) async {
    final refs = [for (final id in chunk) (type: MediaType.movie, id: id)];
    if (refs.isEmpty) return const [];
    final titles = await ref.watch(titlesByIdProvider(titlesKey(refs)).future);
    return [for (final title in refs) ?titles[title]];
  }

  if (!filters.hasTitleFilters && filters.sort == null) {
    return Paged(
      items: await titlesOf(ids.skip((page - 1) * 20).take(20)),
      page: page,
      totalPages: (ids.length / 20).ceil().clamp(1, 1 << 20),
      totalResults: ids.length,
    );
  }
  final all = [
    for (var start = 0; start < ids.length; start += 20) ...await titlesOf(ids.skip(start).take(20)),
  ];
  final found = filterAndSortTitles(all, filters);
  return Paged(
    items: found.skip((page - 1) * 20).take(20).toList(),
    page: page,
    totalPages: (found.length / 20).ceil().clamp(1, 1 << 20),
    totalResults: found.length,
  );
});

/// « Au cinéma » of a film's page: the cinemas near the device showing it on a day (`yyyy-mm-dd`);
/// null without the device's position.
final filmShowtimesProvider = FutureProvider.autoDispose.family<CinemasPage?, (int, String)>((ref, key) async {
  final point = await ref.watch(devicePositionProvider.future);
  if (point == null) return null;
  return ref.read(cinemasRepositoryProvider).showing(key.$1, point, key.$2);
});

/// Towns and addresses for a search of 3 letters or more.
final cinemaPlacesProvider = FutureProvider.autoDispose.family<List<CinemaPlace>, String>((ref, search) {
  return ref.read(cinemasRepositoryProvider).places(search);
});

/// `2026-11-30`.
String cinemaDateKey(DateTime day) =>
    '${day.year.toString().padLeft(4, '0')}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';

/// Today and the 6 days after it (the API keeps a week of showtimes), as calendar dates.
List<DateTime> cinemaDays(DateTime now) => [for (var i = 0; i < 7; i++) DateTime(now.year, now.month, now.day + i)];

const _weekdays = ['Lun.', 'Mar.', 'Mer.', 'Jeu.', 'Ven.', 'Sam.', 'Dim.'];
const _weekdayNames = ['lundi', 'mardi', 'mercredi', 'jeudi', 'vendredi', 'samedi', 'dimanche'];

/// « Aujourd’hui », « Demain », « Mer. 2 ».
String cinemaDayLabel(DateTime day, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  final date = DateTime(day.year, day.month, day.day);
  if (date == today) return 'Aujourd’hui';
  if (date == DateTime(today.year, today.month, today.day + 1)) return 'Demain';
  return '${_weekdays[date.weekday - 1]} ${date.day}';
}

/// « mercredi 2 décembre » (for the screen readers and the empty state).
String cinemaDayName(DateTime day, DateTime now) {
  final label = cinemaDayLabel(day, now);
  if (label == 'Aujourd’hui' || label == 'Demain') return label.toLowerCase();
  // « 2 décembre 2026 » without the year.
  final date = formatFrenchDate(day);
  return '${_weekdayNames[day.weekday - 1]} ${date.substring(0, date.lastIndexOf(' '))}';
}

/// « 850 m », « 1,4 km », « 12 km ».
String formatDistance(double km) {
  if (km < 1) return '${((km * 1000) / 10).round() * 10} m';
  if (km < 10) return '${km.toStringAsFixed(1).replaceAll('.', ',')} km';
  return '${km.round()} km';
}
