import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_exception.dart';
import '../../core/design.dart';
import '../../core/device/layout.dart';
import '../../core/widgets/common.dart';
import '../account/info_page.dart';
import '../notifications/inbox.dart';
import '../notifications/inbox_screen.dart' show FollowRequestRow;
import 'social_repository.dart';

/// « Mes demandes d’abonnement » (`/profile/follow-requests`, opened from my « Abonnés »;
/// developer's request, 07/12/2026): the accounts that asked to follow my private account, each to
/// accept (✓) or decline (✕). The same rows as on « Notifications ».
class FollowRequestsScreen extends ConsumerStatefulWidget {
  const FollowRequestsScreen({super.key});

  static const location = '/profile/follow-requests';

  @override
  ConsumerState<FollowRequestsScreen> createState() => _FollowRequestsScreenState();
}

class _FollowRequestsScreenState extends ConsumerState<FollowRequestsScreen> {
  final _answering = <String>{};

  Future<void> _answer(SocialProfile profile, {required bool accept}) async {
    final username = profile.username;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _answering.add(username));
    try {
      final repository = ref.read(socialRepositoryProvider);
      if (accept) {
        await repository.acceptRequest(username);
      } else {
        await repository.declineRequest(username);
      }
      if (!mounted) return;
      ref
        ..invalidate(followRequestsProvider)
        ..invalidate(activityFeedProvider)
        ..invalidate(socialProfileProvider)
        ..invalidate(socialConnectionsProvider);
      showVxSnackOn(messenger, accept ? '@$username vous suit désormais' : 'Demande de @$username refusée');
    } on ApiException catch (e) {
      showVxSnackOn(messenger, e.message, icon: Icons.error_outline_rounded);
    } catch (_) {
      showVxSnackOn(messenger, 'Impossible de répondre à la demande.', icon: Icons.error_outline_rounded);
    } finally {
      if (mounted) setState(() => _answering.remove(username));
    }
  }

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    return InfoPage(
      title: 'Demandes d’abonnement',
      fallback: '/profile',
      children: [
        AsyncView(
          value: ref.watch(followRequestsProvider),
          onRetry: () => ref.invalidate(followRequestsProvider),
          data: (requests) => requests.isEmpty
              ? const EmptyState(
                  icon: Icons.person_add_alt_rounded,
                  title: 'Aucune demande',
                  message: 'Quand votre compte est privé, les demandes d’abonnement arrivent ici.',
                )
              : Column(
                  children: [
                    for (final (i, profile) in requests.indexed) ...[
                      if (i > 0) SizedBox(height: layout.listGap),
                      FollowRequestRow(
                        profile: profile,
                        autofocus: i == 0,
                        busy: _answering.contains(profile.username),
                        onAnswer: (accept) => _answer(profile, accept: accept),
                      ),
                    ],
                  ],
                ),
        ),
      ],
    );
  }
}
