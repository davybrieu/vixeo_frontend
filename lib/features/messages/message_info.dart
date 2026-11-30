import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/device/layout.dart';
import '../../core/theme.dart';
import '../../core/widgets/common.dart';
import 'messages.dart';
import 'widgets.dart';

/// « Infos » of a message of mine (long press in a conversation, vixeo_backend/docs/messagerie.md):
/// when it was sent, then when it was delivered to the other member and when they read it; in a
/// group, the members by state (« Lu par », « Distribué à », « Pas encore distribué »), each with
/// its time. Read again when the conversation changes (a member reads it while it is open). A sheet
/// on a phone, a window with « Fermer » elsewhere.
Future<void> showMessageInfo(
  BuildContext context, {
  required int conversation,
  required ChatMessage message,
  required bool group,
}) {
  final layout = Layout.of(context);
  final content = MessageInfoView(conversation: conversation, message: message, group: group);
  if (layout.isPhone) {
    return showModalBottomSheet<void>(
      // Above the phone's tab bar, drawn over the pages' navigator (AppShell).
      useRootNavigator: true,
      context: context,
      backgroundColor: VxColors.surface,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.8),
        child: content,
      ),
    );
  }
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => Dialog(
      backgroundColor: VxColors.surface,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: layout.isLarge ? layout.tv(620) : 480,
          maxHeight: MediaQuery.sizeOf(dialogContext).height * 0.85,
        ),
        child: content,
      ),
    ),
  );
}

/// What [showMessageInfo] shows.
class MessageInfoView extends ConsumerWidget {
  const MessageInfoView({super.key, required this.conversation, required this.message, required this.group});

  final int conversation;
  final ChatMessage message;

  /// A group: every member's state; else the other member's « Distribué » and « Lu ».
  final bool group;

  /// What the message is: its text, else « Photo » / « Vidéo », else the title it shares.
  static String preview(ChatMessage message) {
    final body = message.body.trim();
    if (body.isNotEmpty) return body;
    if (message.attachments.firstOrNull case final attachment?) return attachment.isImage ? 'Photo' : 'Vidéo';
    return message.shared?.title ?? '';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = Layout.of(context);
    final phone = layout.isPhone;
    final s = layout.isLarge ? layout.tv(1) * 1.6 : 1.0;
    final key = (conversation, message.id);
    final info = ref.watch(messageInfoProvider(key));
    final now = DateTime.now();
    String? timeOf(DateTime? at) => at == null ? null : receiptTime(at, now);
    final sentAt = info.value?.sentAt ?? message.createdAt;
    final preview = MessageInfoView.preview(message);

    final List<Widget> receipts;
    if (info.value case final value?) {
      if (group) {
        final read = [for (final receipt in value.recipients) if (receipt.readAt != null) receipt];
        final delivered = [
          for (final receipt in value.recipients)
            if (receipt.readAt == null && receipt.deliveredAt != null) receipt,
        ];
        final waiting = [
          for (final receipt in value.recipients)
            if (receipt.readAt == null && receipt.deliveredAt == null) receipt,
        ];
        receipts = [
          for (final (title, members, time) in <(String, List<MessageReceipt>, String? Function(MessageReceipt))>[
            ('Lu par', read, (receipt) => timeOf(receipt.readAt)),
            ('Distribué à', delivered, (receipt) => timeOf(receipt.deliveredAt)),
            ('Pas encore distribué', waiting, (_) => null),
          ])
            if (members.isNotEmpty) ...[
              SizedBox(height: 16 * s),
              _SectionTitle(title, scale: s),
              for (final receipt in members) _MemberLine(member: receipt.member, time: time(receipt), scale: s),
            ],
        ];
      } else {
        final receipt = value.recipients.firstOrNull;
        receipts = [
          _InfoLine(
            icon: Icons.done_all_rounded,
            label: 'Distribué',
            value: timeOf(receipt?.deliveredAt),
            scale: s,
          ),
          _InfoLine(
            icon: Icons.done_all_rounded,
            color: VxColors.accent,
            label: 'Lu',
            value: timeOf(receipt?.readAt),
            scale: s,
          ),
        ];
      }
    } else if (info.hasError) {
      receipts = [
        SizedBox(height: 12 * s),
        Text(
          'Impossible de savoir quand ce message a été distribué et lu.',
          style: VxText.body(13 * s, color: VxColors.textSecondary),
        ),
        SizedBox(height: 12 * s),
        VxButton(
          label: 'Réessayer',
          kind: VxButtonKind.secondary,
          dense: true,
          onPressed: () => ref.invalidate(messageInfoProvider(key)),
        ),
      ];
    } else {
      receipts = [
        Padding(
          padding: EdgeInsets.symmetric(vertical: 16 * s),
          child: Center(
            child: SizedBox.square(dimension: 24 * s, child: const CircularProgressIndicator(strokeWidth: 2.4)),
          ),
        ),
      ];
    }

    return ListView(
      shrinkWrap: true,
      padding: EdgeInsets.fromLTRB(24 * s, phone ? 0 : 24 * s, 24 * s, 24 * s),
      children: [
        Text('Infos du message', style: VxText.title(20 * s)),
        if (preview.isNotEmpty) ...[
          SizedBox(height: 12 * s),
          // As in the conversation: my bubble, on the right.
          Align(
            alignment: Alignment.centerRight,
            child: Container(
              padding: EdgeInsets.symmetric(horizontal: 12 * s, vertical: 8 * s),
              decoration: BoxDecoration(
                color: VxColors.accent.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(16 * s),
              ),
              child: Text(preview, maxLines: 4, overflow: TextOverflow.ellipsis, style: VxText.body(14 * s)),
            ),
          ),
        ],
        SizedBox(height: 12 * s),
        _InfoLine(icon: Icons.done_rounded, label: 'Envoyé', value: timeOf(sentAt), scale: s),
        ...receipts,
        if (!phone) ...[
          SizedBox(height: 20 * s),
          VxButton(label: 'Fermer', autofocus: true, expand: true, onPressed: () => Navigator.of(context).pop()),
        ],
      ],
    );
  }
}

