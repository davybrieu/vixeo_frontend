import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_exception.dart';
import '../../core/design.dart';
import '../../core/device/layout.dart';
import '../../core/theme.dart';
import '../../core/widgets/card.dart';
import '../../core/widgets/common.dart';
import '../auth/session.dart';
import '../library/library.dart';
import '../profiles/settings_rows.dart';
import 'imports.dart';
import 'info_page.dart';

/// « Importer mes données » (`/settings/import`, « Paramètres » → « Compte »; developer's request,
/// 07/12/2026, like Bingers): the apps Vixeo imports from, each opening how to export from it and
/// the button to send the file; then the latest imports.
class ImportScreen extends ConsumerWidget {
  const ImportScreen({super.key});

  static const location = '/settings/import';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final latest = ref.watch(importsProvider).value ?? const <ProfileImport>[];
    return InfoPage(
      title: 'Importer mes données',
      fallback: '/settings',
      children: [
        const InfoIntro(
          'Retrouvez dans Vixeo vos films et séries vus, vos notes et vos listes d’une autre appli. Choisissez '
          'l’appli : Vixeo explique comment exporter vos données, puis importe le fichier tout seul.',
        ),
        SettingsGroup(
          title: 'Depuis',
          footer: 'Rien de ce qui est importé n’apparaît dans le fil d’actualité de vos abonnés.',
          last: latest.isEmpty,
          children: [
            for (final (i, source) in ImportSource.values.indexed)
              SettingsTile(
                icon: source == ImportSource.other ? Icons.description_outlined : Icons.download_for_offline_outlined,
                color: _colors[i % _colors.length],
                title: source.label,
                subtitle: source.summary,
                autofocus: i == 0,
                onPressed: () => context.push(ImportSourceScreen.location(source)),
              ),
          ],
        ),
        if (latest.isNotEmpty)
          SettingsGroup(
            title: 'Derniers imports',
            last: true,
            children: [
              for (final item in latest.take(5))
                SettingsTile(
                  icon: item.isFailed ? Icons.error_outline_rounded : Icons.history_rounded,
                  color: item.isFailed ? SettingsColors.red : SettingsColors.gray,
                  title: item.source.label,
                  subtitle: item.isDone ? importSummary(item) : (item.error ?? item.fileName),
                  value: item.statusLabel,
                ),
            ],
          ),
      ],
    );
  }

  static const _colors = [
    SettingsColors.green,
    SettingsColors.red,
    SettingsColors.orange,
    SettingsColors.blue,
    SettingsColors.purple,
    SettingsColors.teal,
    SettingsColors.indigo,
    SettingsColors.gray,
  ];
}

/// What an import brought, in one line: « 312 titres retrouvés · 1 204 épisodes · 87 notes ».
String importSummary(ProfileImport item) {
  String plural(int n, String one, String many) => '$n ${n > 1 ? many : one}';
  return [
    plural(item.count('found'), 'titre retrouvé', 'titres retrouvés'),
    if (item.count('episodes') > 0) plural(item.count('episodes'), 'épisode', 'épisodes'),
    if (item.count('ratings') > 0) plural(item.count('ratings'), 'note', 'notes'),
    if (item.count('not_found') > 0) plural(item.count('not_found'), 'introuvable', 'introuvables'),
  ].join(' · ');
}

/// One app of « Importer mes données » (`/settings/import/:source`): how to export the data from it,
/// step by step, then « Choisir le fichier » (ZIP, CSV or JSON, 100 Mo au plus) and where the import
/// stands (read again every 3 s until it ends). Not on a TV (no file to pick): a sentence.
class ImportSourceScreen extends ConsumerStatefulWidget {
  const ImportSourceScreen({super.key, required this.source});

  final ImportSource source;

  static String location(ImportSource source) => '/settings/import/${source.slug}';

  /// The API's limit.
  static const maxBytes = 100 * 1024 * 1024;

