import 'dart:async';
import 'dart:ui' show PlatformDispatcher;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/countries.dart';
import '../../core/design.dart';
import '../../core/device/layout.dart';
import '../../core/links.dart';
import '../../core/local_store.dart';
import '../../core/theme.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/focusable.dart';
import '../../core/widgets/page_header.dart';
import '../profiles/settings_rows.dart';
import 'catalog_repository.dart';
import 'models.dart';

/// Where a title can be watched in a country, by TMDb (data of JustWatch), from
/// `/catalog/{type}/{id}/watch-providers`.
final watchProvidersProvider = FutureProvider.autoDispose.family<Map<String, dynamic>, (MediaType, int, String)>(
  (ref, key) => ref.read(catalogRepositoryProvider).watchProviders(key.$1, key.$2, country: key.$3),
);

/// « Automatique »: the country of the device (its region settings), else France.
final automaticCountryProvider = Provider<String>((ref) {
  final code = PlatformDispatcher.instance.locale.countryCode?.toUpperCase();
  return code != null && countryNames.containsKey(code) ? code : 'FR';
});

/// The country chosen for « Où regarder » (`WatchCountryScreen`), kept on the device; null:
/// « Automatique ».
final watchCountrySettingProvider = AsyncNotifierProvider<WatchCountrySetting, String?>(WatchCountrySetting.new);

class WatchCountrySetting extends AsyncNotifier<String?> {
  static const key = 'vixeo.watch.country';

  @override
  Future<String?> build() async {
    try {
      final code = await ref.read(localStoreProvider).read(key);
      return code != null && countryNames.containsKey(code) ? code : null;
    } catch (_) {
      return null;
    }
  }

  /// [code]: a country of [countryNames], or null for « Automatique ».
  Future<void> set(String? code) async {
    state = AsyncData(code);
    try {
      await ref.read(localStoreProvider).write(key, code);
    } catch (_) {
      // Not kept: for this launch only.
    }
  }
}

/// The country of « Où regarder » (the title page's row and its page): the one chosen, else the
/// automatic one.
final watchCountryProvider = Provider<String>(
  (ref) => ref.watch(watchCountrySettingProvider).value ?? ref.watch(automaticCountryProvider),
);

/// The flag of a country (4:3, slightly rounded), [width] wide; a plain tile if it is missing.
class CountryFlag extends StatelessWidget {
  const CountryFlag(this.code, {super.key, required this.width});

  final String code;
  final double width;

  @override
  Widget build(BuildContext context) {
    final height = width * 3 / 4;
    return ClipRRect(
      borderRadius: BorderRadius.circular(width * 0.1),
      child: Image.asset(
        flagAsset(code),
        width: width,
        height: height,
        fit: BoxFit.cover,
        excludeFromSemantics: true,
        errorBuilder: (_, _, _) => Container(width: width, height: height, color: VxColors.surfaceHigh),
      ),
    );
  }
}

/// At the top right of « Où regarder »: the flag of the country shown; a press opens the
/// countries (`WatchCountryScreen`).
class WatchCountryButton extends ConsumerWidget {
  const WatchCountryButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = Layout.of(context);
    final country = ref.watch(watchCountryProvider);
    return VxHeaderAction(
      label: 'Pays : ${countryNames[country] ?? country}. Changer de pays',
      onPressed: () => context.push(WatchCountryScreen.location),
      child: CountryFlag(country, width: layout.size(28, tv: 44)),
    );
  }
}

/// « Où regarder » (`/title/:type/:id/where-to-watch`): the platforms of the country of
/// [watchCountryProvider] (its flag at the top right of the page changes it), by kind:
/// subscription, free, with ads, rent, buy; plain rows with a line between them. Nowhere in this
/// country: the other countries where it streams (« Streaming ailleurs », like Bingers, developer's
/// request, 01/12/2026; `elsewhere` of the API), else [EmptyState]. The data come from JustWatch
/// through TMDb, credited at the bottom.
class WhereToWatchSection extends ConsumerWidget {
  const WhereToWatchSection({super.key, required this.type, required this.id});

  final MediaType type;
  final int id;

