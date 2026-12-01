import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/widgets/choice.dart';
import '../account/info_page.dart';
import '../auth/models.dart';
import '../auth/session.dart';
import 'languages.dart';
import 'profile_settings_screen.dart';
import 'settings_rows.dart';

/// « Lecture » (Paramètres → Général): the profile's languages, the moments the player skips by
/// itself, « Masquer les spoilers des épisodes » and the rating proposed at the end of a movie or
/// an episode. Values are saved on the
/// profile and synchronized between its devices.
class ProfilePreferencesScreen extends ConsumerWidget {
  const ProfilePreferencesScreen({super.key, this.setting});

  static const location = '/profile/preferences';

  /// « Désactiver dans les paramètres » of the rating proposed after watching: this page, with
  /// the focus on « Proposer de noter à la fin ».
  static const rateAfterWatchingLocation = '$location?setting=rate';

  /// The setting to put forward (`?setting=rate`): it has the focus on arrival.
  final String? setting;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(sessionProvider).profile;
    if (profile == null) return const SizedBox();

    Future<void> pickAudio() async {
      final choice = await showVxChoice<String>(
        context,
        title: 'Langue audio',
        selected: profile.audioLanguage,
        options: [(null, 'Version originale'), for (final e in audioLanguages.entries) (e.key, e.value)],
      );
      if (choice == null || !context.mounted || choice.$1 == profile.audioLanguage) return;
      await saveProfile(
        context,
        {'audio_language': choice.$1},
        done: 'Langue audio : ${audioLanguageLabel(choice.$1).toLowerCase()}',
        icon: Icons.record_voice_over_outlined,
      );
    }

    Future<void> pickSubtitles() async {
      final choice = await showVxChoice<String>(
        context,
        title: 'Sous-titres',
        selected: profile.subtitleLanguage,
        options: [(null, 'Désactivés'), for (final e in subtitleLanguages.entries) (e.key, e.value)],
      );
      if (choice == null || !context.mounted || choice.$1 == profile.subtitleLanguage) return;
      await saveProfile(
        context,
        {'subtitle_language': choice.$1},
        done: choice.$1 == null ? 'Sous-titres désactivés' : 'Sous-titres : ${subtitleLanguageLabel(choice.$1)}',
        icon: Icons.subtitles_outlined,
      );
    }

    Future<void> toggle(String field, bool value, String label) => saveProfile(
      context,
      {field: value},
      done: value ? '$label : passé automatiquement' : '$label : bouton « Passer »',
      icon: Icons.fast_forward_rounded,
    );

    return InfoPage(
      title: 'Lecture',
      fallback: '/settings',
      children: [
        SettingsGroup(
          title: 'Langues',
          footer: 'Ces préférences sont synchronisées entre vos appareils.',
          children: [
            SettingsTile(
              icon: Icons.record_voice_over_rounded,
              color: SettingsColors.blue,
              title: 'Langue audio préférée',
              value: audioLanguageLabel(profile.audioLanguage),
              autofocus: setting != 'rate',
              onPressed: pickAudio,
            ),
            SettingsTile(
              icon: Icons.subtitles_rounded,
              color: SettingsColors.teal,
              title: 'Sous-titres',
              value: subtitleLanguageLabel(profile.subtitleLanguage),
              onPressed: pickSubtitles,
            ),
          ],
        ),
        SettingsGroup(
          title: 'Passer automatiquement',
          footer: 'Le lecteur passe ces moments tout seul. Sinon, il affiche un bouton « Passer ».',
          children: [
            for (final (field, label, value) in _skips(profile))
              SettingsSwitchTile(
                title: label,
                value: value,
                onLabel: 'passé automatiquement',
                offLabel: 'bouton Passer',
                onChanged: (v) => toggle(field, v, label),
              ),
          ],
        ),
        // « Masquer les spoilers des épisodes » (developer's request, 01/12/2026: here, not in
        // « Paramètres »).
        SettingsGroup(
          title: 'Épisodes',
          footer: 'Floute l’image, le titre et le résumé des épisodes, et masque leur durée, leur date et leur note.',
          children: [
            SettingsSwitchTile(
              icon: Icons.visibility_off_rounded,
              color: SettingsColors.indigo,
              title: 'Masquer les spoilers des épisodes',
              value: profile.noSpoiler,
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
          title: 'Après la lecture',
          footer: 'À la fin d’un film ou d’un épisode, Vixeo propose de le noter et d’écrire un avis.',
          last: true,
          children: [
            SettingsSwitchTile(
              icon: Icons.star_rounded,
              color: SettingsColors.orange,
              title: 'Proposer de noter à la fin',
              value: profile.rateAfterWatching,
              autofocus: setting == 'rate',
              onChanged: (value) => saveProfile(
                context,
                {'rate_after_watching': value},
                done: value ? 'Note proposée à la fin de la lecture' : 'Note plus proposée à la fin de la lecture',
                icon: Icons.star_outline_rounded,
              ),
            ),
          ],
        ),
      ],
    );
  }

  static List<(String, String, bool)> _skips(Profile p) => [
    ('skip_intro', 'Générique de début', p.skipIntro),
    ('skip_recap', 'Résumé « Précédemment »', p.skipRecap),
    ('skip_credits', 'Générique de fin', p.skipCredits),
    ('skip_preview', 'Aperçu de l’épisode suivant', p.skipPreview),
  ];
}
