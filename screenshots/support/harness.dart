/// Screenshots of the whole app (router, navigation, pages) on a fake API, with the real fonts,
/// written as PNG files to `build/screenshots/` (`flutter test screenshots`; published by the CI).
///
/// What they show: layout, colours, text, icons and focus. Not shown: network images (posters and
/// backdrops are their placeholder colour), animations, and the speed of a real device.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:vixeo/app.dart';
import 'package:vixeo/core/api/api_client.dart';
import 'package:vixeo/core/api/session_storage.dart';
import 'package:vixeo/core/device/layout.dart';
import 'package:vixeo/core/local_store.dart';
import 'package:vixeo/features/auth/intro_screen.dart';
import 'package:vixeo/features/auth/session.dart';
import 'package:vixeo/features/cinemas/location.dart';
import 'package:vixeo/features/notifications/push_messaging.dart';
import 'package:vixeo/features/notifications/system_notifications.dart';
import 'package:vixeo/features/updates/updates.dart';
import 'package:vixeo/router.dart';

import 'fixtures.dart' as fx;

/// The screens the app is drawn on.
enum Device {
  /// A common Android phone.
  phone('phone', Size(412, 915), 2.5),

  /// An Android tablet held upright.
  tablet('tablet', Size(800, 1280), 1.5),

  /// A Chromebook or a laptop (Windows, Web).
  laptop('laptop', Size(1366, 768), 1),

  /// Android TV / Google TV: 1920 × 1080 pixels, 960 × 540 dp.
  tv('tv', Size(960, 540), 2, isTv: true);

  const Device(this.label, this.size, this.pixelRatio, {this.isTv = false});

  final String label;
  final Size size;
  final double pixelRatio;
  final bool isTv;
}

/// Loads the fonts of the app (Sora, Inter, Material icons, Font Awesome) instead of the test font.
Future<void> loadAppFonts() async {
  final manifest = json.decode(await rootBundle.loadString('FontManifest.json')) as List<dynamic>;
  for (final entry in manifest.cast<Map<String, dynamic>>()) {
    final loader = FontLoader(entry['family'] as String);
    for (final font in (entry['fonts'] as List<dynamic>).cast<Map<String, dynamic>>()) {
      loader.addFont(rootBundle.load(font['asset'] as String));
    }
    await loader.load();
  }
}

/// The API's answers: by path, then [fx.emptyList] for anything else (listed in `missing.txt`).
class FakeApi implements HttpClientAdapter {
  FakeApi(this.routes);

  final Map<String, Object? Function(Uri uri)> routes;
  static final missing = <String>{};

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    final path = options.uri.path.replaceFirst('/api/v1', '');
    final route = routes[path] ?? _match(path);
    if (route == null) missing.add('${options.method} $path');
    final body = route == null ? fx.emptyList() : route(options.uri);
    return ResponseBody.fromString(
      json.encode(body),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  /// Routes written with `*` for one segment (`/catalog/movie/*`).
  Object? Function(Uri uri)? _match(String path) {
    final segments = path.split('/');
    for (final entry in routes.entries) {
      final pattern = entry.key.split('/');
      if (pattern.length != segments.length || !entry.key.contains('*')) continue;
      var ok = true;
      for (var i = 0; i < pattern.length && ok; i++) {
        ok = pattern[i] == '*' || pattern[i] == segments[i];
      }
      if (ok) return entry.value;
    }
    return null;
  }

  @override
  void close({bool force = false}) {}
}

/// The answers shared by every screenshot.
Map<String, Object? Function(Uri uri)> defaultRoutes() => {
  '/me': (_) => fx.me(),
  '/catalog/home': (_) => fx.home(),
  '/catalog/genres': (_) => fx.genres(),
  '/catalog/movie/*': (uri) => fx.movie(int.parse(uri.pathSegments.last)),
  '/catalog/person/*': (uri) => fx.person(int.parse(uri.pathSegments.last)),
  '/cinemas/*': (uri) => fx.cinema(uri.pathSegments.last),
  '/profiles/7/sync': (_) => {'data': <Object>[], 'cursor': 0, 'has_more': false},
  '/profiles/7/searches': (_) => fx.recentSearches(),
  '/social/profiles/camille': (_) => fx.socialProfile(),
  '/social/profiles/camille/statistics': (_) => fx.statistics(),
  '/app/update': (_) => {'status': 'up_to_date'},
  '/auth/social': (_) => {
    'data': [
      {'provider': 'google', 'available': true},
      {'provider': 'apple', 'available': true},
    ],
  },
  '/auth/email/link': (_) => {'message': 'Lien envoyé.', 'expires_in_seconds': 900},
  '/auth/email/code': (_) => {'message': 'Code envoyé.', 'expires_in_seconds': 600},
  '/auth/device': (_) => {'device_code': 'device-secret', 'user_code': 'K7QM2XPB', 'interval': 5, 'expires_in': 600},
};

/// No Firebase in the screenshots.
class _NoLocation implements DeviceLocator {
  @override
  Future<GeoPoint> locate() async => throw const LocationFailure(LocationProblem.denied);