  static const _kinds = [
    ('flatrate', 'Abonnement'),
    ('free', 'Gratuit'),
    ('ads', 'Avec publicité'),
    ('rent', 'Location'),
    ('buy', 'Achat'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = Layout.of(context);
    final country = ref.watch(watchCountryProvider);
    final key = (type, id, country);
    return switch (ref.watch(watchProvidersProvider(key))) {
      AsyncValue(value: final data?) => _available(context, ref, data),
      AsyncValue(error: _?) => EmptyState(
        icon: Icons.cloud_off_rounded,
        title: 'Indisponible pour le moment',
        message: 'Les plateformes de ce titre ne sont pas accessibles pour le moment.',
        action: VxButton(
          label: 'Réessayer',
          kind: VxButtonKind.secondary,
          onPressed: () => ref.invalidate(watchProvidersProvider(key)),
        ),
      ),
      _ => Padding(
        padding: EdgeInsets.all(layout.space(VxSpace.l)),
        child: const Center(child: CircularProgressIndicator()),
      ),
    };
  }

  Widget _available(BuildContext context, WidgetRef ref, Map<String, dynamic> data) {
    final layout = Layout.of(context);
    final groups = [
      for (final (kind, label) in _kinds)
        if ((data[kind] as List? ?? const []).isNotEmpty)
          (label, (data[kind] as List).whereType<Map<String, dynamic>>().toList()),
    ];
    if (groups.isEmpty) {
      final elsewhere = [
        for (final entry in (data['elsewhere'] as List? ?? const []).whereType<Map<String, dynamic>>())
          if (entry['country'] is String && (entry['providers'] as List? ?? const []).isNotEmpty)
            (
              entry['country'] as String,
              (entry['providers'] as List).whereType<Map<String, dynamic>>().toList(),
            ),
      ];
      if (elsewhere.isNotEmpty) return _elsewhere(context, ref, data['country'] as String?, elsewhere);
      return const EmptyState(
        icon: Icons.tv_off_rounded,
        title: 'Aucune plateforme',
        message: 'Ce titre n’est disponible sur aucune plateforme dans ce pays. Le drapeau en haut à droite '
            'en choisit un autre.',
      );
    }
    final link = data['link'] as String?;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, (label, list)) in groups.indexed) ...[
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : layout.space(VxSpace.l), bottom: layout.space(VxSpace.xs)),
            child: Text(
              label.toUpperCase(),
              style: VxText.body(
                layout.captionSize,
                weight: FontWeight.w600,
                color: VxColors.textSecondary,
              ).copyWith(letterSpacing: 0.6),
            ),
          ),
          for (final (j, provider) in list.indexed) ...[
            if (j > 0) const Divider(height: 1, thickness: 1, color: VxColors.line),
            _ProviderRow(provider: provider),
          ],
        ],
        if (link != null && link.isNotEmpty) ...[
          SizedBox(height: layout.space(VxSpace.m)),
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
}

  /// Nowhere in this country: a sentence, then « Streaming ailleurs », the countries in alphabetical
  /// order (French names), each with its flag and the logos of its platforms; a press shows that
  /// country (it becomes the chosen one, as from its flag).
  Widget _elsewhere(
    BuildContext context,
    WidgetRef ref,
    String? country,
    List<(String, List<Map<String, dynamic>>)> elsewhere,
  ) {
    final layout = Layout.of(context);
    final order = countryNames.keys.toList();
    int rank(String code) {
      final i = order.indexOf(code);
      return i < 0 ? order.length : i;
    }

    final sorted = [...elsewhere]..sort((a, b) => rank(a.$1).compareTo(rank(b.$1)));
    final name = country == null ? null : countryNames[country] ?? country;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          name == null ? 'Aucune plateforme dans ce pays.' : 'Aucune plateforme dans ce pays ($name).',
          style: VxText.body(layout.bodySize, color: VxColors.textSecondary),
        ),
        SizedBox(height: layout.introGap),
        SettingsGroup(
          title: 'Streaming ailleurs',
          last: true,
          children: [
            for (final (code, providers) in sorted)
              _ElsewhereRow(
                code: code,
                providers: providers,
                onPressed: () => ref.read(watchCountrySettingProvider.notifier).set(code),
              ),
          ],
        ),
        SizedBox(height: layout.space(VxSpace.m)),
        Align(
          alignment: Alignment.centerRight,
          child: Text('Données fournies par JustWatch', style: VxText.body(layout.captionSize, color: VxColors.textMuted)),
        ),
      ],
    );
  }
}

