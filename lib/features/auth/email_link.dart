import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_exception.dart';
import '../../core/device/layout.dart';
import '../../core/local_store.dart';
import '../../core/widgets/app_loading.dart';
import '../../core/widgets/common.dart';
import '../profiles/profile_editor_screen.dart';
import 'poster_wall.dart';
import 'session.dart';
import 'social_sign_in.dart';

/// Signing in with a link sent by e-mail (developer's request, 16/12/2026: « uniquement avec une
/// URL » ; API: vixeo_backend/docs/compte.md).
///
/// The app keeps a secret (PKCE) and sends its S256 challenge with the address; the e-mail's link
/// only works with that secret, so only on the device that asked for it: a link asked for someone
/// else's address signs nobody in. The link opens the app: on Android an App Link
/// (`vixeo.app/auth/email?token=`, AndroidManifest.xml), on the web the same page, on Windows the
/// API sends the browser to the app's little server ([LoopbackAuthorizer.wait]). Android TV can't
/// open a link: it keeps the six-digit code (login_screen.dart).

/// Where the secret waits for the link (the app may be closed in between).
const emailLinkVerifierKey = 'vixeo.email-link.verifier';

/// Windows: the little server the link's browser comes back to; null elsewhere (and in the tests).
final emailLinkWaiterProvider = Provider<LoopbackAuthorizer?>((ref) {
  if (kIsWeb || DeviceInfo.isTv || !Platform.isWindows) return null;
  return LoopbackAuthorizer();
});

/// Sends the link to [email]. On Windows, also gives what the browser will bring back: the link's
/// token, or null when the person gave up (the future of [LoopbackAuthorizer.wait]).
Future<Future<String?>?> sendEmailLink(WidgetRef ref, String email) async {
  final verifier = pkceVerifier();
  await ref.read(localStoreProvider).write(emailLinkVerifierKey, verifier);
  final waiter = ref.read(emailLinkWaiterProvider);
  try {
    final redirect = await waiter?.prepare();
    await ref
        .read(authRepositoryProvider)
        .requestEmailLink(email: email, challenge: pkceChallenge(verifier), redirectUri: redirect?.toString());
  } catch (_) {
    await waiter?.close();
    rethrow;
  }
  if (waiter == null) return null;
  return waiter.wait().then<String?>((back) => back?.queryParameters['token']);
}

/// Signs in with the link's [token]: null once signed in (the router moves on), or the ticket of a
/// new account, whose profile is to fill in. Throws [ApiException] (another device, link dead…).
Future<String?> signInWithEmailLink(WidgetRef ref, String token) async {
  final store = ref.read(localStoreProvider);
  final verifier = await store.read(emailLinkVerifierKey);
  if (verifier == null) throw ApiException(otherDeviceMessage);
  final result = await ref.read(authRepositoryProvider).verifyEmailLink(token: token, verifier: verifier);
  await store.write(emailLinkVerifierKey, null);
  if (result.registrationTicket != null) return result.registrationTicket;
  final signedIn = result.token;
  final user = result.user;
  if (signedIn == null || user == null) throw ApiException('Réponse de connexion invalide.');
  await ref.read(sessionProvider.notifier).signInWithToken(signedIn, user);
  return null;
}

/// The link was opened where nobody asked for it (no secret on this device).
const otherDeviceMessage = 'Ouvrez ce lien sur l’appareil où vous avez demandé la connexion.';

/// The page the e-mail's link opens (`/auth/email?token=…`): the app's loading while it signs in,
/// then the next page (home, the first launch, or the profile of a new account). A link that
/// fails says why, with « Retour à la connexion ».
class EmailLinkScreen extends ConsumerStatefulWidget {
  const EmailLinkScreen({super.key, required this.token});

  static const location = '/auth/email';

  final String? token;

  @override
  ConsumerState<EmailLinkScreen> createState() => _EmailLinkScreenState();
}

class _EmailLinkScreenState extends ConsumerState<EmailLinkScreen> {
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _signIn());
  }

  Future<void> _signIn() async {
    final token = widget.token;
    if (token == null || token.isEmpty) {
      setState(() => _error = 'Ce lien est incomplet. Demandez-en un nouveau.');
      return;
    }
    try {
      final ticket = await signInWithEmailLink(ref, token);
      if (ticket != null && mounted) context.go(ProfileEditorScreen.registrationLocation, extra: ticket);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'La connexion n’a pas abouti. Réessayez.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final error = _error;
    // The app's one loading (the logo), like at launch.
    if (error == null) return const Scaffold(body: AppLoading());
    return Scaffold(
      body: Stack(
        children: [
          const Positioned.fill(child: PosterWallBackground(dim: true)),
          SafeArea(
            child: EmptyState(
              icon: Icons.link_off_rounded,
              title: 'Connexion impossible',
              message: error,
              action: VxButton(
                label: 'Retour à la connexion',
                autofocus: true,
                onPressed: () => context.go('/sign-in'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
