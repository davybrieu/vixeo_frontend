import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/theme.dart';
import 'core/widgets/focus_navigation.dart';
import 'core/widgets/focusable.dart';
import 'features/notifications/notifications_gate.dart';
import 'features/updates/update_gate.dart';
import 'features/auth/intro_screen.dart';
import 'router.dart';

/// Same keys everywhere (TV remote, keyboard): arrows move the focus, OK / Enter / Space
/// activate. Flutter would otherwise scroll with the arrows on a computer and only activate
/// Material buttons with Enter.
final Map<ShortcutActivator, Intent> remoteShortcuts = {
  ...WidgetsApp.defaultShortcuts,
  const SingleActivator(LogicalKeyboardKey.enter): const ActivateIntent(),
  const SingleActivator(LogicalKeyboardKey.numpadEnter): const ActivateIntent(),
  const SingleActivator(LogicalKeyboardKey.space): const ActivateIntent(),
  const SingleActivator(LogicalKeyboardKey.select): const ActivateIntent(),
  const SingleActivator(LogicalKeyboardKey.arrowLeft): const DirectionalFocusIntent(TraversalDirection.left),
  const SingleActivator(LogicalKeyboardKey.arrowRight): const DirectionalFocusIntent(TraversalDirection.right),
  const SingleActivator(LogicalKeyboardKey.arrowUp): const DirectionalFocusIntent(TraversalDirection.up),
  const SingleActivator(LogicalKeyboardKey.arrowDown): const DirectionalFocusIntent(TraversalDirection.down),
};

/// Arrow keys also work when the screen has just opened and nothing has the focus.
final Map<Type, Action<Intent>> remoteActions = {
  ...WidgetsApp.defaultActions,
  DirectionalFocusIntent: DirectionalFocusOrFirstAction(),
};

class VixeoApp extends ConsumerWidget {
  const VixeoApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    // Read at once: the sign-in page knows whether to show the presentation of the app first.
    ref.read(introSeenProvider);
    return MaterialApp.router(
      title: 'Vixeo',
      debugShowCheckedModeBanner: false,
      theme: buildVixeoTheme(),
      themeMode: ThemeMode.dark,
      routerConfig: router,
      // Remote navigation around every page and dialog (focus_navigation.dart).
      builder: (context, child) =>
          RemoteNavigation(child: UpdateGate(child: NotificationsGate(child: child ?? const SizedBox()))),
      shortcuts: remoteShortcuts,
      actions: remoteActions,
      locale: const Locale('fr', 'FR'),
      supportedLocales: const [Locale('fr', 'FR')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      // Rows can also be dragged with a mouse (Windows, Chromebook).
      scrollBehavior: const MaterialScrollBehavior().copyWith(
        dragDevices: {
          PointerDeviceKind.touch,
          PointerDeviceKind.mouse,
          PointerDeviceKind.trackpad,
          PointerDeviceKind.stylus,
        },
      ),
    );
  }
}