/// A country of « Streaming ailleurs »: its flag, its name, the logos of its platforms (three at
/// most, then « +2 »). The flag stands where a setting's icon does, so the line between two rows
/// starts under the name. A press: [onPressed].
class _ElsewhereRow extends StatelessWidget implements SettingsRow {
  const _ElsewhereRow({required this.code, required this.providers, required this.onPressed});

  final String code;
  final List<Map<String, dynamic>> providers;
  final VoidCallback onPressed;

  @override
  IconData? get icon => Icons.flag_rounded;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final inset = SettingsGroup.insetOf(layout);
    final flag = SettingsIcon.sizeOf(layout);
    final name = countryNames[code] ?? code;
    final shown = providers.take(3).toList();
    final names = [
      for (final provider in providers)
        if ((provider['provider_name'] as String? ?? '').isNotEmpty) provider['provider_name'] as String,
    ];
    return VxFocusable(
      borderRadius: SettingsGroup.radiusOf(layout),
      focusScale: 1.02,
      semanticLabel: names.isEmpty ? '$name. Choisir ce pays' : '$name : ${names.join(', ')}. Choisir ce pays',
      onPressed: onPressed,
      child: ExcludeSemantics(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: layout.size(52, tv: 84)),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: inset, vertical: layout.size(8, tv: 14)),
            child: Row(
              children: [
                CountryFlag(code, width: flag),
                SizedBox(width: SettingsIcon.withGapOf(layout) - flag),
                Expanded(
                  child: Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: VxText.body(layout.size(15, tv: 23)),
                  ),
                ),
                SizedBox(width: layout.size(10, tv: 16)),
                for (final (i, provider) in shown.indexed) ...[
                  if (i > 0) SizedBox(width: layout.size(6, tv: 10)),
                  _ProviderLogo(provider: provider, size: layout.size(34, tv: 52)),
                ],
                if (providers.length > shown.length) ...[
                  SizedBox(width: layout.size(6, tv: 10)),
                  Text(
                    '+${providers.length - shown.length}',
                    style: VxText.body(layout.captionSize, color: VxColors.textSecondary),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The logo of a platform, [size] square, slightly rounded; an icon when it has none.
class _ProviderLogo extends StatelessWidget {
  const _ProviderLogo({required this.provider, required this.size});

  final Map<String, dynamic> provider;
  final double size;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(size * 0.22),
    child: SizedBox(
      width: size,
      height: size,
      child: NetImage(
        url: provider['logo_url'] as String?,
        seed: provider['provider_id'] as int? ?? 0,
        fallback: const Icon(Icons.tv_rounded, color: VxColors.textMuted),
      ),
    ),
  );
}

/// A platform: its logo and its name (information only: nothing to open).
class _ProviderRow extends StatelessWidget {
  const _ProviderRow({required this.provider});

  final Map<String, dynamic> provider;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final name = provider['provider_name'] as String? ?? 'Plateforme';
    return Padding(
      padding: EdgeInsets.symmetric(vertical: layout.size(10, tv: 14)),
      child: Row(
        children: [
          _ProviderLogo(provider: provider, size: layout.size(44, tv: 64)),
          SizedBox(width: layout.space(VxSpace.s)),
          Expanded(child: Text(name, style: VxText.body(layout.bodySize, weight: FontWeight.w600))),
        ],
      ),
    );
  }
}

/// « Pays » (`/watch-country`, the flag of « Où regarder »; developer's request, 30/11/2026, like
/// Bingers): a search field, « Automatique (France) » (the device's country), then every country
/// with its flag, in alphabetical order. A press chooses it (kept on the device) and goes back. The
/// list opens on the country chosen.
class WatchCountryScreen extends ConsumerStatefulWidget {
  const WatchCountryScreen({super.key});

  static const location = '/watch-country';

  @override
  ConsumerState<WatchCountryScreen> createState() => _WatchCountryScreenState();
}

class _WatchCountryScreenState extends ConsumerState<WatchCountryScreen> {
  final _search = TextEditingController();
  ScrollController? _scroll;
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    _scroll?.dispose();
    super.dispose();
  }

  static String _fold(String text) => foldCountryName(text.trim());

  void _choose(String? code) {
    unawaited(ref.read(watchCountrySettingProvider.notifier).set(code));
    final router = GoRouter.maybeOf(context);
    if (router != null && router.canPop()) {
      router.pop();
    } else if (router != null) {
      router.go('/home');
    } else {
      Navigator.of(context).maybePop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final chosen = ref.watch(watchCountrySettingProvider).value;
    final automatic = ref.watch(automaticCountryProvider);
    final query = _fold(_query);
    final countries = [
      for (final entry in countryNames.entries)
        if (query.isEmpty || _fold(entry.value).contains(query) || entry.key.toLowerCase() == query) entry.key,
    ];
    final automaticLabel = 'Automatique (${countryNames[automatic] ?? automatic})';
    final withAutomatic = query.isEmpty || _fold(automaticLabel).contains(query);
    final rowHeight = _CountryRow.heightOf(layout);
    // Opens on the country chosen (a few rows above it stay in sight).
    _scroll ??= ScrollController(
      initialScrollOffset: chosen == null
          ? 0
          : ((countryNames.keys.toList().indexOf(chosen) + 1 - 3).clamp(0, countryNames.length) * rowHeight)
                .toDouble(),
    );
    final count = (withAutomatic ? 1 : 0) + countries.length;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            VxPageHeader(
              title: 'Pays',
              back: true,
              search: VxSearchField(
                controller: _search,
                hintText: 'Rechercher un pays',
                fontSize: layout.bodySize,
                onChanged: (value) => setState(() => _query = value),
                onClear: () => setState(() {
                  _search.clear();
                  _query = '';
                }),
              ),
            ),
            Expanded(
              child: count == 0
                  ? const EmptyState(
                      icon: Icons.public_off_rounded,
                      title: 'Aucun pays',
                      message: 'Aucun pays ne porte ce nom.',
                    )
                  : ListView.builder(
                      controller: _scroll,
                      padding: pageContentPadding(context),
                      itemExtent: rowHeight,
                      itemCount: count,
                      itemBuilder: (context, index) {
                        if (withAutomatic && index == 0) {
                          return _CountryRow(
                            label: automaticLabel,
                            selected: chosen == null,
                            onPressed: () => _choose(null),
                          );
                        }
                        final code = countries[index - (withAutomatic ? 1 : 0)];
                        return _CountryRow(
                          code: code,
                          label: countryNames[code] ?? code,
                          selected: chosen == code,
                          onPressed: () => _choose(code),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A country of [WatchCountryScreen]: its flag ([code]; none for « Automatique »), its name, a
/// check when it is the one chosen, a line under it. The one chosen has the focus on arrival.
class _CountryRow extends StatelessWidget {
  const _CountryRow({this.code, required this.label, required this.selected, required this.onPressed});

  final String? code;
  final String label;
  final bool selected;
  final VoidCallback onPressed;

  static double heightOf(Layout layout) => layout.size(56, tv: 84);

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final code = this.code;
    return DecoratedBox(
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: VxColors.line))),
      child: VxFocusable(
        autofocus: selected,
        borderRadius: layout.size(10, tv: 14),
        semanticLabel: selected ? '$label, sélectionné' : label,
        onPressed: onPressed,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: layout.size(4, tv: 8)),
          child: Row(
            children: [
              if (code != null) ...[
                CountryFlag(code, width: layout.size(28, tv: 44)),
                SizedBox(width: layout.space(VxSpace.m)),
              ],
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: VxText.body(
                    layout.bodySize * 1.08,
                    weight: selected ? FontWeight.w600 : FontWeight.w400,
                    color: selected ? VxColors.accent : VxColors.text,
                  ),
                ),
              ),
              if (selected) Icon(Icons.check_rounded, color: VxColors.accent, size: layout.size(22, tv: 34)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Lowercase, without accents nor apostrophes' kind: « Îles Åland » is found with « iles aland »,
/// « Côte d’Ivoire » with « cote d'ivoire ».
String foldCountryName(String text) {
  const from = 'àâäáãåāçéèêëēíìîïīñóòôöõøōúùûüūýÿ’';
  const to = "aaaaaaaceeeeeiiiiinooooooouuuuuyy'";
  final buffer = StringBuffer();
  for (final char in text.toLowerCase().split('')) {
    final i = from.indexOf(char);
    buffer.write(switch (char) {
      'œ' => 'oe',
      'æ' => 'ae',
      'ß' => 'ss',
      _ => i < 0 ? char : to[i],
    });
  }
  return buffer.toString();
}
