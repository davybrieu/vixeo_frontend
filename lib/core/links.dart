import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

/// Opens a web page in the application that handles it: YouTube for a trailer, the browser for
/// a rating site… A provider, so that the tests see what would open instead of leaving the app.
///
/// Flutter: `launchUrl` asks the system (Android, Windows) to open the address; it answers false
/// when nothing can.
class ExternalLinks {
  const ExternalLinks();

  /// False when nothing could open it.
  Future<bool> open(Uri uri) async {
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }
}

final externalLinksProvider = Provider<ExternalLinks>((ref) => const ExternalLinks());