  @override
  Future<bool> openSettings(LocationProblem problem) async => false;

  @override
  Future<GeoPoint?> locateIfAllowed() async => null;
}

class _NoPush implements PushMessaging {
  @override
  bool get supported => false;
  @override
  Future<String?> installationId() async => null;
  @override
  Stream<String> get installationIdChanges => const Stream.empty();
  @override
  Stream<PushNotification> get received => const Stream.empty();
  @override
  Stream<String> get opened => const Stream.empty();
  @override
  Future<String?> launchPath() async => null;
}

class _NoNotifications implements SystemNotifications {
  @override
  bool get supported => false;
  @override
  Future<void> init(void Function(String path) onOpen) async {}
  @override
  Future<String?> launchPath() async => null;
  @override
  Future<bool> allowed() async => false;
  @override
  Future<bool> requestPermission() async => false;
  @override
  Future<void> show(LocalNotification notification) async {}
  @override
  Future<void> openSettings() async {}
}

final _shotKey = GlobalKey();

/// Starts the app on [device], signed in as Camille (or signed out), at [location].
Future<ProviderContainer> pumpVixeo(
  WidgetTester tester,
  Device device, {
  bool signedIn = true,
  String? location,
  Map<String, Object? Function(Uri uri)> routes = const {},
}) async {
  tester.view.physicalSize = device.size * device.pixelRatio;
  tester.view.devicePixelRatio = device.pixelRatio;
  DeviceInfo.isTv = device.isTv;
  debugDisableShadows = false;
  // A TV is driven with a remote: the focus ring shows, as after the first press of a key.
  if (device.isTv) FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
  addTearDown(() {
    tester.view.reset();
    DeviceInfo.isTv = false;
    debugDisableShadows = true;
    FocusManager.instance.highlightStrategy = FocusHighlightStrategy.automatic;
  });
  // ignore: invalid_use_of_visible_for_testing_member
  PackageInfo.setMockInitialValues(
    appName: 'Vixeo',
    packageName: 'app.vixeo',
    version: '1.0.0',
    buildNumber: '500',
    buildSignature: '',
  );

  final dio = Dio(BaseOptions(baseUrl: 'https://api.vixeo.test/api/v1', headers: {'Accept': 'application/json'}))
    ..httpClientAdapter = FakeApi({...defaultRoutes(), ...routes});
  final store = MemoryLocalStore()..values[IntroSeen.key] = '1';
  final container = ProviderContainer(
    retry: (_, _) => null,
    overrides: [
      sessionStorageProvider.overrideWithValue(MemorySessionStorage()..token = signedIn ? 'token' : null),
      localStoreProvider.overrideWithValue(store),
      apiClientProvider.overrideWith((ref) => ApiClient(token: () => ref.read(sessionProvider).token, dio: dio)),
      pushMessagingProvider.overrideWithValue(_NoPush()),
      // No position: the geolocation plugin never answers in a test.
      deviceLocatorProvider.overrideWithValue(_NoLocation()),
      systemNotificationsProvider.overrideWithValue(_NoNotifications()),
      updatePlatformProvider.overrideWithValue(null),
    ],
  );
  addTearDown(container.dispose);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: RepaintBoundary(key: _shotKey, child: const VixeoApp()),
    ),
  );
  await settle(tester);
  if (location != null) {
    container.read(routerProvider).go(location);
    await settle(tester);
  }
  return container;
}

/// Lets the loading, the requests and the page transitions finish, without waiting for the
/// animations that never stop (the posters of the sign-in page).
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 30; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Goes to [location] in the app started by [pumpVixeo].
Future<void> go(WidgetTester tester, ProviderContainer container, String location) async {
  container.read(routerProvider).go(location);
  await settle(tester);
}

/// Writes what the screen shows to `build/screenshots/<name>-<device>.png`, at the device's pixels.
Future<void> capture(WidgetTester tester, String name, Device device) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(_shotKey));
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: device.pixelRatio);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    File('build/screenshots/$name-${device.label}.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(bytes!.buffer.asUint8List());
  });
  File('build/screenshots/missing.txt')
    ..createSync(recursive: true)
    ..writeAsStringSync('${(FakeApi.missing.toList()..sort()).join('\n')}\n');
}

/// Removes the app, so that its timers stop before the end of the test.
Future<void> close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 1));
}
