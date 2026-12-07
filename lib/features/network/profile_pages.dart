import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/design.dart';
import '../../core/device/layout.dart';
import '../../core/widgets/page_header.dart';
import '../auth/session.dart';
import '../catalog/models.dart' show Paged;
import '../catalog/paging.dart';
import 'actions.dart' show newListLocation;
import 'network.dart';
import 'profile_sections.dart';
import 'widgets.dart';

// The whole page behind the lists of a profile: every list (« À voir » first). No « Bilan de
// l'année » any more (developer's request, 07/12/2026). [username] null = the active profile.

/// The active profile's username, or [username].
String? _who(WidgetRef ref, String? username) => username ?? ref.watch(sessionProvider).profile?.username;

/// Every list of a profile (`/profile/lists`, `/member/:username/lists`): « À voir » first (it
/// can't be deleted), then the others, 20 at a time (the next ones as the page scrolls).
class ProfileListsScreen extends ConsumerWidget {
  const ProfileListsScreen({super.key, this.username});

  final String? username;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = Layout.of(context);
    final mine = username == null;
    final who = _who(ref, username) ?? '';
    FutureProvider<Paged<SocialList>> page(int page) =>
        mine ? myListsProvider((null, page)) : memberListsProvider((who, page));

    return PagedBuilder<SocialList>(
      page: page,
      builder: (context, pages, nearEnd) => LoadMoreOnScroll(
        // The lists are built at once: the next page when the end of the page comes into view.
        onEnd: pages.complete ? null : () => nearEnd(pages.items.length, pages.items.length),
        child: NetworkPage(
          title: mine ? 'Mes listes' : 'Listes de @$who',
          actions: [
            if (mine)
              VxHeaderAction(
                icon: Icons.add_rounded,
                label: 'Nouvelle liste',
                onPressed: () => context.push(newListLocation()),
              ),
          ],
          onRefresh: () async {
            if (mine) {
              ref.invalidate(myListsProvider);
            } else {
              ref.invalidate(memberListsProvider);
            }
          },
          children: [
            if (pages.loaded == 0)
              NetworkLoading(
                error: pages.error,
                onRetry: () => ref.invalidate(page(1)),
              )
            else ...[
              WatchlistCard(username: mine ? null : who),
              for (final list in pages.items) ...[
                SizedBox(height: layout.listGap),
                ListPost(list: list, showAuthor: false),
              ],
              PagedFooter(pages: pages, page: page),
            ],
          ],
        ),
      ),
    );
  }
}

