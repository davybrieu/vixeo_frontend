import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_exception.dart';
import '../../core/design.dart';
import '../../core/device/layout.dart';
import '../../core/theme.dart';
import '../../core/widgets/choice.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/focusable.dart';
import '../account/info_page.dart';
import '../account/phone.dart';
import '../profiles/avatars.dart';
import '../profiles/settings_rows.dart';
import 'profile_view.dart' show AccountTile, ProfileHeader;
import 'social_repository.dart';

// « Retrouver mes amis » (developer's request, 01/12/2026; API: vixeo_backend/docs/social.md):
// the account's number verified by SMS, and the members among the contacts of the phone. The
// contacts never leave the phone in clear: only SHA-256 hashes of their addresses (trimmed, lower
// case) and numbers (E.164) are sent, and the API keeps nothing.

/// Whether the app may read the contacts.
enum ContactsAccess {
  granted,
  denied,

  /// « Ne plus demander »: only the system settings can allow it now.
  permanentlyDenied,
}

/// The addresses and numbers of the contacts, as the phone stores them.
typedef ContactIdentifiers = ({List<String> emails, List<String> phones});

/// Reads the contacts of the phone (Android: `app.vixeo/contacts` of `MainActivity.kt`).
abstract interface class ContactsReader {
  /// Asks the permission when needed.
  Future<ContactsAccess> request();

  Future<ContactIdentifiers> read();

  /// The app's page of the system settings.
  Future<void> openSettings();
}

class AndroidContactsReader implements ContactsReader {
  static const _channel = MethodChannel('app.vixeo/contacts');

  @override
  Future<ContactsAccess> request() async => switch (await _channel.invokeMethod<String>('request')) {
    'granted' => ContactsAccess.granted,
    'permanentlyDenied' => ContactsAccess.permanentlyDenied,
    _ => ContactsAccess.denied,
  };

  @override
  Future<ContactIdentifiers> read() async {
    final result = await _channel.invokeMapMethod<String, dynamic>('read') ?? const {};
    List<String> strings(Object? list) => [
      for (final value in list is List ? list : const <Object?>[])
        if (value is String) value,
    ];
    return (emails: strings(result['emails']), phones: strings(result['phones']));
  }

  @override
  Future<void> openSettings() => _channel.invokeMethod<bool>('openSettings');
}

/// Null where the contacts can't be read: TV, Windows, the web (and iOS until its app exists).
final contactsReaderProvider = Provider<ContactsReader?>(
  (ref) => !kIsWeb && defaultTargetPlatform == TargetPlatform.android && !DeviceInfo.isTv ? AndroidContactsReader() : null,
);

/// [raw] in E.164, as the API stores the verified numbers: international as it is (`+`, `00`),
/// national with [callingCode] (its first 0 dropped). Null when it can't be a number.
String? normalizePhone(String raw, {required String callingCode}) {
  var number = raw.replaceAll(RegExp(r'[\s.\-/() ]'), '');
  if (number.startsWith('00')) number = '+${number.substring(2)}';
  if (!number.startsWith('+')) {
    if (!RegExp(r'^\d+$').hasMatch(number)) return null;
    number = '+$callingCode${number.startsWith('0') ? number.substring(1) : number}';
  }
  return RegExp(r'^\+[1-9]\d{7,14}$').hasMatch(number) ? number : null;
}

/// The SHA-256 hashes the API compares (`POST /social/contacts/match`): each address (trimmed,
/// lower case) and each number (E.164) once.
List<String> contactHashes(ContactIdentifiers contacts, {required String callingCode}) {
  final values = <String>{
    for (final email in contacts.emails)
      if (email.contains('@')) email.trim().toLowerCase(),
    for (final phone in contacts.phones) ?normalizePhone(phone, callingCode: callingCode),
  };
  return [for (final value in values) sha256.convert(utf8.encode(value)).toString()];
}

/// The members among the contacts, 1,000 hashes per request; each member once, by name.
Future<List<SocialProfile>> matchContacts(SocialRepository repository, List<String> hashes) async {
  final found = <int, SocialProfile>{};
  for (var start = 0; start < hashes.length; start += 1000) {
    final end = start + 1000 < hashes.length ? start + 1000 : hashes.length;
    for (final profile in await repository.matchContacts(hashes.sublist(start, end))) {
      found[profile.id] = profile;
    }
  }
  return found.values.toList()..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
}

