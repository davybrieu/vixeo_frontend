import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/api_exception.dart';
import '../../core/device/layout.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/page_header.dart';
import '../account/info_page.dart';
import '../auth/session.dart';
import '../notifications/inbox.dart' show socialAvailable;
import '../notifications/notifications_screen.dart';
import '../updates/updates.dart' show appVersionProvider;
import 'languages.dart';
import 'no_spoiler.dart';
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
    final noSpoiler = ref.watch(noSpoilerProvider);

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
                SettingsGroup(
                  title: 'Général',
                  children: [
                    SettingsTile(
                      icon: Icons.play_arrow_rounded,
                      color: SettingsColors.red,
                      title: 'Lecture',
                      value: audioLanguageLabel(profile.audioLanguage),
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
                  footer: 'Floute l’image, le titre et le résumé des épisodes, et masque leur durée, leur date '
                      'et leur note.',
                  children: [
                    SettingsSwitchTile(
                      icon: Icons.visibility_off_rounded,
                      color: SettingsColors.indigo,
                      title: 'Masquer les spoilers des épisodes',
                      value: noSpoiler,
                      onChanged: (value) => saveProfile(
                        context,
                        {'no_spoiler': value},
                        done: value ? 'Spoilers des épisodes masqués' : 'Spoilers des épisodes affichés',
                        icon: Icons.visibility_off_outlined,
                      ),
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