/// « Envoyé », « Distribué », « Lu »: its icon, its name and its time on the right, « Pas encore »
/// without one. Read « Lu : Aujourd’hui à 14:05 ».
class _InfoLine extends StatelessWidget {
  const _InfoLine({
    required this.icon,
    required this.label,
    required this.value,
    required this.scale,
    this.color = VxColors.textSecondary,
  });

  final IconData icon;
  final String label;
  final String? value;
  final double scale;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final s = scale;
    final value = this.value;
    return MergeSemantics(
      child: Semantics(
        label: '$label : ${value ?? 'pas encore'}',
        excludeSemantics: true,
        child: Container(
          padding: EdgeInsets.symmetric(vertical: 10 * s),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: VxColors.line)),
          ),
          child: Row(
            children: [
              Icon(icon, size: 18 * s, color: color),
              SizedBox(width: 10 * s),
              Text(label, style: VxText.body(14 * s, weight: FontWeight.w600)),
              SizedBox(width: 12 * s),
              Expanded(
                child: Text(
                  value ?? 'Pas encore',
                  textAlign: TextAlign.right,
                  style: VxText.body(14 * s, color: value == null ? VxColors.textMuted : VxColors.textSecondary),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// « LU PAR », « DISTRIBUÉ À »… above the members of a group.
class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title, {required this.scale});

  final String title;
  final double scale;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: 4 * scale),
    child: Semantics(
      header: true,
      label: title,
      excludeSemantics: true,
      child: Text(
        title.toUpperCase(),
        style: VxText.body(
          12 * scale,
          weight: FontWeight.w600,
          color: VxColors.textMuted,
        ).copyWith(letterSpacing: 0.6),
      ),
    ),
  );
}

/// A member of a group: avatar, name and, under it, when it was read or delivered.
class _MemberLine extends StatelessWidget {
  const _MemberLine({required this.member, required this.time, required this.scale});

  final ChatMember member;
  final String? time;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final s = scale;
    final time = this.time;
    return MergeSemantics(
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: 6 * s),
        child: Row(
          children: [
            ChatAvatar(member: member, size: 36 * s),
            SizedBox(width: 12 * s),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    member.displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: VxText.body(14 * s, weight: FontWeight.w600),
                  ),
                  if (time != null) Text(time, style: VxText.body(13 * s, color: VxColors.textSecondary)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
