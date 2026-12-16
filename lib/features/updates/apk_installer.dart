import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import 'updates.dart';

/// What happened when installing an update.
enum ApkInstallResult {
  /// Android's installer is open (the person confirms, then the new version starts), or Windows'
  /// installer runs and Vixeo closes, to restart once installed.
  started,

  /// Vixeo may not install apps yet: Android's settings were opened, try again afterwards.
  permissionNeeded,

  /// The downloaded file doesn't match the expected SHA-256: deleted, nothing installed.
  corrupted,

  /// Download or installer failed (offline, server error…).
  failed,

  /// No file for this release, or not on Android / Windows: open the install page instead.
  unavailable,

  /// The file is downloaded and checked, but the installer could not be opened now (the app was
  /// in the background): « Installer » opens it, and it opens by itself when the app comes back.
  downloaded,

  /// The file is ready but Android's installer did not open: « Installer » tries again.
  notOpened,
}

/// Updates without a store (vixeo_backend/docs/mise-a-jour.md): downloads the new version's file
/// (https only, no Vixeo token sent) and checks its SHA-256, then
/// - Android: opens Android's installer for the APK (MainActivity, channel `app.vixeo/updates`).
///   Android itself refuses an APK signed with another key than the installed app;
/// - Windows: runs the installer (`/SILENT`: a progress window, no question) and closes Vixeo,
///   which the installer starts again once done.
class ApkInstaller {
  ApkInstaller({
    Dio? dio,
    MethodChannel? channel,
    Future<Directory> Function()? cacheDirectory,
    bool? onAndroid,
    bool? onWindows,
    Future<void> Function(String installer)? runInstaller,
  }) : _dio = dio ?? Dio(BaseOptions(connectTimeout: const Duration(seconds: 15))),
       _channel = channel ?? const MethodChannel('app.vixeo/updates'),
       _cacheDirectory = cacheDirectory ?? getTemporaryDirectory,
       _onAndroid = onAndroid ?? defaultTargetPlatform == TargetPlatform.android,
       _onWindows = onWindows ?? (!kIsWeb && Platform.isWindows),
       _runInstaller = runInstaller ?? _runAndQuit;

  final Dio _dio;
  final MethodChannel _channel;
  final Future<Directory> Function() _cacheDirectory;
  final bool _onAndroid;
  final bool _onWindows;
  final Future<void> Function(String installer) _runInstaller;

  /// Windows runs its installer even from the background; Android opens its own only in front.
  bool get installsInBackground => _onWindows;

  /// The app can install this release itself.
  bool canInstall(AppRelease? release) =>
      (_onAndroid || _onWindows) && release != null && _safeUrl(release.downloadUrl) && _validSha(release.sha256);

  /// Downloads then installs (permission asked first on Android, before any download).
  Future<ApkInstallResult> install(AppRelease release, {void Function(double progress)? onProgress}) async {
    if (!canInstall(release)) return ApkInstallResult.unavailable;
    try {
      if (_onAndroid && await _channel.invokeMethod<bool>('canInstall') != true) {
        await _channel.invokeMethod<bool>('openInstallSettings');
        return ApkInstallResult.permissionNeeded;
      }
      final file = await download(release, onProgress: onProgress);
      if (file == null) return ApkInstallResult.corrupted;
      return installFile(file, checkPermission: false);
    } catch (_) {
      return ApkInstallResult.failed;
    }
  }

  /// The file of [release], downloaded and checked; the one already downloaded when its SHA-256 is
  /// right (developer's request, 16/12/2026: never downloaded twice). Null (and nothing kept) when
  /// the file received is not the expected one. Throws when the download fails.
  Future<File?> download(AppRelease release, {void Function(double progress)? onProgress}) async {
    if (await downloaded(release) case final file?) {
      onProgress?.call(1);
      return file;
    }
    return _download(release, _fileName(release), onProgress);
  }

  /// The file of [release] already downloaded and checked, or null.
  Future<File?> downloaded(AppRelease? release) async {
    if (!canInstall(release)) return null;
    try {
      final file = File('${(await _cacheDirectory()).path}/updates/${_fileName(release!)}');
      if (!await file.exists()) return null;
      final digest = await sha256.bind(file.openRead()).first;
      return digest.toString() == release.sha256!.toLowerCase() ? file : null;
    } catch (_) {
      return null;
    }
  }

  /// Opens the installer of a downloaded [file]: Android's (after the « Installer des applis
  /// inconnues » permission), or runs Windows' and closes Vixeo.
  Future<ApkInstallResult> installFile(File file, {bool checkPermission = true}) async {
    try {
      if (_onWindows) {
        await _runInstaller(file.path);
        return ApkInstallResult.started;
      }
      if (checkPermission && await _channel.invokeMethod<bool>('canInstall') != true) {
        await _channel.invokeMethod<bool>('openInstallSettings');
        return ApkInstallResult.permissionNeeded;
      }
      final opened = await _channel.invokeMethod<bool>('install', {'path': file.path});
      return opened == true ? ApkInstallResult.started : ApkInstallResult.notOpened;
    } catch (_) {
      return ApkInstallResult.notOpened;
    }
  }

  String _fileName(AppRelease release) =>
      _onWindows ? 'vixeo-setup-${release.build}.exe' : 'vixeo-${release.build}.apk';

