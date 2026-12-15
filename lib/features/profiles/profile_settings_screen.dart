import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/api_exception.dart';
import '../../core/device/layout.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/page_header.dart';
import '../account/import_screen.dart';
import '../assistants/assistants_screen.dart';
import '../account/info_page.dart';
import '../auth/session.dart';
import '../notifications/inbox.dart' show socialAvailable;
import '../notifications/notifications_screen.dart';
import '../updates/updates.dart' show appVersionProvider;
import 'message_settings_screen.dart';
import 'privacy_settings_screen.dart';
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
                    // « Confidentialité »: a page of its own (developer's request, 01/12/2026: not a
                    // group of this page); for an account with a username.
                    if (withPage)
                      SettingsTile(
                        icon: Icons.lock_rounded,
                        color: SettingsColors.teal,
                        title: 'Confidentialité',
                        onPressed: () => context.push(PrivacySettingsScreen.location),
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
                // Import from another app (with how to export from it) and export (developer's
                // request, 07/12/2026, like Bingers).
                SettingsGroup(
                  title: 'Vos données',
                  children: [
                    SettingsTile(
                      icon: Icons.download_rounded,
                      color: SettingsColors.orange,
                      title: 'Importer mes données',
                      onPressed: () => context.push(ImportScreen.location),
                    ),
                    SettingsTile(
                      icon: Icons.upload_rounded,
                      color: SettingsColors.purple,
                      title: 'Exporter mes données',
                      onPressed: () => context.push(ExportScreen.location),
                    ),
                  ],
                ),
                SettingsGroup(
                  title: 'Général',
                  last: version == null,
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
                    // « Assistants IA » (developer's request, 15/12/2026, after Bingers): Claude,
                    // ChatGPT, Le Chat… connected to the account through the MCP server of the API.
                    SettingsTile(
                      icon: Icons.auto_awesome_rounded,
                      color: SettingsColors.purple,
                      title: 'Assistants IA',
                      onPressed: () => context.push(AssistantsScreen.location),
                    ),
                    // « Messages » (developer's request, 01/12/2026): its page holds « Qui peut
                    // m’écrire »; for an account with a username.
                    if (withPage)
                      SettingsTile(
                        icon: Icons.chat_bubble_rounded,
                        color: SettingsColors.green,
                        title: 'Messages',
                        onPressed: () => context.push(MessageSettingsScreen.location),
                      ),
                  ],
                ),
                // « À propos »: the version only (no « Licences » since 01/12/2026, developer's request).
                if (version != null)
                  SettingsGroup(
                    title: 'À propos',
                    last: true,
                    children: [
                      SettingsTile(
                        icon: Icons.info_rounded,
                        color: SettingsColors.gray,
                        title: 'Version',
                        value: '${version.version} (${version.build})',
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
