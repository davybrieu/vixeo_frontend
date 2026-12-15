import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api/api_exception.dart';
import '../../core/design.dart';
import '../../core/device/layout.dart';
import '../../core/theme.dart';
import '../../core/widgets/common.dart';
import 'assistants.dart';
import 'assistants_screen.dart';

/// The answer to an assistant's request.
final assistantRequestProvider = FutureProvider.autoDispose.family<AssistantRequest, String>(
  (ref, request) => ref.read(assistantsRepositoryProvider).lookup(request),
);

/// « Autoriser l’accès » (`/assistants/authorize?request=…`, API: vixeo_backend/docs/assistants-ia.md):
/// the browser of an AI assistant (Claude, ChatGPT, Le Chat…) comes here, through the API, to
/// connect the member's account. Signed in (else after signing in), the member sees the assistant's
/// name and what it may do, then « Autoriser » or « Refuser »; the browser then goes back to the
/// assistant (in this tab on the web).
class AssistantAuthorizeScreen extends ConsumerStatefulWidget {
  const AssistantAuthorizeScreen({super.key, required this.request});

  static const location = '/assistants/authorize';

  final String request;

  @override
  ConsumerState<AssistantAuthorizeScreen> createState() => _AssistantAuthorizeScreenState();
}

class _AssistantAuthorizeScreenState extends ConsumerState<AssistantAuthorizeScreen> {
  /// null: not answered; true / false: allowed / refused, the browser was sent back.
  bool? _answered;
  bool _sending = false;

  Future<void> _answer({required bool allow}) async {
    if (_sending) return;
    setState(() => _sending = true);
    try {
      final url = await ref.read(assistantsRepositoryProvider).answer(widget.request, allow: allow);
      if (!mounted) return;
      setState(() => _answered = allow);
      ref.invalidate(assistantConnectionsProvider);
      // Back to the assistant: in this tab on the web, else the browser of the device.
      try {
        await launchUrl(
          Uri.parse(url),
          mode: kIsWeb ? LaunchMode.platformDefault : LaunchMode.externalApplication,
          webOnlyWindowName: kIsWeb ? '_self' : null,
        );
      } catch (_) {
        // Nothing could open it: the page says to go back to the assistant.
      }
    } on ApiException catch (e) {
      if (mounted) showVxSnack(context, e.message, icon: Icons.error_outline_rounded);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final request = ref.watch(assistantRequestProvider(widget.request));

    final Widget body = switch (request) {
      _ when widget.request.isEmpty => const _Expired(),
      AsyncError(:final error) when error is ApiException && error.status == 410 => const _Expired(),
      AsyncError(:final error) => ErrorPanel(
        error: error,
        onRetry: () => ref.invalidate(assistantRequestProvider(widget.request)),
      ),
      AsyncData(:final value) when _answered != null => EmptyState(
        icon: _answered! ? Icons.check_circle_rounded : Icons.block_rounded,
        title: _answered! ? '${value.clientName} est connecté' : 'Accès refusé',
        message: 'Vous pouvez revenir à ${value.clientName}.',
      ),
      AsyncData(:final value) => _Request(
        request: value,
        sending: _sending,
        onAllow: () => _answer(allow: true),
        onDeny: () => _answer(allow: false),
      ),
      _ => const Center(child: CircularProgressIndicator()),
    };

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: layout.size(520, tv: 900)),
            child: Padding(padding: EdgeInsets.symmetric(horizontal: layout.gutter), child: body),
          ),
        ),
      ),
    );
  }
}

class _Expired extends StatelessWidget {
  const _Expired();

  @override
  Widget build(BuildContext context) => const EmptyState(
    icon: Icons.timer_off_rounded,
    title: 'Demande expirée',
    message: 'Recommencez la connexion depuis votre assistant IA.',
  );
}

/// What the assistant asks: its name, where it goes back, what it may do, and the two buttons.
class _Request extends StatelessWidget {
  const _Request({required this.request, required this.sending, required this.onAllow, required this.onDeny});

  final AssistantRequest request;
  final bool sending;
  final VoidCallback onAllow;
  final VoidCallback onDeny;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final name = request.clientName;
    return ListView(
      padding: EdgeInsets.symmetric(vertical: layout.space(VxSpace.xl)),
      children: [
        AssistantHero(
          tile: const AssistantTile.large(icon: Icons.auto_awesome_rounded, gradient: VxColors.accentGradient),
          title: 'Connecter $name à Vixeo ?',
          text: request.redirectHost == null
              ? '$name pourra utiliser votre compte Vixeo.'
              : '$name (${request.redirectHost}) pourra utiliser votre compte Vixeo.',
        ),
        AssistantCard(
          children: [
            Text('Il pourra', style: VxText.title(layout.size(17, tv: 26))),
            SizedBox(height: layout.space(VxSpace.s)),
            const _Permission(
              icon: Icons.visibility_rounded,
              text: 'Lire vos titres vus, « À voir », vos J’aime et vos notes',
            ),
            const _Permission(
              icon: Icons.people_rounded,
              text: 'Voir le profil des autres membres, comme vous le voyez dans l’appli',
            ),
            const _Permission(
              icon: Icons.check_circle_rounded,
              text: 'Marquer des titres comme vus, les ajouter à « À voir » ou les aimer',
            ),
          ],
        ),
        Padding(
          padding: EdgeInsets.symmetric(vertical: layout.space(VxSpace.m)),
          child: Text(
            'Vous pourrez le déconnecter à tout moment dans Paramètres › Assistants IA.',
            textAlign: TextAlign.center,
            style: VxText.body(layout.size(13, tv: 20), color: VxColors.textMuted, height: 1.4),
          ),
        ),
        VxButton(label: 'Autoriser', expand: true, autofocus: true, loading: sending, onPressed: onAllow),
        SizedBox(height: layout.space(VxSpace.s)),
        VxButton(label: 'Refuser', kind: VxButtonKind.outline, expand: true, onPressed: sending ? null : onDeny),
      ],
    );
  }
}

class _Permission extends StatelessWidget {
  const _Permission({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: layout.space(VxSpace.s)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: layout.size(20, tv: 30), color: VxColors.accent),
          SizedBox(width: layout.space(VxSpace.s)),
          Expanded(
            child: Text(text, style: VxText.body(layout.size(15, tv: 22), color: VxColors.textSoft, height: 1.4)),
          ),
        ],
      ),
    );
  }
}
