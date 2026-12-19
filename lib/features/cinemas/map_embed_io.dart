import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show Factory;
import 'package:flutter/gestures.dart' show EagerGestureRecognizer, OneSequenceGestureRecognizer;
import 'package:flutter/widgets.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../core/theme.dart';

/// Android and iOS show the map in a web view (`webview_flutter`); Windows has none (the page
/// shows a button that opens Google Maps instead).
bool get canEmbedMap => Platform.isAndroid || Platform.isIOS;

/// Google Maps' embedded map of [uri]. A link pressed in it (« Agrandir le plan », « Itinéraire »)
/// goes to [onExternal]: opened in Google Maps, never inside the web view.
Widget buildMapEmbed(Uri uri, {required ValueChanged<Uri> onExternal}) =>
    _MapWebView(key: ValueKey(uri), uri: uri, onExternal: onExternal);

class _MapWebView extends StatefulWidget {
  const _MapWebView({super.key, required this.uri, required this.onExternal});

  final Uri uri;
  final ValueChanged<Uri> onExternal;

  @override
  State<_MapWebView> createState() => _MapWebViewState();
}

class _MapWebViewState extends State<_MapWebView> {
  late final WebViewController _controller = WebViewController()
    ..setJavaScriptMode(JavaScriptMode.unrestricted)
    ..setBackgroundColor(VxColors.surface)
    ..setNavigationDelegate(
      NavigationDelegate(
        onNavigationRequest: (request) {
          final uri = Uri.tryParse(request.url);
          if (uri == null) return NavigationDecision.prevent;
          // The map itself (and what it loads in frames) stays; any other page leaves the app.
          final embedded =
              !request.isMainFrame || uri.queryParameters['output'] == 'embed' || uri.path.startsWith('/maps/embed');
          if (embedded) return NavigationDecision.navigate;
          widget.onExternal(uri);
          return NavigationDecision.prevent;
        },
      ),
    )
    ..loadRequest(widget.uri);

  @override
  Widget build(BuildContext context) => WebViewWidget(
    controller: _controller,
    // The map takes the drags (moving it, zooming) instead of the page around it.
    gestureRecognizers: {Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new)},
  );
}
