import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design.dart';
import '../../core/device/layout.dart';
import '../../core/theme.dart';
import '../account/info_page.dart';
import '../auth/models.dart';
import '../auth/session.dart';
import 'profile_settings_screen.dart';
import 'settings_rows.dart';

/// « Messages » (« Paramètres » → « Général » → « Messages », developer's request, 01/12/2026):
/// « Qui peut m’écrire »: everyone (the default), the people I follow, or nobody (`messages_from` of
/// the profile, applied by the API when someone starts a conversation, adds me to a group or keeps
/// writing in a request). A tap chooses at once ([saveProfile]); the chosen row has a check. Only for
/// an account with a username.
class MessageSettingsScreen extends ConsumerWidget {
  const MessageSettingsScreen({super.key});

  static const location = '/settings/messages';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(sessionProvider).profile;
    if (profile == null) return const SizedBox();
    final layout = Layout.of(context);
    final mark = layout.size(20, tv: 32);

    Future<void> choose(MessagesFrom choice) async {
      if (choice == profile.messagesFrom) return;
      await saveProfile(
        context,
        {'messages_from': choice.slug},
        done: 'Qui peut vous écrire : ${choice.label.toLowerCase()}',
        icon: Icons.chat_bubble_rounded,
      );
    }

    return InfoPage(
      title: 'Messages',
      fallback: '/settings',
      children: [
        SettingsGroup(
          title: 'Qui peut m’écrire',
          footer:
              'Les conversations que vous avez déjà acceptées continuent. Vous pouvez toujours accepter '
              'une demande reçue.',
          last: true,
          children: [
            for (final choice in MessagesFrom.values)
              SettingsTile(
                title: choice.label,
                autofocus: choice == profile.messagesFrom,
                semanticLabel: choice == profile.messagesFrom ? '${choice.label}, choisi' : choice.label,
                onPressed: () => choose(choice),
                trailing: choice == profile.messagesFrom
                    ? Icon(Icons.check_rounded, size: mark, color: VxColors.accent)
                    : SizedBox.square(dimension: mark),
              ),
          ],
        ),
      ],
    );
  }
}
