import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter/services.dart';

import '../../core/api/api_exception.dart';
import '../../core/device/layout.dart';
import '../../core/theme.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/focus_navigation.dart';
import '../../core/widgets/focusable.dart';
import '../../core/widgets/form_field.dart';
import 'device_login.dart';
import 'email_link.dart';
import 'intro_screen.dart';
import 'poster_wall.dart';
import 'session.dart';
import 'social_sign_in.dart';
import '../profiles/profile_editor_screen.dart';

/// Entry page of the app (`/sign-in`), like the other film apps' (developer's request,
/// 25/11/2026), after the presentation of the app the first time on a device ([IntroView]): the logo, a tagline, then « Continuer avec Google », « Continuer avec Apple » and
/// « Continuer avec l’e-mail ». Google and Apple sign in in a browser (social_sign_in.dart); not on
/// a TV, which signs in with a code ([TvCodeCard], also on a large screen). The e-mail asks for the
/// address right under its button, on this page ([_EmailForm], developer's request, 16/12/2026: no
/// page of its own), then sends a link that signs in (email_link.dart).
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  /// The provider whose sign-in is under way.
  SocialProvider? _pending;

  /// The e-mail form is shown under its button.
  bool _emailOpen = false;

  @override
  void initState() {
    super.initState();
    // "Session expirée" and similar messages from the session.
    final message = ref.read(sessionProvider).message;
    if (message != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) showVxSnack(context, message);
      });
    }
  }

  Future<void> _signIn(SocialProvider provider) async {
    if (_pending != null) return;
    final messenger = ScaffoldMessenger.of(context);
    // The server has no settings for it: said at once, without opening the browser.
    if (ref.read(socialProvidersProvider).value?[provider] == false) {
      showVxSnackOn(messenger, socialSignInError(provider, 'unavailable')!);
      return;
    }
    setState(() => _pending = provider);
    try {
      final result = await signInWith(ref, provider);
      if (result.registrationTicket != null && mounted) {
        context.go(ProfileEditorScreen.registrationLocation, extra: result.registrationTicket);
        return;
      }
      // Existing account: the router moves on, the message (if any) stays on the next page.
      if (result.message != null) showVxSnackOn(messenger, result.message!);
    } on ApiException catch (e) {
      showVxSnackOn(messenger, e.message);
    } finally {
      if (mounted) setState(() => _pending = null);
    }
  }

  void _cancel() {
    ref.read(browserAuthorizerProvider)?.cancel();
    setState(() => _pending = null);
  }

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    // The presentation of the app first, once per device (intro_screen.dart).
    if (ref.watch(introSeenProvider).value == false) {
      return Scaffold(
        body: Stack(
          children: [
            const Positioned.fill(child: PosterWallBackground()),
            SafeArea(child: IntroView(onDone: () => ref.read(introSeenProvider.notifier).markSeen())),
          ],
        ),
      );
    }
    final social = ref.watch(browserAuthorizerProvider) != null;
    // Known before a tap: a provider the server isn't set up for says so without the browser.
    if (social) ref.watch(socialProvidersProvider);

    final buttons = _WelcomeButtons(
      social: social,
      pending: _pending,
      onSocial: _signIn,
      emailOpen: _emailOpen,
      onEmail: () => setState(() => _emailOpen = !_emailOpen),
      onCancel: _cancel,
    );
    return Scaffold(
      body: Stack(
        children: [
          const Positioned.fill(child: PosterWallBackground()),
          SafeArea(
            child: layout.isPhone
                ? LayoutBuilder(
                    builder: (context, constraints) => SingleChildScrollView(
                      padding: EdgeInsets.symmetric(horizontal: layout.gutter),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(minHeight: constraints.maxHeight),
                        // The logo centered at the top (developer's request, 16/12/2026), then at the
                        // bottom, aligned left, the tagline, an introduction and the buttons.
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Away from the status bar (developer's request, 11/12/2026: it touched the top).
                            const Padding(
                              padding: EdgeInsets.only(top: 40),
                              child: Center(child: VxLogo(size: 32)),
                            ),
                            Padding(
                              padding: const EdgeInsets.only(top: 48, bottom: 24),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  const _Tagline(),
                                  const SizedBox(height: 12),
                                  _Intro(social: social),
                                  const SizedBox(height: 24),
                                  buttons,
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                : Center(
                    child: SingleChildScrollView(
                      padding: EdgeInsets.symmetric(horizontal: layout.gutter, vertical: 40),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: _largeWidth(layout)),
                        // Aligned left, like the phone (developer's request, 15/12/2026).
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Centered (developer's request, 16/12/2026); the text stays on the left.
                            Align(
                              alignment: Alignment.topCenter,
                              child: VxLogo(size: layout.isLarge ? layout.tv(60).clamp(34, 64).toDouble() : 44),
                            ),
                            SizedBox(height: layout.isLarge ? layout.tv(56) : 40),
                            const _Tagline(),
                            SizedBox(height: layout.isLarge ? layout.tv(16) : 12),
                            _Intro(social: social),
                            SizedBox(height: layout.isLarge ? layout.tv(48) : 32),
                            Wrap(
                              crossAxisAlignment: WrapCrossAlignment.start,
                              spacing: 48,
                              runSpacing: 40,
                              children: [
                                // TV / large screen: sign in from a phone by typing the code.
                                if (layout.isLarge) SizedBox(width: _cardWidth(layout), child: const TvCodeCard()),
                                SizedBox(width: _buttonsWidth(layout), child: buttons),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  static double _cardWidth(Layout layout) => layout.tv(620).clamp(400, 640).toDouble();
  static double _buttonsWidth(Layout layout) => layout.isLarge ? layout.tv(560).clamp(360, 560).toDouble() : 420;
  static double _largeWidth(Layout layout) =>
      layout.isLarge ? _cardWidth(layout) + 48 + _buttonsWidth(layout) : _buttonsWidth(layout);
}

/// The tagline, aligned left, one line only (developer's request, 16/12/2026: no « Partagez vos avis
/// avec la communauté »).
class _Tagline extends StatelessWidget {
  const _Tagline();

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final size = layout.isLarge ? layout.tv(54) : 24.0;
    return Text('Regardez vos films et vos séries', style: VxText.title(size).copyWith(height: 1.3));
  }
}

/// An introduction under the tagline, smaller and not bold (developer's request, 15/12/2026; no
/// « Connexion » title over it since 16/12/2026).
class _Intro extends StatelessWidget {
  const _Intro({required this.social});

  final bool social;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          social
              ? 'Connectez-vous ou créez votre compte avec Google, Apple ou votre adresse e-mail. '
                    'C’est gratuit.'
              : 'Connectez-vous ou créez votre compte avec votre adresse e-mail. C’est gratuit.',
          style: VxText.body(layout.isLarge ? layout.tv(22) : 14, color: VxColors.textMuted, height: 1.45),
        ),
      ],
    );
  }
}

/// « Continuer avec Google », « … Apple » (where a browser can sign in), « … l’e-mail ».
class _WelcomeButtons extends StatelessWidget {
  const _WelcomeButtons({
    required this.social,
    required this.pending,
    required this.onSocial,
    required this.emailOpen,
    required this.onEmail,
    required this.onCancel,
  });

  final bool social;
  final SocialProvider? pending;
  final void Function(SocialProvider provider) onSocial;

  /// The e-mail form is shown under « Continuer avec l’e-mail ».
  final bool emailOpen;
  final VoidCallback onEmail;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final gap = layout.isLarge ? layout.tv(16) : 12.0;
    final busy = pending != null;
    return FocusTraversalGroup(
      policy: vxTraversalPolicy,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (social) ...[
            _WelcomeButton(
              label: 'Continuer avec Google',
              logo: 'assets/images/sign_in/google.png',
              light: true,
              autofocus: true,
              loading: pending == SocialProvider.google,
              onPressed: busy ? null : () => onSocial(SocialProvider.google),
            ),
            SizedBox(height: gap),
            _WelcomeButton(
              label: 'Continuer avec Apple',
              logo: 'assets/images/sign_in/apple.png',
              loading: pending == SocialProvider.apple,
              onPressed: busy ? null : () => onSocial(SocialProvider.apple),
            ),
            SizedBox(height: gap),
          ],
          _WelcomeButton(
            label: 'Continuer avec l’e-mail',
            autofocus: !social,
            expanded: emailOpen,
            onPressed: busy ? null : onEmail,
          ),
          // Right under its button, sliding open (no page of its own).
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: emailOpen
                ? Padding(padding: EdgeInsets.only(top: gap), child: const _EmailForm())
                : const SizedBox(width: double.infinity),
          ),
          if (busy) ...[
            SizedBox(height: gap),
            Center(child: _TextLink(label: 'Annuler', onPressed: onCancel)),
          ],
        ],
      ),
    );
  }
}

/// A big round-ended button of the welcome page: white (Google) or dark, with a logo.
class _WelcomeButton extends StatelessWidget {
  const _WelcomeButton({
    required this.label,
    required this.onPressed,
    this.logo,
    this.light = false,
    this.loading = false,
    this.autofocus = false,
    this.expanded,
  });

  final String label;
  final VoidCallback? onPressed;
  final String? logo;
  final bool light;
  final bool loading;
  final bool autofocus;

  /// Opens something under it (the e-mail form): whether it is open, read by screen readers.
  final bool? expanded;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    // Smaller than before (developer's request, 16/12/2026: « trop gros »).
    final height = layout.isLarge ? layout.tv(68) : 48.0;
    final fontSize = layout.isLarge ? layout.tv(22) : 15.0;
    final foreground = light ? const Color(0xFF1F1F1F) : VxColors.text;
    final button = VxFocusable(
      onPressed: onPressed,
      autofocus: autofocus,
      borderRadius: height / 2,
      focusScale: 1.03,
      semanticLabel: label,
      child: Opacity(
        opacity: onPressed == null && !loading ? 0.5 : 1,
        child: Container(
          height: height,
          padding: EdgeInsets.symmetric(horizontal: height * 0.4),
          decoration: BoxDecoration(
            color: light ? Colors.white : VxColors.text.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(height / 2),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (loading)
                SizedBox.square(
                  dimension: fontSize * 1.2,
                  child: CircularProgressIndicator(strokeWidth: 2.4, color: foreground),
                )
              else if (logo != null)
                Image.asset(logo!, width: fontSize * 1.3, height: fontSize * 1.3, excludeFromSemantics: true),
              if (loading || logo != null) SizedBox(width: fontSize * 0.75),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: VxText.body(fontSize, weight: FontWeight.w600, color: foreground, height: 1.2),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return expanded == null ? button : Semantics(expanded: expanded, child: button);
  }
}

/// A small text link (« Annuler »), focusable on TV.
class _TextLink extends StatelessWidget {
  const _TextLink({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    return VxFocusable(
      onPressed: onPressed,
      borderRadius: 10,
      semanticLabel: label,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Text(
          label,
          style: VxText.body(layout.isLarge ? layout.tv(22) : 14, weight: FontWeight.w600, color: VxColors.textSecondary),
        ),
      ),
    );
  }
}

/// « Continuer avec l’e-mail », right under its button (developer's request, 16/12/2026: no page):
/// the address and « Recevoir le lien », then « Lien envoyé à … ». The link signs in on this
/// device (email_link.dart). Android TV, where no link can be opened, gets a six-digit code instead,
/// typed here too.
class _EmailForm extends ConsumerStatefulWidget {
  const _EmailForm();

  @override
  ConsumerState<_EmailForm> createState() => _EmailFormState();
}

class _EmailFormState extends ConsumerState<_EmailForm> {
  final _email = TextEditingController();
  final _code = TextEditingController();
  final _emailFocus = FocusNode(debugLabel: 'email');
  final _codeFocus = FocusNode(debugLabel: 'code');

  /// A code rather than a link: a TV can't open the e-mail's link.
  final bool _withCode = DeviceInfo.isTv;

  /// Windows: the little server the link comes back to (closed when leaving).
  LoopbackAuthorizer? _waiter;

  /// The address the link (or the code) was sent to.
  String? _sentTo;
  bool _loading = false;
  ApiException? _error;

  @override
  void initState() {
    super.initState();
    _waiter = ref.read(emailLinkWaiterProvider);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _emailFocus.requestFocus();
    });
  }

  @override
  void dispose() {
    _waiter?.close();
    _email.dispose();
    _code.dispose();
    _emailFocus.dispose();
    _codeFocus.dispose();
    super.dispose();
  }

  String get _address => _email.text.trim();

  Future<void> _send() async {
    if (_loading) return;
    final email = _address;
    if (!email.contains('@') || email.length < 3) {
      setState(() => _error = const ApiException('Adresse e-mail invalide.', fieldErrors: {'email': ['Adresse e-mail invalide.']}));
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (_withCode) {
        await ref.read(authRepositoryProvider).requestEmailCode(email: email);
        if (mounted) setState(() => _sentTo = email);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _codeFocus.requestFocus();
        });
      } else {
        final browser = await sendEmailLink(ref, email);
        if (mounted) setState(() => _sentTo = email);
        if (browser != null) unawaited(_signInWhenBack(browser, email));
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e);
    } catch (_) {
      if (mounted) {
        setState(() => _error = ApiException(
          _withCode ? 'Impossible d’envoyer le code de connexion.' : 'Impossible d’envoyer le lien de connexion.',
        ));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Windows: the e-mail's link came back to the app's little server with its token.
  Future<void> _signInWhenBack(Future<String?> browser, String email) async {
    final token = await browser;
    if (token == null || !mounted || _sentTo != email) return;
    setState(() => _loading = true);
    try {
      final ticket = await signInWithEmailLink(ref, token);
      if (ticket != null && mounted) context.go(ProfileEditorScreen.registrationLocation, extra: ticket);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// TV: the six digits of the e-mail.
  Future<void> _verifyCode() async {
    if (_loading) return;
    final code = _code.text.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      setState(() => _error = const ApiException(
        'Saisissez les 6 chiffres reçus par e-mail.',
        fieldErrors: {'code': ['Saisissez les 6 chiffres reçus par e-mail.']},
      ));
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await ref.read(authRepositoryProvider).verifyEmailCode(email: _sentTo!, code: code);
      if (result.registrationTicket != null) {
        if (mounted) context.go(ProfileEditorScreen.registrationLocation, extra: result.registrationTicket);
      } else if (result.token != null && result.user != null) {
        await ref.read(sessionProvider.notifier).signInWithToken(result.token!, result.user!);
      } else {
        throw const ApiException('Réponse de connexion invalide.');
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _changeAddress() {
    _waiter?.close();
    setState(() {
      _sentTo = null;
      _error = null;
      _code.clear();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _emailFocus.requestFocus();
    });
  }

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final gap = layout.isLarge ? layout.tv(16) : 12.0;
    final sentTo = _sentTo;
    final error = _error;
    // Under the field it is about; anything else (a dead link…) under the form.
    final inField =
        (sentTo == null && error?.field('email') != null) || (sentTo != null && error?.field('code') != null);
    final generalError = error != null && !inField ? error.field('email') ?? error.message : null;
    return FocusTraversalGroup(
      policy: vxTraversalPolicy,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (sentTo == null) ...[
            VxField(
              label: 'Adresse e-mail',
              child: TextField(
                controller: _email,
                focusNode: _emailFocus,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                autocorrect: false,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _send(),
                style: vxFieldStyle(context),
                decoration: vxFieldDecoration(context, hint: 'nom@exemple.fr', error: error?.field('email')),
              ),
            ),
            SizedBox(height: gap),
            VxButton(
              label: _withCode ? 'Recevoir un code' : 'Recevoir le lien',
              onPressed: _send,
              loading: _loading,
              expand: true,
            ),
          ] else if (_withCode) ...[
            _SentNote(
              text: 'Un code à 6 chiffres a été envoyé à $sentTo. Il est valable 10 minutes.',
            ),
            SizedBox(height: gap),
            VxField(
              label: 'Code reçu par e-mail',
              child: TextField(
                controller: _code,
                focusNode: _codeFocus,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                autofillHints: const [AutofillHints.oneTimeCode],
                maxLength: 6,
                textAlign: TextAlign.center,
                style: VxText.title(layout.isLarge ? layout.tv(36) : 28).copyWith(letterSpacing: 10),
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _verifyCode(),
                decoration: vxFieldDecoration(context, error: error?.field('code')),
              ),
            ),
            SizedBox(height: gap),
            VxButton(label: 'Valider', onPressed: _verifyCode, loading: _loading, expand: true),
          ] else
            _SentNote(
              text: 'Lien envoyé à $sentTo. Ouvrez-le sur cet appareil pour vous connecter'
                  '${_waiter != null ? ', en gardant Vixeo ouvert' : ''}. Il est valable 15 minutes.',
              loading: _loading,
            ),
          if (generalError != null) ...[
            SizedBox(height: gap),
            Text(generalError, style: VxText.body(layout.isLarge ? layout.tv(20) : 14, color: VxColors.error)),
          ],
          if (sentTo != null) ...[
            SizedBox(height: gap / 2),
            Wrap(
              spacing: 4,
              children: [
                _TextLink(label: _withCode ? 'Renvoyer un code' : 'Renvoyer le lien', onPressed: _send),
                _TextLink(label: 'Modifier l’adresse', onPressed: _changeAddress),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// « Lien envoyé à … »: what to do next, in a soft box with the mail icon.
class _SentNote extends StatelessWidget {
  const _SentNote({required this.text, this.loading = false});

  final String text;

  /// Windows: the link came back, the sign-in is under way.
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final size = layout.isLarge ? layout.tv(20) : 14.0;
    final radius = layout.isLarge ? layout.tv(20) : 14.0;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: EdgeInsets.all(layout.isLarge ? layout.tv(20) : 14),
        decoration: BoxDecoration(
          color: VxColors.field.withValues(alpha: 0.92),
          borderRadius: BorderRadius.circular(radius),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            loading
                ? SizedBox.square(
                    dimension: size * 1.5,
                    child: const CircularProgressIndicator(strokeWidth: 2.4, color: VxColors.accent),
                  )
                : Icon(Icons.mark_email_read_outlined, size: size * 1.5, color: VxColors.accent),
            SizedBox(width: size * 0.8),
            Expanded(
              child: Text(text, style: VxText.body(size, color: VxColors.textSoft, height: 1.45)),
            ),
          ],
        ),
      ),
    );
  }
}