  @override
  ConsumerState<ImportSourceScreen> createState() => _ImportSourceScreenState();
}

class _ImportSourceScreenState extends ConsumerState<ImportSourceScreen> {
  ProfileImport? _import;
  bool _sending = false;
  Timer? _poll;

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _pick() async {
    if (_sending) return;
    try {
      final file = await FilePicker.pickFile(type: FileType.any);
      if (file == null || !mounted) return;
      final name = file.name;
      final extension = name.contains('.') ? name.split('.').last.toLowerCase() : '';
      if (!const {'zip', 'csv', 'tsv', 'json', 'txt'}.contains(extension)) {
        showVxSnack(context, 'Choisissez un fichier ZIP, CSV ou JSON.', icon: Icons.error_outline_rounded);
        return;
      }
      final length = file.lengthSync() ?? await file.length() ?? 0;
      if (!mounted) return;
      if (length <= 0 || length > ImportSourceScreen.maxBytes) {
        showVxSnack(
          context,
          length <= 0 ? 'Ce fichier ne peut pas être lu.' : 'Ce fichier est trop lourd (100 Mo au plus).',
          icon: Icons.error_outline_rounded,
        );
        return;
      }
      setState(() => _sending = true);
      final item = await ref
          .read(importRepositoryProvider)
          .upload(source: widget.source, stream: file.readAsByteStream, length: length, filename: name);
      if (!mounted) return;
      setState(() => _import = item);
      _follow();
    } on ApiException catch (error) {
      if (mounted) showVxSnack(context, error.message, icon: Icons.error_outline_rounded);
    } catch (_) {
      if (mounted) showVxSnack(context, 'Le fichier n’a pas pu être envoyé.', icon: Icons.error_outline_rounded);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  /// Reads the import again every 3 s until it ends; then the library and the reviews are read again.
  void _follow() {
    _poll?.cancel();
    _poll = Timer.periodic(const Duration(seconds: 3), (_) async {
      final current = _import;
      if (current == null) return;
      try {
        final next = await ref.read(importRepositoryProvider).get(current.id);
        if (!mounted) return;
        setState(() => _import = next);
        if (next.isFinished) {
          _poll?.cancel();
          ref.invalidate(importsProvider);
          if (next.isDone) await ref.read(libraryProvider.notifier).refresh();
        }
      } catch (_) {
        // Tried again 3 s later.
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final source = widget.source;
    final item = _import;
    return InfoPage(
      title: source.label,
      fallback: ImportScreen.location,
      children: [
        InfoIntro('Vixeo lira : ${source.summary.toLowerCase()}.'),
        InfoSection(
          title: source == ImportSource.other ? 'Votre fichier' : 'Exporter depuis ${source.label}',
          children: [
            for (final (i, step) in source.steps.indexed) ImportStep(number: i + 1, text: step),
          ],
        ),
        if (DeviceInfo.isTv)
          const InfoText('Importez vos données depuis l’appli Vixeo de votre téléphone ou de votre ordinateur.')
        else if (item == null)
          VxButton(
            label: 'Choisir le fichier',
            icon: Icons.upload_file_rounded,
            expand: true,
            autofocus: true,
            loading: _sending,
            onPressed: _pick,
          )
        else ...[
          ImportStatusCard(item: item),
          if (item.isFinished) ...[
            SizedBox(height: layout.space(VxSpace.m)),
            VxButton(
              label: 'Importer un autre fichier',
              kind: VxButtonKind.secondary,
              expand: true,
              loading: _sending,
              onPressed: _pick,
            ),
          ],
        ],
      ],
    );
  }
}

/// A numbered step of an export tutorial.
class ImportStep extends StatelessWidget {
  const ImportStep({super.key, required this.number, required this.text});

  final int number;
  final String text;

  @override
  Widget build(BuildContext context) {
    final s = uiScale(context);
    return Semantics(
      label: 'Étape $number : $text',
      excludeSemantics: true,
      child: Padding(
        padding: EdgeInsets.only(bottom: 12 * s),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 26 * s,
              height: 26 * s,
              alignment: Alignment.center,
              decoration: const BoxDecoration(color: VxColors.accent, shape: BoxShape.circle),
              child: Text('$number', style: VxText.title(13 * s, color: VxColors.onAccent)),
            ),
            SizedBox(width: 12 * s),
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(top: 3 * s),
                child: Text(text, style: VxText.body(15 * s)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Where an import stands: waiting or running (a circle), done (what it brought) or failed (why).
class ImportStatusCard extends StatelessWidget {
  const ImportStatusCard({super.key, required this.item});

  final ProfileImport item;

  @override
  Widget build(BuildContext context) {
    final s = uiScale(context);
    final (IconData icon, Color color, String title, String text) = switch (item) {
      ProfileImport(isDone: true) => (
        Icons.check_circle_rounded,
        VxColors.accent,
        'Import terminé',
        importSummary(item),
      ),
      ProfileImport(isFailed: true) => (
        Icons.error_outline_rounded,
        VxColors.dangerText,
        'L’import a échoué',
        item.error ?? 'Le fichier n’a pas pu être lu.',
      ),
      _ => (
        Icons.hourglass_top_rounded,
        VxColors.textSecondary,
        item.status == 'running' ? 'Import en cours…' : 'Fichier reçu',
        'Vixeo retrouve chaque titre : cela peut prendre quelques minutes. Vous pouvez quitter cette page.',
      ),
    };
    return Semantics(
      liveRegion: true,
      child: VxCard(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (item.isFinished)
              Icon(icon, color: color, size: 26 * s)
            else
              SizedBox(width: 26 * s, height: 26 * s, child: const CircularProgressIndicator(strokeWidth: 2.5)),
            SizedBox(width: 14 * s),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: VxText.title(16 * s)),
                  SizedBox(height: 4 * s),
                  Text(text, style: VxText.body(14 * s, color: VxColors.textSecondary)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// « Exporter mes données » (`/settings/export`, « Paramètres » → « Compte »; developer's request,
/// 07/12/2026): what the file holds, then « Recevoir mes données » (sent by e-mail, `POST /me/export`).
class ExportScreen extends ConsumerStatefulWidget {
  const ExportScreen({super.key});

  static const location = '/settings/export';

  @override
  ConsumerState<ExportScreen> createState() => _ExportScreenState();
}

class _ExportScreenState extends ConsumerState<ExportScreen> {
  bool _exporting = false;

  Future<void> _export() async {
    setState(() => _exporting = true);
    try {
      final message = await ref.read(authRepositoryProvider).exportData();
      if (mounted) showVxSnack(context, message, icon: Icons.mark_email_read_outlined);
    } on ApiException catch (e) {
      if (mounted) showVxSnack(context, e.message, icon: Icons.error_outline_rounded);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    return InfoPage(
      title: 'Exporter mes données',
      fallback: '/settings',
      children: [
        const InfoIntro(
          'Recevez par e-mail un fichier avec tout ce que Vixeo garde sur votre compte, pour le conserver ou '
          'l’importer ailleurs.',
        ),
        const InfoSection(
          title: 'Ce que contient le fichier',
          children: [
            InfoBullet('Votre profil, vos réglages et vos appareils connectés'),
            InfoBullet('Vos titres vus, vos épisodes vus et votre progression'),
            InfoBullet('« À voir », vos listes et vos J’aime'),
            InfoBullet('Vos avis, vos notes et vos commentaires'),
          ],
        ),
        SizedBox(height: layout.space(VxSpace.s)),
        VxButton(
          label: 'Recevoir mes données',
          icon: Icons.download_rounded,
          expand: true,
          autofocus: true,
          loading: _exporting,
          onPressed: _export,
        ),
      ],
    );
  }
}