/// Reads the contacts (asks the permission first) and finds the members among them: the access
/// given, and the members when it was granted. « Retrouver mes amis » and the first launch.
Future<(ContactsAccess, List<SocialProfile>?)> findContactFriends(WidgetRef ref, ContactsReader reader) async {
  final access = await reader.request();
  if (access != ContactsAccess.granted) return (access, null);
  final phone = ref.read(phoneProvider).value;
  final callingCode = phone?.country?.callingCode ?? '33';
  final hashes = contactHashes(await reader.read(), callingCode: callingCode);
  final found = hashes.isEmpty ? <SocialProfile>[] : await matchContacts(ref.read(socialRepositoryProvider), hashes);
  return (access, found);
}

/// « Retrouver mes amis » (`/settings/find-friends`): « Votre numéro » (added and verified by
/// SMS), then « Vos contacts » (the members among them, each with « Suivre »).
class FindFriendsScreen extends ConsumerStatefulWidget {
  const FindFriendsScreen({super.key});

  static const location = '/settings/find-friends';

  @override
  ConsumerState<FindFriendsScreen> createState() => _FindFriendsScreenState();
}

class _FindFriendsScreenState extends ConsumerState<FindFriendsScreen> {
  bool _searching = false;
  ContactsAccess? _access;
  List<SocialProfile>? _found;
  String? _error;

  Future<void> _search() async {
    final reader = ref.read(contactsReaderProvider);
    if (reader == null || _searching) return;
    setState(() {
      _searching = true;
      _error = null;
    });
    try {
      final (access, found) = await findContactFriends(ref, reader);
      if (!mounted) return;
      setState(() {
        _access = access;
        if (found != null) _found = found;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } on PlatformException {
      if (mounted) setState(() => _error = 'Impossible de lire vos contacts.');
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _removeNumber() async {
    final ok = await showVxConfirm(
      context,
      title: 'Retirer le numéro ?',
      message: 'Vos amis ne pourront plus vous retrouver grâce à lui.',
      confirm: 'Retirer',
      danger: true,
    );
    if (!ok || !mounted) return;
    try {
      await ref.read(phoneRepositoryProvider).remove();
      ref.invalidate(phoneProvider);
      if (mounted) showVxSnack(context, 'Numéro retiré');
    } on ApiException catch (e) {
      if (mounted) showVxSnack(context, e.message, icon: Icons.error_outline_rounded);
    }
  }

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final reader = ref.watch(contactsReaderProvider);
    final phone = ref.watch(phoneProvider);
    final number = phone.value;
    final found = _found;
    return InfoPage(
      title: 'Retrouver mes amis',
      fallback: '/settings',
      children: [
        SettingsGroup(
          title: 'Votre numéro',
          footer: 'Vérifié par SMS. Vos amis qui l’ont dans leurs contacts peuvent vous retrouver si « Laisser mes '
              'amis me retrouver » est activé.',
          children: [
            if (number == null || !number.verified)
              SettingsTile(
                icon: Icons.phone_iphone_rounded,
                color: SettingsColors.green,
                title: 'Ajouter mon numéro',
                busy: phone.isLoading,
                autofocus: reader == null,
                onPressed: () => context.push(PhoneNumberScreen.location),
              )
            else ...[
              SettingsTile(
                icon: Icons.phone_iphone_rounded,
                color: SettingsColors.green,
                title: number.display ?? number.phone!,
                subtitle: 'Vérifié',
              ),
              SettingsTile(
                icon: Icons.edit_rounded,
                color: SettingsColors.blue,
                title: 'Modifier le numéro',
                onPressed: () => context.push(PhoneNumberScreen.location),
              ),
              SettingsTile(
                icon: Icons.delete_rounded,
                color: SettingsColors.red,
                title: 'Retirer le numéro',
                destructive: true,
                onPressed: _removeNumber,
              ),
            ],
          ],
        ),
        if (reader == null)
          Text(
            'La recherche dans vos contacts se fait depuis l’appli Vixeo de votre téléphone Android.',
            style: VxText.body(layout.size(13, tv: 20), color: VxColors.textMuted, height: 1.35),
          )
        else
          SettingsGroup(
            title: 'Vos contacts',
            footer: 'Vixeo compare les adresses e-mail et les numéros de vos contacts sous forme d’empreintes '
                'chiffrées, sans les garder.',
            // Nothing under it yet: no answer, no refusal, no error.
            last: found == null && _error == null && (_access == null || _access == ContactsAccess.granted),
            children: [
              SettingsTile(
                icon: Icons.contacts_rounded,
                color: SettingsColors.orange,
                title: found == null ? 'Rechercher dans mes contacts' : 'Rechercher à nouveau',
                busy: _searching,
                autofocus: true,
                onPressed: _search,
              ),
            ],
          ),
        if (_access == ContactsAccess.denied || _access == ContactsAccess.permanentlyDenied)
          ContactsAccessDenied(
            permanently: _access == ContactsAccess.permanentlyDenied,
            onAllow: _search,
            onSettings: () => reader?.openSettings(),
          )
        else if (_error != null)
          Text(_error!, style: VxText.body(layout.size(14, tv: 21), color: VxColors.error))
        else if (found != null)
          found.isEmpty
              ? const EmptyState(
                  icon: Icons.group_outlined,
                  title: 'Aucun ami trouvé',
                  message: 'Aucun de vos contacts n’est encore sur Vixeo, ou ils ne souhaitent pas être retrouvés.',
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: EdgeInsets.only(bottom: layout.space(VxSpace.xs)),
                      child: Text(
                        found.length == 1 ? '1 ami sur Vixeo' : '${found.length} amis sur Vixeo',
                        style: VxText.body(layout.size(15, tv: 23), weight: FontWeight.w700),
                      ),
                    ),
                    for (final profile in found)
                      Padding(
                        padding: EdgeInsets.only(bottom: layout.space(VxSpace.xxs)),
                        child: FriendRow(profile: profile),
                      ),
                  ],
                ),
      ],
    );
  }
}

/// The contacts can't be read: ask again, or open the settings after « Ne plus demander ».
class ContactsAccessDenied extends StatelessWidget {
  const ContactsAccessDenied({super.key, required this.permanently, required this.onAllow, required this.onSettings});

