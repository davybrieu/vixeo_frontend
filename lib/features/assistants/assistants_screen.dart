import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/api_exception.dart';
import '../../core/design.dart';
import '../../core/device/layout.dart';
import '../../core/links.dart';
import '../../core/theme.dart';
import '../../core/widgets/choice.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/focusable.dart';
import '../../core/widgets/page_header.dart';
import '../account/info_page.dart';
import '../catalog/models.dart' show formatFrenchDate;
import '../profiles/settings_rows.dart';
import 'assistants.dart';

/// « Assistants IA » (« Paramètres » → « Général », developer's request, 15/12/2026, after
/// Bingers): a large tile and a sentence, « Vos assistants » (one page each), the assistants
/// already connected (to disconnect), questions to ask, and « Connecter un assistant IA » fixed at
/// the bottom.
class AssistantsScreen extends ConsumerWidget {
  const AssistantsScreen({super.key});

  static const location = '/settings/assistants';

  static String locationOf(Assistant assistant) => '$location/${assistant.slug}';

  Future<void> _disconnect(BuildContext context, WidgetRef ref, AssistantConnection connection) async {
    final ok = await showVxConfirm(
      context,
      title: 'Déconnecter « ${connection.name} » ?',
      message: 'Il n’aura plus accès à votre compte Vixeo. Vous pourrez le connecter à nouveau.',
      confirm: 'Déconnecter',
      danger: true,
    );
    if (ok != true || !context.mounted) return;
    try {
      await ref.read(assistantsRepositoryProvider).disconnect(connection.id);
      ref.invalidate(assistantConnectionsProvider);
      if (context.mounted) {
        showVxSnack(context, '« ${connection.name} » a été déconnecté.', icon: Icons.link_off_rounded);
      }
    } on ApiException catch (e) {
      if (context.mounted) showVxSnack(context, e.message, icon: Icons.error_outline_rounded);
    }
  }

  Future<void> _choose(BuildContext context) async {
    final choice = await showVxChoice<Assistant>(
      context,
      title: 'Connecter un assistant IA',
      options: [for (final assistant in Assistant.values) (assistant, assistant.label)],
      selected: null,
    );
    final assistant = choice?.$1;
    if (assistant != null && context.mounted) context.push(locationOf(assistant));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = Layout.of(context);
    final connections = ref.watch(assistantConnectionsProvider).value ?? const [];

    return AssistantPage(
      title: 'Assistants IA',
      bottom: VxButton(
        label: 'Connecter un assistant IA',
        icon: Icons.lock_open_rounded,
        expand: true,
        onPressed: () => _choose(context),
      ),
      children: [
        const AssistantHero(
          tile: AssistantTile.large(icon: Icons.auto_awesome_rounded, gradient: VxColors.accentGradient),
          text:
              'Demandez à votre assistant IA quoi regarder ensuite, et marquez des épisodes comme vus '
              'directement depuis le chat.',
        ),
        SettingsGroup(
          title: 'Vos assistants',
          children: [
            for (final (i, assistant) in Assistant.values.indexed)
              SettingsTile(
                icon: assistant.icon,
                color: assistant.color,
                leading: AssistantLogo(assistant: assistant, radius: 7),
                title: assistant.label,
                autofocus: i == 0,
                onPressed: () => context.push(locationOf(assistant)),
              ),
          ],
        ),
        if (connections.isNotEmpty)
          SettingsGroup(
            title: 'Connectés à votre compte',
            footer: 'Un assistant déconnecté n’a plus accès à votre compte, tout de suite.',
            children: [
              for (final connection in connections)
                SettingsTile(
                  icon: Icons.link_rounded,
                  color: SettingsColors.green,
                  title: connection.name,
                  subtitle: _details(connection),
                  trailing: Text(
                    'Déconnecter',
                    style: VxText.body(layout.size(15, tv: 22), weight: FontWeight.w600, color: VxColors.dangerText),
                  ),
                  semanticLabel: [connection.name, _details(connection), 'Déconnecter'].join('. '),
                  onPressed: () => _disconnect(context, ref, connection),
                ),
            ],
          ),
        const AssistantExamples(),
      ],
    );
  }

