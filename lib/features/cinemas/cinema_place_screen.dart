import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/design.dart';
import '../../core/device/layout.dart';
import '../../core/theme.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/focusable.dart';
import '../../core/widgets/page_header.dart';
import 'cinemas.dart';
import 'cinemas_screen.dart' show CinemasScreen;

/// « Lieu » (`/releases/place`): where « Sorties » looks for cinemas. « Ma position » (the
/// device's exact position, by default), or a town, an address, a postcode found by the API (the
/// Géoplateforme of the IGN). A press chooses and goes back; the choice is kept on the device.
class CinemaPlaceScreen extends ConsumerStatefulWidget {
  const CinemaPlaceScreen({super.key});

  static const location = '/releases/place';

  /// Letters before a search is sent.
  static const minLength = 3;

  @override
  ConsumerState<CinemaPlaceScreen> createState() => _CinemaPlaceScreenState();
}

class _CinemaPlaceScreenState extends ConsumerState<CinemaPlaceScreen> {
  final _search = TextEditingController();
  Timer? _debounce;

  /// The text searched: [_search] once the typing pauses (one request, not one per letter).
  String _query = '';

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _changed(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (mounted) setState(() => _query = value.trim());
    });
    // Too short: nothing to wait for.
    if (value.trim().length < CinemaPlaceScreen.minLength) setState(() => _query = '');
  }

  void _choose(CinemaPlace? place) {
    unawaited(ref.read(cinemaPlaceSettingProvider.notifier).set(place));
    final router = GoRouter.maybeOf(context);
    if (router != null && router.canPop()) {
      router.pop();
    } else if (router != null) {
      // Opened on its own (a reload on the web): « Sorties ».
      router.go(CinemasScreen.location);
    } else {
      Navigator.of(context).maybePop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final chosen = ref.watch(cinemaPlaceSettingProvider).value;
    final query = _query.length >= CinemaPlaceScreen.minLength ? _query : '';
    final results = query.isEmpty ? null : ref.watch(cinemaPlacesProvider(query));

    final rows = <Widget>[
      _PlaceRow(
        icon: Icons.my_location_rounded,
        label: 'Ma position',
        detail: 'La position exacte de l’appareil',
        selected: chosen == null,
        onPressed: () => _choose(null),
      ),
    ];
    Widget? below;
    switch (results) {
      case null:
        if (chosen != null) {
          rows.add(
            _PlaceRow(
              icon: Icons.location_on_outlined,
              label: chosen.label,
              detail: chosen.detail,
              selected: true,
              onPressed: () => _choose(chosen),
            ),
          );
        }
      case AsyncValue(value: final places?):
        if (places.isEmpty) {
          below = const EmptyState(
            icon: Icons.location_off_rounded,
            title: 'Aucun lieu',
            message: 'Aucune ville ni adresse de France ne correspond à cette recherche.',
          );
        }
        for (final place in places) {
          rows.add(
            _PlaceRow(
              icon: Icons.location_on_outlined,
              label: place.label,
              detail: place.detail,
              selected: place == chosen,
              onPressed: () => _choose(place),
            ),
          );
        }
      case AsyncValue(:final error?):
        below = ErrorPanel(error: error, onRetry: () => ref.invalidate(cinemaPlacesProvider(query)));
      default:
        below = Padding(
          padding: EdgeInsets.all(layout.space(VxSpace.l)),
          child: const Center(child: CircularProgressIndicator()),
        );
    }

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            VxPageHeader(
              title: 'Lieu',
              back: true,
              search: VxSearchField(
                controller: _search,
                hintText: 'Ville, adresse ou code postal',
                fontSize: layout.bodySize,
                onChanged: _changed,
                onSubmitted: (value) {
                  _debounce?.cancel();
                  setState(() => _query = value.trim());
                },
                onClear: () {
                  _debounce?.cancel();
                  setState(() {
                    _search.clear();
                    _query = '';
                  });
                },
              ),
            ),
            Expanded(
              child: ListView(
                padding: pageContentPadding(context),
                children: [...rows, ?below],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A place: its icon, its name, a detail (« 75011 · Paris, Île-de-France »), a check when it is
/// the one chosen, a line under it. The one chosen has the focus on arrival.
class _PlaceRow extends StatelessWidget {
  const _PlaceRow({
    required this.icon,
    required this.label,
    this.detail,
    required this.selected,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final String? detail;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final detail = this.detail;
    final color = selected ? VxColors.accent : VxColors.text;
    return DecoratedBox(
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: VxColors.line))),
      child: VxFocusable(
        autofocus: selected,
        borderRadius: layout.size(10, tv: 14),
        semanticLabel: [label, ?detail, if (selected) 'sélectionné'].join(', '),
        onPressed: onPressed,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: layout.size(60, tv: 90)),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: layout.size(4, tv: 8), vertical: layout.size(8, tv: 12)),
            child: Row(
              children: [
                Icon(icon, color: selected ? VxColors.accent : VxColors.textSecondary, size: layout.size(22, tv: 34)),
                SizedBox(width: layout.space(VxSpace.m)),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: VxText.body(
                          layout.bodySize * 1.08,
                          weight: selected ? FontWeight.w600 : FontWeight.w400,
                          color: color,
                        ),
                      ),
                      if (detail != null && detail.isNotEmpty)
                        Text(
                          detail,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: VxText.body(layout.captionSize, color: VxColors.textSecondary),
                        ),
                    ],
                  ),
                ),
                if (selected) Icon(Icons.check_rounded, color: VxColors.accent, size: layout.size(22, tv: 34)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
