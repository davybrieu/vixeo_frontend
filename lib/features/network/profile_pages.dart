import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/design.dart';
import '../../core/device/layout.dart';
import '../../core/widgets/filter_menu.dart';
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
/// can't be deleted), then the others, 20 at a time (the next ones as the page scrolls), sorted by
/// « Trier » at the top right (developer's request, 09/12/2026).
class ProfileListsScreen extends ConsumerStatefulWidget {
  const ProfileListsScreen({super.key, this.username});

  final String? username;

  @override
  ConsumerState<ProfileListsScreen> createState() => _ProfileListsScreenState();
}

class _ProfileListsScreenState extends ConsumerState<ProfileListsScreen> {
  ListSort _sort = ListSort.recent;

  Future<void> _chooseSort() async {
    final sort = await showSortMenu<ListSort>(
      context,
      options: [for (final s in ListSort.values) (s, s.label)],
      selected: _sort,
    );
    if (sort != null && sort != _sort && mounted) setState(() => _sort = sort);
  }

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final mine = widget.username == null;
    final who = _who(ref, widget.username) ?? '';
    final sort = _sort;
    FutureProvider<Paged<SocialList>> page(int page) => sortedListsProvider((mine ? null : who, page, sort));

    return PagedBuilder<SocialList>(
      // A new order: its own pages.
      key: ValueKey(sort),
      page: page,
      builder: (context, pages, nearEnd) => LoadMoreOnScroll(
        // The lists are built at once: the next page when the end of the page comes into view.
        onEnd: pages.complete ? null : () => nearEnd(pages.items.length, pages.items.length),
        child: NetworkPage(
          title: mine ? 'Mes listes' : 'Listes de @$who',
          actions: [
            // « + » to the left of « Trier » (developer's request, 15/12/2026).
            if (mine)
              VxHeaderAction(
                icon: Icons.add_rounded,
                label: 'Nouvelle liste',
                onPressed: () => context.push(newListLocation()),
              ),
            SortAction(current: sort.label, active: sort != ListSort.recent, onPressed: _chooseSort),
          ],
          onRefresh: () async {
            ref.invalidate(sortedListsProvider);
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
              // Big cards one under the other, like the other app's « Listes » (developer's
              // request, 15/12/2026).
              WatchlistCard(username: mine ? null : who),
              for (final list in pages.items) ...[
                SizedBox(height: layout.sectionGap),
                ListCard(list: list),
              ],
              PagedFooter(pages: pages, page: page),
            ],
          ],
        ),
      ),
    );
  }
}
