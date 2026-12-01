import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../account/info_page.dart';
import '../auth/session.dart';
import '../notifications/inbox.dart' show followRequestsProvider;
import '../social/find_friends.dart';
import '../social/social_repository.dart' show socialProfileProvider;
import 'profile_settings_screen.dart';
import 'settings_rows.dart';

/// « Confidentialité » (« Paramètres » → « Compte », a page of its own since 01/12/2026, developer's
/// request: it was a group of « Paramètres »): the private account, the search engines and finding
/// friends. Each switch is saved at once ([saveProfile]). Only for an account with a username.
class PrivacySettingsScreen extends ConsumerWidget {
  const PrivacySettingsScreen({super.key});

  static const location = '/settings/privacy';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(sessionProvider).profile;
    if (profile == null) return const SizedBox();

    return InfoPage(
      title: 'Confidentialité',
      fallback: '/settings',
      children: [
        SettingsGroup(
          title: 'Profil',
          children: [
            SettingsSwitchTile(
              icon: Icons.lock_rounded,
              color: SettingsColors.blue,
              title: 'Compte privé',
              subtitle: 'Seuls les abonnés que vous acceptez voient votre activité, vos listes et vos avis.',
              value: profile.isPrivate,
              autofocus: true,
              onChanged: (value) async {
                // The page may be closed before the answer.
                final container = ProviderScope.containerOf(context, listen: false);
                final saved = await saveProfile(
                  context,
                  {'is_private': value},
                  done: value ? 'Votre compte est privé' : 'Votre compte est public',
                  icon: value ? Icons.lock_outline_rounded : Icons.lock_open_rounded,
                );
                if (!saved) return;
                container.invalidate(socialProfileProvider);
                // A public account accepts the requests waiting.
                if (!value) container.invalidate(followRequestsProvider);
              },
            ),
            SettingsSwitchTile(
              icon: Icons.travel_explore_rounded,
              color: SettingsColors.teal,
              title: 'Afficher mon profil dans les moteurs de recherche',
              value: profile.showInSearchEngines,
              onChanged: (value) => saveProfile(
                context,
                {'show_in_search_engines': value},
                done: value ? 'Profil visible dans les moteurs de recherche' : 'Profil masqué des moteurs de recherche',
                icon: Icons.travel_explore_rounded,
              ),
            ),
          ],
        ),
        SettingsGroup(
          title: 'Amis',
          last: true,
          children: [
            SettingsTile(
              icon: Icons.person_search_rounded,
              color: SettingsColors.green,
              title: 'Retrouver mes amis',
              subtitle: 'Ajoutez votre numéro, vérifié par SMS',
              onPressed: () => context.push(FindFriendsScreen.location),
            ),
            SettingsSwitchTile(
              icon: Icons.group_rounded,
              color: SettingsColors.purple,
              title: 'Laisser mes amis me retrouver',
              subtitle:
                  'Les personnes qui ont votre adresse e-mail ou votre numéro dans leurs contacts '
                  'peuvent trouver votre compte.',
              value: profile.discoverableByContacts,
              onChanged: (value) => saveProfile(
                context,
                {'discoverable_by_contacts': value},
                done: value ? 'Vos amis peuvent vous retrouver' : 'Vos amis ne peuvent plus vous retrouver',
                icon: Icons.group_rounded,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
