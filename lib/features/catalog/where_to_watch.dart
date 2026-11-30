import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design.dart';
import '../../core/device/layout.dart';
import '../../core/links.dart';
import '../../core/theme.dart';
import '../../core/widgets/choice.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/focusable.dart';
import '../search/filter_bar.dart' show FilterChipButton;
import 'catalog_repository.dart';
import 'models.dart';

/// Where a title can be watched in a country, by TMDb (data of JustWatch), from
/// `/catalog/{type}/{id}/watch-providers`.
final watchProvidersProvider = FutureProvider.autoDispose.family<Map<String, dynamic>, (MediaType, int, String)>(
  (ref, key) => ref.read(catalogRepositoryProvider).watchProviders(key.$1, key.$2, country: key.$3),
);

/// « Où regarder » (`/title/:type/:id/where-to-watch`): the platforms of a country (« France » by
/// default, « Pays » changes it), by kind: subscription, free, with ads, rent, buy. The data come
/// from JustWatch through TMDb, credited at the bottom.
class WhereToWatchSection extends ConsumerStatefulWidget {
  const WhereToWatchSection({super.key, required this.type, required this.id});

  final MediaType type;
  final int id;

  @override
  ConsumerState<WhereToWatchSection> createState() => _WhereToWatchSectionState();
}

class _WhereToWatchSectionState extends ConsumerState<WhereToWatchSection> {
  static const _countries = <String, String>{
    'FR': 'France',
    'BE': 'Belgique',
    'CH': 'Suisse',
    'CA': 'Canada',
    'GB': 'Royaume-Uni',
    'US': 'États-Unis',
    'ES': 'Espagne',
    'DE': 'Allemagne',
    'IT': 'Italie',
  };

  static const _kinds = [
    ('flatrate', 'Abonnement'),
    ('free', 'Gratuit'),
    ('ads', 'Avec publicité'),
    ('rent', 'Location'),
    ('buy', 'Achat'),
  ];

  String _country = 'FR';

  Future<void> _pickCountry() async {
    final choice = await showVxChoice<String>(
      context,
      title: 'Pays',
      selected: _country,
      options: [for (final entry in _countries.entries) (entry.key, entry.value)],
    );
    final country = choice?.$1;
    if (country != null && mounted) setState(() => _country = country);
  }

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final key = (widget.type, widget.id, _country);
    final providers = ref.watch(watchProvidersProvider(key));

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: layout.gutter),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text('Où regarder', style: VxText.title(layout.sectionTitleSize))),
              FilterChipButton(
                label: _countries[_country] ?? _country,
                semanticLabel: 'Pays : ${_countries[_country] ?? _country}',
                dropdown: true,
                onPressed: _pickCountry,
              ),
            ],
          ),
          SizedBox(height: layout.titleGap),
          switch (providers) {
            AsyncValue(value: final data?) => _available(context, data),
            AsyncValue(error: _?) => _message(context, 'Les disponibilités ne sont pas accessibles pour le moment.'),
            _ => Padding(
              padding: EdgeInsets.all(layout.space(VxSpace.l)),
              child: const Center(child: CircularProgressIndicator()),
            ),
          },
        ],
      ),
    );
  }

  Widget _available(BuildContext context, Map<String, dynamic> data) {
    final layout = Layout.of(context);
    final groups = [
      for (final (kind, label) in _kinds)
        if ((data[kind] as List? ?? const []).isNotEmpty)
          (label, (data[kind] as List).whereType<Map<String, dynamic>>().toList()),
    ];
    if (groups.isEmpty) return _message(context, 'Aucune disponibilité référencée pour ce titre dans ce pays.');
    final link = data['link'] as String?;
    final radius = layout.size(VxRadius.card, tv: VxRadius.cardTv);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (label, list) in groups) ...[
          Padding(
            padding: EdgeInsets.only(top: layout.space(VxSpace.s), bottom: layout.space(VxSpace.xs)),
            child: Text(
              label.toUpperCase(),
              style: VxText.body(layout.captionSize, weight: FontWeight.w600, color: VxColors.textSecondary),
            ),
          ),
          Container(
            decoration: BoxDecoration(
              color: VxColors.surface,
              borderRadius: BorderRadius.circular(radius),
              border: Border.all(color: VxColors.surfaceHigh),
            ),
            child: Column(children: [for (final provider in list) _ProviderRow(provider: provider)]),
          ),
        ],
        if (link != null && link.isNotEmpty) ...[
          SizedBox(height: layout.space(VxSpace.s)),
          Align(
            alignment: Alignment.centerRight,
            child: DeviceInfo.isTv
                ? Text('Données fournies par JustWatch', style: VxText.body(layout.captionSize, color: VxColors.textMuted))
                : VxFocusable(
                    borderRadius: 8,
                    semanticLabel: 'Données fournies par JustWatch, ouvrir la page',
                    onPressed: () => ref.read(externalLinksProvider).open(Uri.parse(link)),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                      child: Text(
                        'Données fournies par JustWatch',
                        style: VxText.body(layout.captionSize, color: VxColors.textMuted),
                      ),
                    ),
                  ),
          ),
        ],
      ],
    );
  }

  Widget _message(BuildContext context, String message) {
    final layout = Layout.of(context);
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(layout.size(18, tv: 28)),
      decoration: BoxDecoration(
        color: VxColors.surface,
        borderRadius: BorderRadius.circular(layout.size(VxRadius.card, tv: VxRadius.cardTv)),
        border: Border.all(color: VxColors.surfaceHigh),
      ),
      child: Text(message, style: VxText.body(layout.bodySize, color: VxColors.textSecondary)),
    );
  }
}

/// A platform: its logo and its name (information only: nothing to open).
class _ProviderRow extends StatelessWidget {
  const _ProviderRow({required this.provider});

  final Map<String, dynamic> provider;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final logo = provider['logo_url'] as String?;
    final name = provider['provider_name'] as String? ?? 'Plateforme';
    final size = layout.size(46, tv: 64);
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: layout.size(16, tv: 24), vertical: layout.size(10, tv: 14)),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(layout.size(10, tv: 14)),
            child: SizedBox(
              width: size,
              height: size,
              child: NetImage(
                url: logo,
                seed: provider['provider_id'] as int? ?? 0,
                fallback: const Icon(Icons.tv_rounded, color: VxColors.textMuted),
              ),
            ),
          ),
          SizedBox(width: layout.space(VxSpace.s)),
          Expanded(child: Text(name, style: VxText.body(layout.bodySize, weight: FontWeight.w600))),
        ],
      ),
    );
  }
}
