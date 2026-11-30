import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_exception.dart';
import '../../core/design.dart';
import '../../core/device/layout.dart';
import '../../core/theme.dart';
import '../../core/widgets/common.dart';
import '../auth/models.dart';
import '../auth/session.dart';
import '../catalog/models.dart' show formatFrenchDate;
import '../profiles/settings_rows.dart';
import 'info_page.dart';

final devicesProvider = FutureProvider.autoDispose<List<Device>>((ref) => ref.read(authRepositoryProvider).devices());

/// "Appareils connectés" (`/profile/devices`): every device signed in to the account, and a way
/// to sign one out (a lost phone, an old TV…).
class DevicesScreen extends ConsumerWidget {
  const DevicesScreen({super.key});

  /// Asks first, then signs [device] out (this device: the session ends here).
  Future<void> _signOut(BuildContext context, WidgetRef ref, Device device) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(device.current ? 'Se déconnecter de cet appareil ?' : 'Déconnecter « ${device.name} » ?'),
        content: Text(
          'Il faudra se reconnecter sur cet appareil pour l’utiliser à nouveau.',
          style: VxText.body(15, color: VxColors.textSoft),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
          VxButton(
            label: device.current ? 'Se déconnecter' : 'Déconnecter',
            autofocus: true,
            onPressed: () => Navigator.pop(context, true),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    if (device.current) {
      await ref.read(sessionProvider.notifier).logout();
      return;
    }
    try {
      await ref.read(authRepositoryProvider).revokeDevice(device.id);
      ref.invalidate(devicesProvider);
      if (context.mounted) {
        showVxSnack(context, '« ${device.name} » a été déconnecté.', icon: Icons.logout_rounded);
      }
    } on ApiException catch (e) {
      if (context.mounted) showVxSnack(context, e.message, icon: Icons.error_outline_rounded);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final devices = ref.watch(devicesProvider);

    return InfoPage(
      title: 'Appareils connectés',
      fallback: '/settings',
      children: [
        AsyncView(
          value: devices,
          onRetry: () => ref.invalidate(devicesProvider),
          data: (list) => SettingsGroup(
            footer:
                'Chaque appareil reste connecté 180 jours. Déconnectez ceux que vous n’utilisez plus ou que vous '
                'ne reconnaissez pas.',
            last: true,
            children: [
              for (final (i, device) in list.indexed)
                SettingsTile(
                  icon: _iconOf(device),
                  color: device.current ? SettingsColors.green : SettingsColors.gray,
                  title: device.name,
                  subtitle: _details(device),
                  autofocus: i == 0,
                  trailing: Text(
                    device.current ? 'Se déconnecter' : 'Déconnecter',
                    style: VxText.body(
                      Layout.of(context).size(15, tv: 22),
                      weight: FontWeight.w600,
                      color: VxColors.dangerText,
                    ),
                  ),
                  semanticLabel: [
                    device.name,
                    _details(device),
                    device.current ? 'Se déconnecter' : 'Déconnecter',
                  ].where((part) => part.isNotEmpty).join('. '),
                  onPressed: () => _signOut(context, ref, device),
                ),
            ],
          ),
        ),
      ],
    );
  }

  static IconData _iconOf(Device device) {
    final name = device.name.toLowerCase();
    if (name.contains('tv')) return Icons.tv_rounded;
    if (name.contains('web') || name.contains('mac') || name.contains('windows')) return Icons.computer_rounded;
    return Icons.smartphone_rounded;
  }

  /// « Cet appareil », the last activity, when it signed in and until when.
  static String _details(Device device) {
    final details = [
      if (device.lastUsedAt != null) 'Dernière activité le ${formatFrenchDate(device.lastUsedAt!)}',
      if (device.signedInAt != null) 'connecté le ${formatFrenchDate(device.signedInAt!)}',
      if (device.expiresAt != null) 'jusqu’au ${formatFrenchDate(device.expiresAt!)}',
    ].join(', ');
    return [if (device.current) 'Cet appareil', if (details.isNotEmpty) details].join(' · ');
  }
}