  static String _details(AssistantConnection connection) => [
    if (connection.lastUsedAt != null) 'Utilisé le ${formatFrenchDate(connection.lastUsedAt!)}',
    if (connection.connectedAt != null) 'connecté le ${formatFrenchDate(connection.connectedAt!)}',
  ].join(', ');
}

/// One assistant (`/settings/assistants/claude`): its tile, « Connecter Claude », its limits, how
/// to add Vixeo in it (« Comment ça marche », the address to copy first), questions to ask, and,
/// fixed at the bottom, « Ouvrir Claude » (copies the address and opens where its connectors are
/// added; « Copier l’adresse » for « Autre assistant »). No button on a TV (no browser).
class AssistantScreen extends ConsumerWidget {
  const AssistantScreen({super.key, required this.assistant});

  final Assistant assistant;

  Future<void> _open(BuildContext context, WidgetRef ref) async {
    await Clipboard.setData(ClipboardData(text: mcpAddress));
    final url = assistant.url;
    if (url == null) {
      if (context.mounted) showVxSnack(context, 'Adresse copiée', icon: Icons.copy_rounded);
      return;
    }
    final opened = await ref.read(externalLinksProvider).open(Uri.parse(url));
    if (context.mounted) {
      showVxSnack(
        context,
        opened ? 'Adresse copiée : collez-la dans ${assistant.label}.' : 'Adresse copiée',
        icon: Icons.copy_rounded,
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = Layout.of(context);
    final other = assistant == Assistant.other;
    final steps = [
      AssistantStep(number: 1, text: 'Copiez l’adresse de Vixeo :', child: const McpAddressField()),
      for (final (i, text) in assistant.steps.indexed) AssistantStep(number: i + 2, text: text),
    ];

    return AssistantPage(
      title: assistant.label,
      fallback: AssistantsScreen.location,
      bottom: DeviceInfo.isTv
          ? null
          : VxButton(
              label: other ? 'Copier l’adresse' : 'Ouvrir ${assistant.label}',
              icon: other ? Icons.copy_rounded : Icons.open_in_new_rounded,
              expand: true,
              onPressed: () => _open(context, ref),
            ),
      children: [
        AssistantHero(
          tile: other ? null : AssistantLogo(assistant: assistant, large: true),
          title: other ? null : 'Connecter ${assistant.label}',
          text: other
              ? 'Tout assistant ou outil qui peut ajouter un serveur MCP (un connecteur personnalisé) peut utiliser '
                    'Vixeo, comme Perplexity ou une appli de code.'
              : 'Posez des questions sur vos films et séries directement dans le chat.',
        ),
        if (assistant.info != null) ...[
          AssistantInfoCard(text: assistant.info!),
          SizedBox(height: layout.space(VxSpace.l)),
        ],
        if (other)
          AssistantCard(children: steps)
        else
          SettingsGroup(
            title: 'Comment ça marche',
            children: [AssistantCard(plain: true, children: steps)],
          ),
        const AssistantExamples(),
      ],
    );
  }
}

/// A page of « Assistants IA »: the header of every page, the content in the reading column, and
/// [bottom] fixed under it (above the tab bar).
class AssistantPage extends StatelessWidget {
  const AssistantPage({
    super.key,
    required this.title,
    required this.children,
    this.bottom,
    this.fallback = '/settings',
  });

  final String title;
  final List<Widget> children;
  final Widget? bottom;
  final String fallback;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final canPop = GoRouter.maybeOf(context)?.canPop() ?? Navigator.of(context).canPop();
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            VxPageHeader(title: title, back: true, onBack: canPop ? null : () => context.go(fallback)),
            Expanded(child: InfoBody(children: children)),
            if (bottom != null)
              Padding(
                padding: EdgeInsets.fromLTRB(
                  layout.gutter,
                  layout.space(VxSpace.s),
                  layout.gutter,
                  layout.space(VxSpace.m) + MediaQuery.paddingOf(context).bottom,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: layout.size(720, tv: 1200)),
                    child: bottom,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The rounded tile of an assistant: its color (or the jade [gradient]) and its white icon.
class AssistantTile extends StatelessWidget {
  const AssistantTile({super.key, required this.icon, this.color, this.gradient, this.size = 44});

  const AssistantTile.large({super.key, required this.icon, this.color, this.gradient}) : size = 96;

  final IconData icon;
  final Color? color;
  final Gradient? gradient;
  final double size;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final side = layout.size(size, tv: size * 1.6);
    return Container(
      width: side,
      height: side,
      decoration: BoxDecoration(
        color: gradient == null ? color : null,
        gradient: gradient,
        borderRadius: BorderRadius.circular(side * 0.26),
        // A black tile (ChatGPT, Grok) on the dark page: a thin line around it.
        border: color == const Color(0xFF000000) ? Border.all(color: VxColors.line) : null,
      ),
      child: Icon(icon, size: side * 0.5, color: gradient == null ? Colors.white : VxColors.onAccent),
    );
  }
}

/// The official logo of [assistant] when its file was added (`Assistant.logoAsset`), else its
/// generic tile. [large]: the tile at the top of its page.
class AssistantLogo extends StatelessWidget {
  const AssistantLogo({super.key, required this.assistant, this.large = false, this.radius});

  final Assistant assistant;
  final bool large;

  /// Corners of the logo in a row of a group (like the tiles of the settings); default: those of
  /// [AssistantTile].
  final double? radius;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final fallback = large
        ? AssistantTile.large(icon: assistant.icon, color: assistant.color)
        : SettingsIcon(assistant.icon, color: assistant.color);
    final side = large ? layout.size(96, tv: 96 * 1.6) : null;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius == null ? (side ?? 26) * 0.26 : layout.size(radius!, tv: radius! * 1.7)),
      child: Image.asset(
        assistant.logoAsset,
        width: side,
        height: side,
        fit: BoxFit.cover,
        excludeFromSemantics: true,
        errorBuilder: (_, _, _) => fallback,
      ),
    );
  }
}

