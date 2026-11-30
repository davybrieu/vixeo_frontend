import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_exception.dart';
import '../../core/design.dart';
import '../../core/device/layout.dart';
import '../../core/theme.dart';
import '../../core/widgets/common.dart';
import '../social/profile_view.dart' show AccountTile;
import '../social/social_repository.dart';
import 'network.dart';
import 'widgets.dart';

/// « Comptes bloqués » or « Comptes masqués » (« ⋮ » of the « Profil » page; two pages, developer's
/// request, 30/11/2026; vixeo_backend/docs/moderation.md): the blocked accounts (« Débloquer ») or
/// the accounts hidden from the feed (« Réafficher »).
class HiddenAccountsScreen extends ConsumerStatefulWidget {
  const HiddenAccountsScreen({super.key, required this.blocked});

  /// The blocked accounts; else the muted ones.
  final bool blocked;

  static const blockedLocation = '/profile/blocked-accounts';
  static const mutedLocation = '/profile/muted-accounts';

  @override
  ConsumerState<HiddenAccountsScreen> createState() => _HiddenAccountsScreenState();
}

class _HiddenAccountsScreenState extends ConsumerState<HiddenAccountsScreen> {
  final _busy = <String>{};

  bool get _blocked => widget.blocked;

  Future<void> _restore(SocialProfile member) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy.add(member.username));
    try {
      final repository = ref.read(networkRepositoryProvider);
      if (_blocked) {
        await repository.block(member.username, blocked: false);
      } else {
        await repository.mute(member.username, muted: false);
      }
      ref.invalidate(hiddenAccountsProvider);
      ref.invalidate(feedProvider);
      ref.invalidate(socialProfileProvider(member.username));
      showVxSnackOn(
        messenger,
        _blocked ? '@${member.username} est débloqué' : '@${member.username} revient dans votre fil',
        icon: Icons.check_rounded,
      );
    } on ApiException catch (e) {
      showVxSnackOn(messenger, e.message, icon: Icons.error_outline_rounded);
    } finally {
      if (mounted) setState(() => _busy.remove(member.username));
    }
  }

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final hidden = ref.watch(hiddenAccountsProvider);
    final value = hidden.value;
    final members = value == null ? null : (_blocked ? value.blocked : value.muted);

    return NetworkPage(
      title: _blocked ? 'Comptes bloqués' : 'Comptes masqués',
      onRefresh: () async {
        ref.invalidate(hiddenAccountsProvider);
      },
      children: [
        if (members == null)
          NetworkLoading(error: hidden.error, onRetry: () => ref.invalidate(hiddenAccountsProvider))
        else if (members.isEmpty)
          EmptyState(
            icon: _blocked ? Icons.block_rounded : Icons.visibility_off_outlined,
            title: _blocked ? 'Aucun compte bloqué' : 'Aucun compte masqué',
            message: _blocked
                ? 'Un compte bloqué ne voit plus ce que vous publiez, et vous ne voyez plus ce qu’il publie.'
                : 'Les publications d’un compte masqué n’apparaissent plus dans votre fil.',
          )
        else ...[
          Text(
            _blocked
                ? 'Ni vous ni eux ne voyez ce que l’autre publie, ni ne pouvez vous suivre ou vous écrire.'
                : 'Leurs publications n’apparaissent plus dans votre fil ; ils ne sont pas prévenus.',
            style: VxText.body(layout.captionSize, color: VxColors.textSecondary),
          ),
          SizedBox(height: layout.titleGap),
          for (final member in members)
            Padding(
              padding: EdgeInsets.only(bottom: layout.space(VxSpace.xs)),
              child: Row(
                children: [
                  Expanded(child: AccountTile(profile: member)),
                  SizedBox(width: layout.space(VxSpace.s)),
                  VxButton(
                    label: _blocked ? 'Débloquer' : 'Réafficher',
                    kind: VxButtonKind.outline,
                    dense: true,
                    loading: _busy.contains(member.username),
                    onPressed: () => _restore(member),
                  ),
                ],
              ),
            ),
        ],
      ],
    );
  }
}
