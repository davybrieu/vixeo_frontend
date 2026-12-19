import 'dart:ui_web' as ui_web;

import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

/// The web version shows Google Maps' embedded map in an iframe.
bool get canEmbedMap => true;

final _registered = <String>{};

/// Google Maps' embedded map of [uri], in an iframe (its links open Google Maps in a new tab:
/// [onExternal] is not needed here).
Widget buildMapEmbed(Uri uri, {required ValueChanged<Uri> onExternal}) {
  final type = 'vixeo-map-${uri.toString().hashCode}';
  if (_registered.add(type)) {
    ui_web.platformViewRegistry.registerViewFactory(type, (int viewId) {
      final frame = web.HTMLIFrameElement()
        ..src = uri.toString()
        ..referrerPolicy = 'no-referrer-when-downgrade'
        ..allowFullscreen = true;
      frame.style
        ..border = '0'
        ..width = '100%'
        ..height = '100%';
      frame.setAttribute('loading', 'lazy');
      return frame;
    });
  }
  return HtmlElementView(key: ValueKey(type), viewType: type);
}
