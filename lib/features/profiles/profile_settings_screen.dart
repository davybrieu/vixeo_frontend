import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/api_exception.dart';
import '../../core/device/layout.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/page_header.dart';
import '../account/info_page.dart';
import '../auth/session.dart';
import '../notifications/inbox.dart' show followRequestsProvider, socialAvailable;
import '../notifications/notifications_screen.dart';
import '../social/find_friends.dart';
import '../social/social_repository.dart' show socialProfileProvider;
import '../updates/updates.dart' show appVersionProvider;
import 'profile_editor_screen.dart';
import 'profile_preferences_screen.dart';
import 'profiles_screen.dart';
import 'rows_settings_screen.dart';
import 'settings_rows.dart';

/// Saves profile fields with the API and refreshes the account profile, then
/// confirms with an alert. [context] is only read before the request: the save may end
/// after the screen that asked for it was closed.
Future<bool> saveProfile(
  BuildContext context,
  Map<String, Object?> fields, {
  required String done,
  IconData? icon,
}) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final messenger = ScaffoldMessenger.of(context);
  final profile = container.read(sessionProvider).profile;
  if (profile == null) return false;
  try {
    final updated = await container.read(authRepositoryProvider).updateProfile(profile.id, fields);
    container.read(sessionProvider.notifier).updateProfile(updated);
    container.invalidate(profilesProvider);
    showVxSnackOn(messenger, done, icon: icon ?? Icons.check_circle_rounded);
    return true;
  } on ApiException catch (e) {
    showVxSnackOn(messenger, e.message, icon: Icons.error_outline_rounded);
    return false;
  }
}

/// « Paramètres » (developer's request, 30/11/2026: like the settings of iOS or of Bingers): groups
/// of rows with a colored icon, a value in grey and a chevron. The profile is edited from the
/// « ⋮ » of its page (« Modifier mon profil », « Comptes bloqués », « Comptes masqués »,
/// « Se déconnecter »);
/// every account has exactly one profile, there is no profile-switching page.
class ProfileSettingsScreen extends ConsumerWidget {
  const ProfileSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = Layout.of(context);
    final profile = ref.watch(sessionProvider).profile;
    if (profile == null) return const SizedBox();
    final withPage = socialAvailable(ref.watch(sessionProvider));
    final version = ref.watch(appVersionProvider).value;

    // A main page (a tab), or opened from the profile page on a phone (back arrow).
    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          VxPageHeader(title: 'Paramètres', back: layout.isPhone && withPage),
          Expanded(
            child: InfoBody(
              children: [
                // A profile without a page of its own (no username yet) has no « ⋮ » to edit it.
                if (!withPage)
                  SettingsGroup(
                    title: 'Profil',
                    children: [
                      SettingsTile(
                        icon: Icons.edit_rounded,
                        color: SettingsColors.purple,
                        title: 'Modifier le profil',
                        onPressed: () => context.push(ProfileEditorScreen.editLocation(profile.id)),
                      ),
                    ],
                  ),
                SettingsGroup(
                  title: 'Compte',
                  children: [
                    SettingsTile(
                      icon: Icons.person_rounded,
                      color: SettingsColors.blue,
                      title: 'Compte',
                      onPressed: () => context.push('/profile/account'),
                    ),
                    SettingsTile(
                      icon: Icons.devices_rounded,
                      color: SettingsColors.green,
                      title: 'Appareils connectés',
                      onPressed: () => context.push('/profile/devices'),
                    ),
                    if (!DeviceInfo.isTv)
                      SettingsTile(
                        icon: Icons.tv_rounded,
                        color: SettingsColors.indigo,
                        title: 'Connecter une TV',
                        onPressed: () => context.push('/tv'),
                      ),
                  ],
                ),
                // « Confidentialité » (developer's request, 01/12/2026; « Compte privé » was in
                // « Modifier le profil »).
                if (withPage)
                  SettingsGroup(
                    title: 'Confidentialité',
                    children: [
                      SettingsSwitchTile(
                        icon: Icons.lock_rounded,
                        color: SettingsColors.blue,
                        title: 'Compte privé',
                        subtitle: 'Seuls les abonnés que vous acceptez voient votre activité, vos listes et vos avis.',
                        value: profile.isPrivate,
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
                          done: value
                              ? 'Profil visible dans les moteurs de recherche'
                              : 'Profil masqué des moteurs de recherche',
                          icon: Icons.travel_explore_rounded,
                        ),
                      ),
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
                        subtitle: 'Les personnes qui ont votre adresse e-mail ou votre numéro dans leurs contacts '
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
                SettingsGroup(
                  title: 'Général',
                  children: [
                    SettingsTile(
                      icon: Icons.play_arrow_rounded,
                      color: SettingsColors.red,
                      title: 'Lecture',
                      onPressed: () => context.push(ProfilePreferencesScreen.location),
                    ),
                    // The home rows: their order, shown or hidden (developer's request,
                    // 30/11/2026: here, no button on the home page any more).
                    SettingsTile(
                      icon: Icons.view_agenda_rounded,
                      color: SettingsColors.orange,
                      title: 'Rangées de l’accueil',
                      onPressed: () => context.push(RowsSettingsScreen.homeLocation),
                    ),
                    SettingsTile(
                      icon: Icons.notifications_rounded,
                      color: SettingsColors.pink,
                      title: 'Notifications',
                      onPressed: () => context.push(NotificationsScreen.location),
                    ),
                  ],
                ),
                SettingsGroup(
                  title: 'À propos',
                  last: true,
                  children: [
                    if (version != null)
                      SettingsTile(
                        icon: Icons.info_rounded,
                        color: SettingsColors.gray,
                        title: 'Version',
                        value: '${version.version} (${version.build})',
                      ),
                    SettingsTile(
                      icon: Icons.description_rounded,
                      color: SettingsColors.gray,
                      title: 'Licences',
                      onPressed: () => showLicensePage(
                        context: context,
                        applicationName: 'Vixeo',
                        applicationVersion: version == null ? null : '${version.version} (${version.build})',
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
