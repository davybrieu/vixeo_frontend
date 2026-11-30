import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/api_exception.dart';
import '../../core/design.dart';
import '../../core/device/layout.dart';
import '../../core/theme.dart';
import '../../core/widgets/common.dart';
import '../auth/session.dart';
import '../auth/email_sign_in.dart';
import '../profiles/settings_rows.dart';
import 'info_page.dart';

class AccountScreen extends ConsumerStatefulWidget {
  const AccountScreen({super.key});
  @override
  ConsumerState<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends ConsumerState<AccountScreen> {
  bool _exporting = false;

  Future<void> _export() async {
    setState(() => _exporting = true);
    try {
      final message = await ref.read(authRepositoryProvider).exportData();
      if (mounted) showVxSnack(context, message, icon: Icons.mark_email_read_outlined);
    } on ApiException catch (e) {
      if (mounted) showVxSnack(context, e.message, icon: Icons.error_outline_rounded);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  void _changeEmail() => context.push(ChangeEmailScreen.location);

  void _delete() => context.push(DeleteAccountScreen.location);

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(sessionProvider.select((s) => s.user));
    return InfoPage(
      title: 'Mon compte',
      fallback: '/settings',
      children: [
        SettingsGroup(
          title: 'Adresse e-mail',
          footer: 'Elle sert à vous connecter : à chaque connexion, Vixeo y envoie un code à six chiffres.',
          children: [
            SettingsTile(
              icon: Icons.mail_rounded,
              color: SettingsColors.blue,
              title: user?.email ?? 'Adresse e-mail',
            ),
            SettingsTile(
              icon: Icons.alternate_email_rounded,
              color: SettingsColors.indigo,
              title: 'Modifier l’adresse e-mail',
              autofocus: true,
              onPressed: _changeEmail,
            ),
          ],
        ),
        SettingsGroup(
          title: 'Vos données',
          footer: 'Un fichier envoyé par e-mail, avec tout ce que Vixeo garde sur votre compte : profil, listes, '
              'avis, progression et appareils connectés.',
          children: [
            SettingsTile(
              icon: Icons.download_rounded,
              color: SettingsColors.green,
              title: 'Recevoir mes données',
              busy: _exporting,
              onPressed: _export,
            ),
          ],
        ),
        SettingsGroup(
          footer: 'Le compte et tout ce qu’il contient seront effacés définitivement. Tous les appareils seront '
              'déconnectés.',
          last: true,
          children: [
            SettingsTile(
              icon: Icons.delete_forever_rounded,
              color: SettingsColors.red,
              title: 'Supprimer mon compte',
              destructive: true,
              onPressed: _delete,
            ),
          ],
        ),
      ],
    );
  }
}

/// « Modifier l’adresse e-mail » (`/profile/account/email`, a page, not a window: developer's
/// request, 30/11/2026): the new address, then a confirmation link sent to it, opened in a browser
/// and back to the app (`changeEmailWithLink`). The page closes once the address is confirmed.
class ChangeEmailScreen extends ConsumerStatefulWidget {
  const ChangeEmailScreen({super.key});

  static const location = '/profile/account/email';

  @override
  ConsumerState<ChangeEmailScreen> createState() => _ChangeEmailScreenState();
}

class _ChangeEmailScreenState extends ConsumerState<ChangeEmailScreen> {
  final _email = TextEditingController();
  String? _error;
  bool _loading = false;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    final email = _email.text.trim();
    if (!email.contains('@')) {
      setState(() => _error = 'Adresse e-mail invalide.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await changeEmailWithLink(ref, email: email);
      if (result == null || !mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      final router = GoRouter.maybeOf(context);
      await ref.read(sessionProvider.notifier).signInWithToken(result.token, result.user);
      showVxSnackOn(messenger, 'Votre nouvelle adresse e-mail a été confirmée.');
      if (router != null && router.canPop()) {
        router.pop();
      } else if (mounted) {
        Navigator.of(context).maybePop();
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.field('email') ?? e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final current = ref.watch(sessionProvider.select((s) => s.user?.email));
    final layout = Layout.of(context);
    return InfoPage(
      title: 'Adresse e-mail',
      fallback: '/profile/account',
      children: [
        InfoIntro(
          'Saisissez votre nouvelle adresse. Vixeo y envoie un lien de confirmation : une fois ouvert, elle '
          'remplace ${current ?? 'l’adresse actuelle'} pour vous connecter.',
        ),
        TextField(
          controller: _email,
          autofocus: true,
          keyboardType: TextInputType.emailAddress,
          autofillHints: const [AutofillHints.email],
          autocorrect: false,
          textInputAction: TextInputAction.done,
          decoration: InputDecoration(labelText: 'Nouvelle adresse e-mail', errorText: _error),
          onSubmitted: (_) => _confirm(),
        ),
        SizedBox(height: layout.space(VxSpace.l)),
        VxButton(label: 'Envoyer le lien de confirmation', expand: true, loading: _loading, onPressed: _confirm),
      ],
    );
  }
}

/// « Supprimer mon compte » (`/profile/account/delete`, a page, not a window: developer's request,
/// 30/11/2026): what will be erased, then « Supprimer définitivement ». Nothing has the focus on
/// arrival but the back arrow (a remote must not land on the button).
class DeleteAccountScreen extends ConsumerStatefulWidget {
  const DeleteAccountScreen({super.key});

  static const location = '/profile/account/delete';

  @override
  ConsumerState<DeleteAccountScreen> createState() => _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends ConsumerState<DeleteAccountScreen> {
  bool _loading = false;
  String? _error;

  Future<void> _confirm() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await ref.read(authRepositoryProvider).deleteAccount();
      // Signed out: the router leaves this page for the sign-in one.
      await ref.read(sessionProvider.notifier).forget(message: 'Votre compte et toutes ses données ont été supprimés.');
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    return InfoPage(
      title: 'Supprimer le compte',
      fallback: '/profile/account',
      backAutofocus: true,
      children: [
        const InfoIntro('Le compte et tout ce qu’il contient seront effacés définitivement. Cette action est irréversible.'),
        const InfoSection(
          title: 'Ce qui sera supprimé',
          children: [
            InfoBullet('Votre profil, sa photo et sa couverture'),
            InfoBullet('Vos listes, « À voir », vos J’aime et vos titres vus'),
            InfoBullet('Vos avis, vos commentaires et votre progression'),
            InfoBullet('Vos messages, vos abonnés et vos abonnements'),
          ],
        ),
        const InfoText('Tous vos appareils seront déconnectés.'),
        if (_error != null) ...[
          SizedBox(height: layout.space(VxSpace.s)),
          Text(_error!, style: VxText.body(layout.bodySize, color: VxColors.error)),
        ],
        SizedBox(height: layout.space(VxSpace.l)),
        VxButton(
          label: 'Supprimer définitivement',
          kind: VxButtonKind.danger,
          expand: true,
          loading: _loading,
          onPressed: _confirm,
        ),
      ],
    );
  }
}