  final bool permanently;
  final VoidCallback onAllow;
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) => EmptyState(
    icon: Icons.contacts_outlined,
    title: 'Accès aux contacts refusé',
    message: permanently
        ? 'Autorisez Vixeo à lire vos contacts dans les réglages du téléphone pour retrouver vos amis.'
        : 'Vixeo a besoin de lire vos contacts pour retrouver vos amis.',
    action: VxButton(
      label: permanently ? 'Ouvrir les réglages' : 'Autoriser',
      onPressed: permanently ? onSettings : onAllow,
    ),
  );
}

/// A member found among the contacts: avatar, name, @pseudo (opens its page) and « Suivre ».
class FriendRow extends ConsumerStatefulWidget {
  const FriendRow({super.key, required this.profile});

  final SocialProfile profile;

  @override
  ConsumerState<FriendRow> createState() => _FriendRowState();
}

class _FriendRowState extends ConsumerState<FriendRow> {
  late FollowStatus _status = widget.profile.followStatus;
  bool _busy = false;

  Future<void> _toggle() async {
    if (_busy) return;
    final messenger = ScaffoldMessenger.of(context);
    final profile = widget.profile;
    setState(() => _busy = true);
    try {
      final repository = ref.read(socialRepositoryProvider);
      if (_status == FollowStatus.none) {
        final status = await repository.follow(profile.username);
        if (mounted) setState(() => _status = status);
        if (status == FollowStatus.requested) {
          showVxSnackOn(messenger, 'Demande d’abonnement envoyée à @${profile.username}');
        }
      } else {
        await repository.unfollow(profile.username);
        if (mounted) setState(() => _status = FollowStatus.none);
      }
    } on ApiException catch (e) {
      showVxSnackOn(messenger, e.message, icon: Icons.error_outline_rounded);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final profile = widget.profile;
    final avatar = layout.size(44, tv: 72);
    final name = profile.name.trim().isEmpty ? '@${profile.username}' : profile.name;
    return Row(
      children: [
        Expanded(
          child: VxFocusable(
            borderRadius: layout.size(VxRadius.button, tv: VxRadius.buttonTv),
            semanticLabel: '$name, @${profile.username}',
            onPressed: () => context.push(AccountTile.location(profile.username)),
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: layout.space(VxSpace.xxs)),
              child: Row(
                children: [
                  AvatarTile(
                    avatarId: profile.avatar,
                    photoUrl: profile.photoUrl,
                    initial: ProfileHeader.initialOf(profile.name),
                    size: avatar,
                    radius: avatar / 2,
                  ),
                  SizedBox(width: layout.space(VxSpace.s)),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: VxText.body(layout.size(15, tv: 23), weight: FontWeight.w600, height: 1.3),
                        ),
                        Text(
                          '@${profile.username}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: VxText.body(layout.captionSize, color: VxColors.textSecondary),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        SizedBox(width: layout.space(VxSpace.xs)),
        VxButton(
          label: switch (_status) {
            FollowStatus.none => 'Suivre',
            FollowStatus.requested => 'Demande envoyée',
            FollowStatus.following => 'Abonné',
          },
          kind: _status == FollowStatus.none ? VxButtonKind.primary : VxButtonKind.outline,
          dense: true,
          loading: _busy,
          onPressed: _toggle,
        ),
      ],
    );
  }
}