/// The top of a page: the tile, a title, a sentence, centered.
class AssistantHero extends StatelessWidget {
  const AssistantHero({super.key, this.tile, this.title, required this.text});

  final Widget? tile;
  final String? title;
  final String text;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    return Padding(
      padding: EdgeInsets.only(top: layout.space(VxSpace.m), bottom: layout.space(VxSpace.xl)),
      child: SizedBox(
        width: double.infinity,
        child: Column(
          children: [
            if (tile != null) ...[ExcludeSemantics(child: tile!), SizedBox(height: layout.space(VxSpace.l))],
            if (title != null) ...[
              Text(title!, textAlign: TextAlign.center, style: VxText.title(layout.size(26, tv: 40))),
              SizedBox(height: layout.space(VxSpace.xs)),
            ],
            Padding(
              padding: EdgeInsets.symmetric(horizontal: layout.space(VxSpace.m)),
              child: Text(
                text,
                textAlign: TextAlign.center,
                style: VxText.body(layout.size(16, tv: 24), color: VxColors.textSecondary, height: 1.45),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A block on the grouped background of the settings, its texts at the inset of the groups.
class AssistantCard extends StatelessWidget {
  const AssistantCard({super.key, required this.children, this.plain = false});

  final List<Widget> children;

  /// Already inside a [SettingsGroup]: no background of its own.
  final bool plain;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final inset = layout.size(20, tv: 32);
    final content = Padding(
      padding: EdgeInsets.fromLTRB(inset, inset, inset, inset - layout.space(VxSpace.s)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    );
    if (plain) return content;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: VxColors.grouped,
        borderRadius: BorderRadius.circular(SettingsGroup.radiusOf(layout)),
      ),
      child: content,
    );
  }
}

/// A limit of the assistant: an info icon and a sentence, on the grouped background.
class AssistantInfoCard extends StatelessWidget {
  const AssistantInfoCard({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: VxColors.grouped,
        borderRadius: BorderRadius.circular(SettingsGroup.radiusOf(layout)),
      ),
      child: Padding(
        padding: EdgeInsets.all(layout.size(18, tv: 28)),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.info_outline_rounded, size: layout.size(22, tv: 34), color: VxColors.textSecondary),
            SizedBox(width: layout.space(VxSpace.s)),
            Expanded(
              child: Text(
                text,
                style: VxText.body(layout.size(14, tv: 21), color: VxColors.textSecondary, height: 1.4),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A numbered step: a grey round with its number, the text, and what goes under it ([child]).
class AssistantStep extends StatelessWidget {
  const AssistantStep({super.key, required this.number, required this.text, this.child});

  final int number;
  final String text;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final round = layout.size(32, tv: 50);
    return Padding(
      padding: EdgeInsets.only(bottom: layout.space(VxSpace.l)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: round,
            height: round,
            alignment: Alignment.center,
            decoration: const BoxDecoration(color: VxColors.surfaceHigh, shape: BoxShape.circle),
            child: ExcludeSemantics(
              child: Text(
                '$number',
                style: VxText.title(layout.size(14, tv: 22), color: VxColors.textSecondary),
              ),
            ),
          ),
          SizedBox(width: layout.space(VxSpace.s)),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: EdgeInsets.only(top: layout.size(5, tv: 8)),
                  child: Semantics(
                    label: 'Étape $number : $text',
                    excludeSemantics: true,
                    child: Text(text, style: VxText.body(layout.size(16, tv: 24), height: 1.4)),
                  ),
                ),
                if (child != null) ...[SizedBox(height: layout.space(VxSpace.s)), child!],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The address of the MCP server, in monospace, with a copy button: one press copies it.
class McpAddressField extends StatelessWidget {
  const McpAddressField({super.key});

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final address = mcpAddress;
    return VxFocusable(
      borderRadius: layout.size(14, tv: 22),
      focusScale: 1.02,
      semanticLabel: 'Copier l’adresse : $address',
      onPressed: () async {
        await Clipboard.setData(ClipboardData(text: address));
        if (context.mounted) showVxSnack(context, 'Adresse copiée', icon: Icons.copy_rounded);
      },
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: layout.size(16, tv: 26), vertical: layout.size(14, tv: 22)),
        decoration: BoxDecoration(
          color: VxColors.surfaceHigh,
          borderRadius: BorderRadius.circular(layout.size(14, tv: 22)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                address,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontFamilyFallback: const ['Courier New', 'Courier'],
                  fontSize: VxText.size(layout.size(15, tv: 23)),
                  color: VxColors.text,
                ),
              ),
            ),
            SizedBox(width: layout.space(VxSpace.xs)),
            Icon(Icons.copy_rounded, size: layout.size(22, tv: 34), color: VxColors.textSecondary),
          ],
        ),
      ),
    );
  }
}

/// « Ensuite, demandez par exemple » and three questions between quotes.
class AssistantExamples extends StatelessWidget {
  const AssistantExamples({super.key});

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    return Padding(
      padding: EdgeInsets.only(top: layout.space(VxSpace.s)),
      child: AssistantCard(
        children: [
          Text('Ensuite, demandez par exemple', style: VxText.title(layout.size(17, tv: 26))),
          SizedBox(height: layout.space(VxSpace.s)),
          for (final example in assistantExamples)
            Padding(
              padding: EdgeInsets.only(bottom: layout.space(VxSpace.s)),
              child: Text(
                '« $example »',
                style: VxText.body(layout.size(16, tv: 24), color: VxColors.textSecondary, height: 1.4),
              ),
            ),
        ],
      ),
    );
  }
}