  /// Downloads [release]'s file into a fresh `updates` folder; null (and nothing kept) when its
  /// SHA-256 is not the expected one.
  Future<File?> _download(AppRelease release, String name, void Function(double progress)? onProgress) async {
    final folder = Directory('${(await _cacheDirectory()).path}/updates');
    if (await folder.exists()) await folder.delete(recursive: true); // older downloads
    await folder.create(recursive: true);
    final file = File('${folder.path}/$name');
    await _dio.download(
      release.downloadUrl!,
      file.path,
      onReceiveProgress: (received, total) {
        if (total > 0) onProgress?.call(received / total);
      },
    );
    final digest = await sha256.bind(file.openRead()).first;
    if (digest.toString() != release.sha256!.toLowerCase()) {
      await file.delete();
      return null;
    }
    return file;
  }

  /// Starts the Inno Setup installer on its own (it outlives Vixeo), then closes Vixeo so that its
  /// files can be replaced. The installer starts Vixeo again at the end (`windows/installer.iss`).
  static Future<void> _runAndQuit(String installer) async {
    await Process.start(installer, const [
      '/SILENT',
      '/SUPPRESSMSGBOXES',
      '/NORESTART',
    ], mode: ProcessStartMode.detached);
    await Future<void>.delayed(const Duration(seconds: 1));
    exit(0);
  }

  static bool _validSha(String? value) => value != null && RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(value);

  /// https only; plain http to this machine in debug builds (local tests).
  static bool _safeUrl(String? url) {
    final uri = Uri.tryParse(url ?? '');
    if (uri == null || uri.host.isEmpty) return false;
    return uri.scheme == 'https' || (!kReleaseMode && uri.scheme == 'http');
  }
}

final apkInstallerProvider = Provider<ApkInstaller>((ref) => ApkInstaller());

/// Download and installation of the new version, shared by the update banner and the blocking
/// "Mise à jour nécessaire" screen: both show the same progress. Once the file is downloaded and
/// checked ([file]), the button becomes « Installer » and the installer opens **by itself**; when
/// the app was in the background at that moment (Android does not open an installer then), it opens
/// as soon as the app comes back (developer's request, 16/12/2026: no second download).
class UpdateDownload {
  const UpdateDownload({this.busy = false, this.progress, this.result, this.file, this.build});

  final bool busy;

  /// 0 to 1 once the size of the file is known.
  final double? progress;

  /// Outcome of the last attempt (null before the first one).
  final ApkInstallResult? result;

  /// The downloaded and checked file of release [build], ready to install.
  final String? file;
  final int? build;

  /// « Installer » rather than « Télécharger ».
  bool get ready => file != null;

  /// The last attempt failed before the file was ready: the button becomes "Réessayer".
  bool get failed =>
      !ready &&
      result != null &&
      result != ApkInstallResult.started &&
      result != ApkInstallResult.downloaded;

  UpdateDownload copyWith({ApkInstallResult? result, bool busy = false}) =>
      UpdateDownload(busy: busy, result: result ?? this.result, file: file, build: build);
}

class UpdateDownloadController extends Notifier<UpdateDownload> {
  /// The file is ready but the app was in the background: install when it comes back.
  bool _pending = false;

  @override
  UpdateDownload build() {
    final listener = AppLifecycleListener(onResume: _onResume);
    ref.onDispose(listener.dispose);
    // A file downloaded before (the app was closed meanwhile): « Installer » at once.
    ref.listen(updateProvider, (_, next) => _restore(next.value?.latest));
    // After the first state (read here, it would not exist yet).
    Future.microtask(() {
      if (ref.mounted) _restore(ref.read(updateProvider).value?.latest);
    });
    return const UpdateDownload();
  }

  Future<void> _restore(AppRelease? release) async {
    if (release == null || state.busy || state.build == release.build) return;
    final file = await ref.read(apkInstallerProvider).downloaded(release);
    if (file != null && ref.mounted && !state.busy) {
      state = UpdateDownload(file: file.path, build: release.build);
    }
  }

  void _onResume() {
    if (_pending && state.ready && !state.busy) {
      _pending = false;
      _installReady();
    }
  }

  /// The app is in front: an installer can be opened.
  static bool get _inForeground {
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    return lifecycle == null || lifecycle == AppLifecycleState.resumed;
  }

  /// « Télécharger » / « Mettre à jour » / « Installer »: downloads the file if needed, then opens
  /// the installer at once (or when the app comes back to the foreground).
  Future<void> install(AppRelease release) async {
    if (state.busy) return;
    final installer = ref.read(apkInstallerProvider);
    if (!(state.ready && state.build == release.build)) {
      state = const UpdateDownload(busy: true);
      File? file;
      try {
        file = await installer.download(
          release,
          onProgress: (value) {
            // Whole percents: no rebuild for every received chunk.
            final previous = state.progress;
            if (ref.mounted && (previous == null || (value * 100).round() != (previous * 100).round())) {
              state = UpdateDownload(busy: true, progress: value);
            }
          },
        );
      } catch (_) {
        if (ref.mounted) state = const UpdateDownload(result: ApkInstallResult.failed);
        return;
      }
      if (!ref.mounted) return;
      if (file == null) {
        state = const UpdateDownload(result: ApkInstallResult.corrupted);
        return;
      }
      state = UpdateDownload(file: file.path, build: release.build);
    }
    if (!_inForeground && !installer.installsInBackground) {
      _pending = true;
      state = state.copyWith(result: ApkInstallResult.downloaded);
      return;
    }
    await _installReady();
  }

  Future<void> _installReady() async {
    final path = state.file;
    if (path == null) return;
    state = state.copyWith(busy: true);
    final result = await ref.read(apkInstallerProvider).installFile(File(path));
    // Android's settings opened for the permission: the installer opens when the person comes back.
    if (result == ApkInstallResult.permissionNeeded) _pending = true;
    if (ref.mounted) state = state.copyWith(result: result);
  }
}

final updateDownloadProvider = NotifierProvider<UpdateDownloadController, UpdateDownload>(UpdateDownloadController.new);
