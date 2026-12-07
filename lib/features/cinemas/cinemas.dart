import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../../core/local_store.dart';
import '../auth/session.dart';
import '../catalog/models.dart';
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

  /// The same cinema with only [kept] of its films; null when none is kept.
  NearbyCinema? withFilms(List<CinemaFilm> kept) => kept.isEmpty
      ? null
      : NearbyCinema(
          id: id,
          name: name,
          distanceKm: distanceKm,
          address: address,
          city: city,
          postalCode: postalCode,
          website: website,
          ticketingUrl: ticketingUrl,
          logoUrl: logoUrl,
          films: kept,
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
    this.genres,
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
      genres: meta['genres'] is List ? [for (final genre in meta['genres'] as List) if (genre is String) genre] : null,
    );
  }

  /// False while the server has no showtimes (MesSéances not set up yet).
  final bool available;
  final int radiusKm;

  /// When the showtimes of this place were last copied.
  final DateTime? syncedAt;

  /// A first import is still running on the server.
  final bool syncing;

  /// The genres of the films shown within the radius that day, whatever the filters (first page
  /// only; null from an API of before).
  final List<String>? genres;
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

/// [genre]: only its films; [cinemas]: only these cinemas, their ids separated by commas (sorted:
/// the same choice, the same request), empty for all. Both are applied by the API, before paging.
typedef NearbyQuery = ({double lat, double lng, String date, int page, int radiusKm, String? genre, String cinemas});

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
        if (query.genre != null) 'genre': query.genre,
        if (query.cinemas.isNotEmpty) 'cinemas': query.cinemas,
      },
    ),
  );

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
