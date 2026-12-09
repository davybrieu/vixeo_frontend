import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design.dart';
import '../../core/device/layout.dart';
import '../../core/theme.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/page_header.dart';
import '../account/info_page.dart';
import '../catalog/catalog_repository.dart';
import 'row_preferences.dart';
import 'settings_rows.dart';

/// A row of a page, as the settings list it: its key in [RowPreferences] and its name.
typedef _RowEntry = ({String key, String title});

/// « Rangées de l’accueil »: the rows of the home page, to move up or down and to show or hide.
/// Kept on the device, for the active profile.
class RowsSettingsScreen extends ConsumerWidget {
  const RowsSettingsScreen({super.key});

  static const homeLocation = '/profile/rows/home';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // The rows as the page would show them without any preference.
    final AsyncValue<List<_RowEntry>> rows = ref
        .watch(homeProvider)
        .whenData(
          (h) => [
            // The rows the app adds, first: the titles the accounts followed watched (shown when some).
            (key: 'friends_movie', title: 'Films vus par tes amis'),
            (key: 'friends_tv', title: 'Séries vues par tes amis'),
            // The films at the cinemas near the device (shown when its position is allowed).
            (key: 'cinemas_nearby', title: 'Au cinéma près de chez vous'),
            ...[for (final s in h.sections) (key: s.key, title: s.title)],
          ],
        );
    final preferences = ref.watch(homeRowPreferencesProvider).value ?? RowPreferences.none;

    void save(RowPreferences value) => ref.read(homeRowPreferencesProvider.notifier).save(value);

    return InfoPage(
      title: 'Rangées de l’accueil',
      fallback: '/settings',
      children: [
        AsyncView(
          value: rows,
          onRetry: () => ref.invalidate(homeProvider),
          data: (all) {
            if (all.isEmpty) {
              return const EmptyState(icon: Icons.view_stream_outlined, title: 'Aucune rangée pour l’instant');
            }
            final sorted = preferences.sorted(all, (row) => row.key);
            final keys = [for (final row in sorted) row.key];

            void move(int from, int to) {
              final order = [...keys];
              order.insert(to, order.removeAt(from));
              save(RowPreferences(order: order, hidden: preferences.hidden));
            }

            void toggle(String key) {
              final hidden = {...preferences.hidden};
              if (!hidden.remove(key)) hidden.add(key);
              save(RowPreferences(order: preferences.order, hidden: hidden));
            }

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SettingsGroup(
                  footer:
                      'L’ordre des rangées de l’accueil, et celles à afficher. Ce réglage est gardé sur cet '
                      'appareil, pour ce profil.',
                  last: preferences.isDefault,
                  children: [
                    for (final (i, row) in sorted.indexed)
                      _RowLine(
                        title: row.title,
                        hidden: preferences.isHidden(row.key),
                        onUp: i == 0 ? null : () => move(i, i - 1),
                        onDown: i == sorted.length - 1 ? null : () => move(i, i + 1),
                        onToggle: () => toggle(row.key),
                      ),
                  ],
                ),
                if (!preferences.isDefault)
                  SettingsGroup(
                    last: true,
                    children: [
                      SettingsTile(
                        icon: Icons.restart_alt_rounded,
                        color: SettingsColors.gray,
                        title: 'Réinitialiser',
                        onPressed: () => save(RowPreferences.none),
                      ),
                    ],
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// One row of the page: its name, then « monter », « descendre » and « afficher / masquer ».
/// Buttons rather than drag and drop: they also work with a TV remote.
class _RowLine extends StatelessWidget {
  const _RowLine({
    required this.title,
    required this.hidden,
    required this.onUp,
    required this.onDown,
    required this.onToggle,
  });

  final String title;
  final bool hidden;
  final VoidCallback? onUp;
  final VoidCallback? onDown;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final inset = SettingsGroup.insetOf(layout);
    return Padding(
      // The buttons' icons line up with the group's inset, like the rest of the page.
      padding: EdgeInsets.fromLTRB(
        inset,
        layout.size(4, tv: 8),
        inset - VxBackButton.insetOf(layout),
        layout.size(4, tv: 8),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: VxText.body(
                layout.size(17, tv: 26),
                weight: FontWeight.w500,
                color: hidden ? VxColors.textMuted : VxColors.text,
                height: 1.3,
              ),
            ),
          ),
          VxHeaderAction(icon: Icons.arrow_upward_rounded, label: 'Monter : $title', onPressed: onUp),
          VxHeaderAction(icon: Icons.arrow_downward_rounded, label: 'Descendre : $title', onPressed: onDown),
          VxHeaderAction(
            icon: hidden ? Icons.visibility_off_outlined : Icons.visibility_outlined,
            label: hidden ? 'Afficher : $title' : 'Masquer : $title',
            active: !hidden,
            onPressed: onToggle,
          ),
        ],
      ),
    );
  }
}
