import 'dart:math' as math;
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/api_exception.dart';
import '../../core/design.dart';
import '../../core/device/layout.dart';
import '../../core/theme.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/focusable.dart';
import '../../core/widgets/menu.dart';
import '../../core/widgets/page_header.dart';
import '../account/info_page.dart';
import '../auth/models.dart';
import '../auth/session.dart';
import '../notifications/inbox.dart' show followRequestsProvider;
import '../social/social_links.dart';
import '../social/profile_view.dart' show ProfileColumn;
import '../social/social_repository.dart' show socialProfileProvider;
import 'avatars.dart';
import 'covers.dart';
import 'profile_image_pickers.dart';
import 'profile_photo.dart';
import 'profiles_screen.dart';
import 'settings_rows.dart';

/// Longest biography, in characters.
const bioMaxLength = 160;

/// Edit the single profile attached to the signed-in account.
class ProfileEditorScreen extends ConsumerStatefulWidget {
  const ProfileEditorScreen({super.key, required this.profileId, this.onboarding = false, this.registrationTicket});

  final int profileId;
  final bool onboarding;
  final String? registrationTicket;

  /// The sign-up's profile page. Its ticket (proof of the address) goes with the route (`extra`),
  /// never in the address: no secret in a URL.
  static const registrationLocation = '/sign-up/profile';

  static String editLocation(int id) => '/profiles/edit/$id';

  @override
  ConsumerState<ProfileEditorScreen> createState() => _ProfileEditorScreenState();
}

class _ProfileEditorScreenState extends ConsumerState<ProfileEditorScreen> {
  final _name = TextEditingController();
  final _username = TextEditingController();

  /// A few words under the name on the profile's page.
  final _bio = TextEditingController();

  /// Its accounts on social networks: a username or an address each; emptied = removed.
  final _links = {for (final network in SocialNetwork.values) network: TextEditingController()};

  /// « Compte privé »: only the followers it accepts see its page.
  bool _private = false;
  String? _avatar;

  /// A photo framed here, sent with « Enregistrer ».
  Uint8List? _newPhoto;

  /// The profile's photo is to be removed (« Retirer la photo », or an avatar chosen).
  bool _removePhoto = false;

  /// Cover of the catalog (`GET /covers`).
  String? _cover;

  /// A cover image framed here, sent with « Enregistrer ».
  Uint8List? _newCover;

  /// The profile's cover image is to be removed (« Retirer l'image », or a cover chosen).
  bool _removeCover = false;
  bool _ready = false;
  bool _saving = false;
  ApiException? _error;

  /// What the menus of the avatar and the cover are placed next to.
  final _avatarKey = GlobalKey();
  final _coverKey = GlobalKey();
  final _random = math.Random();

  @override
  void dispose() {
    _name.dispose();
    _username.dispose();
    _bio.dispose();
    for (final field in _links.values) {
      field.dispose();
    }
    super.dispose();
  }

  /// A profile with a public page: its biography, networks and « Compte privé ».
  bool _hasPage(Profile? profile) => profile != null;

  /// What changed of its page: `bio`, `social_links` (every network: an emptied field removes its
  /// account) and `is_private`.
  Map<String, Object?> _pageFields(Profile profile) {
    if (!_hasPage(profile)) return const {};
    final bio = _bio.text.trim();
    final links = {
      for (final MapEntry(key: network, value: field) in _links.entries)
        network: field.text.trim().isEmpty ? null : field.text.trim(),
    };
    final before = {for (final link in profile.socialLinks) link.network: link.handle};
    final linksChanged = links.entries.any((e) => e.value != before[e.key]);
    return {
      if (bio != (profile.bio ?? '').trim()) 'bio': bio,
      if (linksChanged) 'social_links': {for (final MapEntry(:key, :value) in links.entries) key.key: value},
      if (_private != profile.isPrivate) 'is_private': _private,
    };
  }

  Profile? _profile(List<Profile>? profiles) {
    if (profiles == null) return null;
    for (final profile in profiles) {
      if (profile.id == widget.profileId) return profile;
    }
    return null;
  }

  /// The profile shows a photo: a new one, or its own unless removed.
  bool _hasPhoto(Profile? profile) => _newPhoto != null || (!_removePhoto && profile?.photoUrl != null);

  Future<void> _choosePhoto() async {
    final photo = await chooseProfilePhoto(context);
    if (photo == null || !mounted) return;
    setState(() {
      _newPhoto = photo;
      _removePhoto = false;
    });
  }

  /// Sends the photo framed here, or removes the profile's: the profile as the API returns it, or
  /// null when there is nothing to do.
  Future<Profile?> _savePhoto(int profileId, Profile? before) async {
    final repository = ref.read(authRepositoryProvider);
    final photo = _newPhoto;
    if (photo != null) return repository.uploadProfilePhoto(profileId, photo);
    if (_removePhoto && before?.photoUrl != null) return repository.deleteProfilePhoto(profileId);
    return null;
  }

  /// The profile shows a cover image: a new one, or its own unless removed.
  bool _hasCoverImage(Profile? profile) => _newCover != null || (!_removeCover && profile?.coverUrl != null);

  Future<void> _chooseCover() async {
    final cover = await chooseProfileImage(context, FramingShape.cover);
    if (cover == null || !mounted) return;
    setState(() {
      _newCover = cover;
      _removeCover = false;
    });
  }

  /// Sends the cover image framed here, or removes the profile's: the profile as the API returns
  /// it, or null when there is nothing to do.
  Future<Profile?> _saveCover(int profileId, Profile? before) async {
    final repository = ref.read(authRepositoryProvider);
    final cover = _newCover;
    if (cover != null) return repository.uploadProfileCover(profileId, cover);
    if (_removeCover && before?.coverUrl != null) return repository.deleteProfileCover(profileId);
    return null;
  }

  Future<void> _save(Profile? profile) async {
    if (profile == null) return;
    final name = _name.text.trim();
    if (name.isEmpty || (widget.onboarding && _username.text.trim().isEmpty)) return;
    final username = _username.text.trim().toLowerCase();
    setState(() {
      _saving = true;
      _error = null;
    });
    final repository = ref.read(authRepositoryProvider);
    try {
      if (widget.onboarding && profile.id == 0) {
        final ticket = widget.registrationTicket;
        if (ticket == null || _avatar == null || _cover == null) {
          throw ApiException('Choisissez un avatar et une couverture pour continuer.');
        }
        final created = await repository.completeRegistration(
          registrationTicket: ticket,
          profile: {
            'name': name,
            'username': username,
            'bio': _bio.text.trim(),
            'avatar': _avatar,
            'cover': _cover,
            'social_links': {
              for (final entry in _links.entries)
                entry.key.key: entry.value.text.trim().isEmpty ? null : entry.value.text.trim(),
            },
          },
        );
        await ref.read(sessionProvider.notifier).signInWithToken(created.token, created.user);
        if (!mounted) return;
        context.go('/welcome');
        return;
      }
      final page = _pageFields(profile);
      final fields = <String, Object?>{
        ...page,
        if (name != profile.name) 'name': name,
        if (username.isNotEmpty && username != profile.username) 'username': username,
        if (_avatar != null && _avatar != profile.avatar) 'avatar': _avatar,
        if (_cover != null && _cover != profile.cover) 'cover': _cover,
      };
      if (fields.isNotEmpty) {
        ref.read(sessionProvider.notifier).updateProfile(await repository.updateProfile(profile.id, fields));
        if (page.isNotEmpty) ref.invalidate(socialProfileProvider);
        if (page['is_private'] == false) ref.invalidate(followRequestsProvider);
      }
      final withPhoto = await _savePhoto(profile.id, profile);
      if (withPhoto != null) ref.read(sessionProvider.notifier).updateProfile(withPhoto);
      final withCover = await _saveCover(profile.id, profile);
      if (withCover != null) ref.read(sessionProvider.notifier).updateProfile(withCover);
      if (widget.onboarding) {
        final completed = await repository.updateProfile(profile.id, {
          'registration_completed': true,
          'name': _name.text.trim(),
          'username': _username.text.trim().toLowerCase(),
          'avatar': _avatar,
          'cover': _cover,
        });
        ref.read(sessionProvider.notifier).updateProfile(completed);
      }
      ref.invalidate(profilesProvider);
      if (!mounted) return;
      showVxSnack(context, widget.onboarding ? 'Profil créé' : 'Modifications enregistrées', icon: Icons.check_circle_outline_rounded);
      if (widget.onboarding) {
        context.go('/welcome');
      } else {
        context.pop(true);
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// A press on the avatar: the person's own photo, an avatar of the list (on its page), or no
  /// photo any more. Only the list (sign-up, TV): straight to it.
  Future<void> _editAvatar(Profile profile) async {
    final hasPhoto = _hasPhoto(profile);
    Future<void> fromList() async {
      final id = await pickAvatar(context, selected: hasPhoto ? null : _avatar);
      if (id == null || !mounted) return;
      // An avatar chosen replaces the photo (« pour laisser le choix »).
      setState(() {
        _avatar = id;
        _newPhoto = null;
        _removePhoto = true;
      });
    }

    final canImport = profile.id != 0 && canChooseProfilePhoto;
    if (!canImport && !hasPhoto) return fromList();
    final anchor = _avatarKey.currentContext ?? context;
    await showVxMenu(
      anchor,
      label: 'Photo de profil',
      items: [
        if (canImport)
          vxMenuItem(
            Icons.photo_library_outlined,
            hasPhoto ? 'Choisir une autre photo' : 'Choisir ma propre photo',
            _choosePhoto,
          ),
        vxMenuItem(Icons.grid_view_rounded, 'Choisir dans la liste', fromList),
        if (hasPhoto)
          vxMenuItem(
            Icons.hide_image_outlined,
            'Retirer la photo',
            () => setState(() {
              _newPhoto = null;
              _removePhoto = true;
            }),
            danger: true,
          ),
      ],
    );
  }

  /// A press on the cover: the person's own image, a cover of the list (on its page), or no image
  /// any more. Only the list (sign-up, TV): straight to it.
  Future<void> _editCover(Profile profile) async {
    final hasImage = _hasCoverImage(profile);
    Future<void> fromList() async {
      final id = await pickCover(context, selected: hasImage ? null : _cover);
      if (id == null || !mounted) return;
      // A cover chosen replaces the image.
      setState(() {
        _cover = id;
        _newCover = null;
        _removeCover = true;
      });
    }

    final canImport = profile.id != 0 && canChooseProfilePhoto;
    if (!canImport && !hasImage) return fromList();
    final anchor = _coverKey.currentContext ?? context;
    await showVxMenu(
      anchor,
      label: 'Couverture',
      items: [
        if (canImport)
          vxMenuItem(
            Icons.photo_library_outlined,
            hasImage ? 'Choisir une autre image' : 'Choisir ma propre image',
            _chooseCover,
          ),
        vxMenuItem(Icons.grid_view_rounded, 'Choisir dans la liste', fromList),
        if (hasImage)
          vxMenuItem(
            Icons.hide_image_outlined,
            'Retirer l’image',
            () => setState(() {
              _newCover = null;
              _removeCover = true;
            }),
            danger: true,
          ),
      ],
    );
  }

  /// Sign-up: an avatar and a cover drawn from the lists until the person chooses (the API asks for
  /// both), like an account the API creates.
  void _drawDefaults(List<AvatarLicense>? avatars, List<CoverStyle>? covers) {
    if (_avatar == null && avatars != null) {
      final all = [for (final license in avatars) ...license.avatars];
      if (all.isNotEmpty) _avatar = all[_random.nextInt(all.length)].id;
    }
    if (_cover == null && covers != null) {
      final all = [for (final style in covers) ...style.covers];
      if (all.isNotEmpty) _cover = all[_random.nextInt(all.length)].id;
    }
  }

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final isNewRegistration = widget.onboarding && widget.registrationTicket != null;
    final profiles = isNewRegistration ? const AsyncData<List<Profile>>([]) : ref.watch(profilesProvider);
    final existingProfile = _profile(profiles.value);
    final profile = existingProfile ?? (isNewRegistration ? const Profile(id: 0, name: '') : null);

    // Load an existing profile, or initialise an empty registration form without creating a user.
    if (!_ready) {
      if (existingProfile != null) {
        _name.text = existingProfile.name;
        _username.text = existingProfile.username ?? '';
        _avatar = existingProfile.avatar;
        _cover = existingProfile.cover;
        _bio.text = existingProfile.bio ?? '';
        for (final link in existingProfile.socialLinks) {
          _links[link.network]!.text = link.handle;
        }
        _private = existingProfile.isPrivate;
        _ready = true;
      } else if (isNewRegistration) {
        _ready = true;
      }
    }
    if (isNewRegistration) {
      _drawDefaults(ref.watch(avatarCatalogProvider).value, ref.watch(coverCatalogProvider).value);
    }
    final title = widget.onboarding ? 'Complétez votre profil' : 'Modifier le profil';
    if (profile == null) {
      return InfoPage(
        title: title,
        fallback: '/profile',
        children: [
          if (profiles.isLoading)
            const Center(child: CircularProgressIndicator())
          else
            const InfoIntro('Ce profil n’existe plus.'),
        ],
      );
    }

    final name = _name.text.trim();
    final username = _username.text.trim();
    final error = _error;
    final canSave = name.isNotEmpty && (!widget.onboarding || username.isNotEmpty);
    final canPop = GoRouter.maybeOf(context)?.canPop() ?? Navigator.of(context).canPop();
    final fieldGap = layout.space(VxSpace.l);
    final fieldStyle = VxText.body(layout.size(16, tv: 26));

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            VxPageHeader(
              title: title,
              back: true,
              onBack: canPop ? null : () => context.go('/profile'),
              actions: [
                _SaveAction(
                  label: widget.onboarding ? 'Continuer' : 'Enregistrer',
                  saving: _saving,
                  onPressed: canSave ? () => _save(profile) : null,
                ),
              ],
            ),
            Expanded(
              child: ListView(
                padding: EdgeInsets.only(
                  top: layout.isPhone ? 0 : layout.space(VxSpace.xs),
                  bottom: pageBottomPadding(context),
                ),
                children: [
                  // The cover and the avatar as they will look at the top of the profile page.
                  _EditableTop(
                    coverKey: _coverKey,
                    avatarKey: _avatarKey,
                    cover: _newCover != null
                        ? Image.memory(_newCover!, fit: BoxFit.cover, gaplessPlayback: true)
                        : ProfileCover(coverId: _cover, imageUrl: _removeCover ? null : profile.coverUrl),
                    avatar: (size) => AvatarTile(
                      avatarId: _avatar,
                      photo: _newPhoto,
                      photoUrl: _removePhoto ? null : profile.photoUrl,
                      initial: name.isEmpty ? '?' : name.characters.first.toUpperCase(),
                      size: size,
                      radius: size / 2,
                    ),
                    // TV: the focus starts on the avatar (a text field would open the keyboard).
                    autofocus: layout.isLarge,
                    onCover: _saving ? null : () => _editCover(profile),
                    onAvatar: _saving ? null : () => _editAvatar(profile),
                  ),
                  SizedBox(height: layout.sectionGap),
                  ProfileColumn(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final message in [error?.field('photo'), error?.field('cover')])
                          if (message != null)
                            Padding(
                              padding: EdgeInsets.only(bottom: fieldGap),
                              child: Text(message, style: VxText.body(layout.captionSize, color: VxColors.error)),
                            ),
                        _Field(
                          label: 'Nom affiché',
                          child: TextField(
                            controller: _name,
                            maxLength: 50,
                            textCapitalization: TextCapitalization.words,
                            textInputAction: TextInputAction.next,
                            // The avatar's initial follows the name.
                            onChanged: (_) => setState(() {}),
                            style: fieldStyle,
                            decoration: _fieldDecoration(context, hint: 'Votre nom', error: error?.field('name')),
                          ),
                        ),
                        SizedBox(height: fieldGap),
                        _Field(
                          label: 'Identifiant',
                          child: TextField(
                            controller: _username,
                            maxLength: 30,
                            autocorrect: false,
                            enableSuggestions: false,
                            textInputAction: TextInputAction.next,
                            onChanged: (_) => setState(() {}),
                            style: fieldStyle,
                            decoration: _fieldDecoration(
                              context,
                              hint: 'pseudo',
                              prefix: '@',
                              error: error?.field('username'),
                            ),
                          ),
                        ),
                        SizedBox(height: fieldGap),
                        _Field(
                          label: 'Bio',
                          child: TextField(
                            controller: _bio,
                            maxLength: bioMaxLength,
                            minLines: 2,
                            maxLines: 5,
                            style: fieldStyle,
                            decoration: _fieldDecoration(context, hint: 'Bio', error: error?.field('bio')),
                          ),
                        ),
                        SizedBox(height: fieldGap),
                        _Field(
                          label: 'Réseaux sociaux',
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (final (i, MapEntry(key: network, value: field)) in _links.entries.indexed) ...[
                                if (i > 0) SizedBox(height: layout.size(10, tv: 16)),
                                TextField(
                                  controller: field,
                                  keyboardType: TextInputType.url,
                                  autocorrect: false,
                                  textInputAction: TextInputAction.next,
                                  style: fieldStyle,
                                  decoration: _fieldDecoration(
                                    context,
                                    hint: network.isWebsite ? 'Site web (https://…)' : network.label,
                                    icon: network.icon,
                                    error: error?.field('social_links.${network.key}'),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        // Not on the sign-up: the account doesn't exist yet.
                        if (profile.id != 0) ...[
                          SizedBox(height: layout.sectionGap),
                          SettingsGroup(
                            title: 'Confidentialité',
                            footer:
                                'Seuls les abonnés que vous acceptez voient votre activité, vos listes, vos avis, vos '
                                'J’aime, vos titres vus, vos abonnés et vos abonnements.',
                            last: true,
                            children: [
                              SettingsSwitchTile(
                                icon: Icons.lock_rounded,
                                color: SettingsColors.blue,
                                title: 'Compte privé',
                                value: _private,
                                onChanged: (value) => setState(() => _private = value),
                              ),
                            ],
                          ),
                        ],
                        if (error != null && error.fieldErrors.isEmpty) ...[
                          SizedBox(height: fieldGap),
                          Text(error.message, style: VxText.body(layout.bodySize, color: VxColors.error)),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A filled field without a border (like the video of the developer, 30/11/2026), green when it has
/// the focus, red with an error under it; [prefix]: « @ »; [icon]: the network's.
InputDecoration _fieldDecoration(BuildContext context, {String? hint, String? prefix, FaIconData? icon, String? error}) {
  final layout = Layout.of(context);
  final radius = BorderRadius.circular(layout.size(VxRadius.button, tv: VxRadius.buttonTv));
  OutlineInputBorder border([Color? color]) => OutlineInputBorder(
    borderRadius: radius,
    borderSide: color == null ? BorderSide.none : BorderSide(color: color, width: layout.size(1.5, tv: 2.5)),
  );
  final horizontal = layout.size(16, tv: 24);
  return InputDecoration(
    filled: true,
    fillColor: VxColors.field,
    hintText: hint,
    hintStyle: VxText.body(layout.size(16, tv: 26), color: VxColors.textMuted),
    prefixText: prefix,
    prefixStyle: VxText.body(layout.size(16, tv: 26)),
    prefixIcon: icon == null
        ? null
        : Padding(
            padding: EdgeInsets.only(left: horizontal, right: layout.size(12, tv: 18)),
            child: FaIcon(icon, size: layout.size(18, tv: 28), color: VxColors.textSecondary),
          ),
    prefixIconConstraints: const BoxConstraints(),
    counterText: '',
    errorText: error,
    contentPadding: EdgeInsets.symmetric(horizontal: horizontal, vertical: layout.size(14, tv: 22)),
    border: border(),
    enabledBorder: border(),
    disabledBorder: border(),
    focusedBorder: border(VxColors.accent),
    errorBorder: border(VxColors.error),
    focusedErrorBorder: border(VxColors.error),
  );
}

/// A field's name in small capitals above it (« NOM AFFICHÉ »), then the field.
class _Field extends StatelessWidget {
  const _Field({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          label.toUpperCase(),
          style: VxText.body(layout.size(13, tv: 20), weight: FontWeight.w500, color: VxColors.textSecondary),
        ),
        SizedBox(height: layout.size(8, tv: 12)),
        child,
      ],
    );
  }
}

/// « Enregistrer » at the top right (green; grey while the form can't be sent; a circle while it is).
class _SaveAction extends StatelessWidget {
  const _SaveAction({required this.label, required this.saving, required this.onPressed});

  final String label;
  final bool saving;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final enabled = onPressed != null && !saving;
    return VxFocusable(
      borderRadius: layout.size(10, tv: 16),
      semanticLabel: label,
      onPressed: enabled ? onPressed : null,
      child: Container(
        height: VxBackButton.sizeOf(layout),
        alignment: Alignment.center,
        padding: EdgeInsets.symmetric(horizontal: layout.size(8, tv: 14)),
        child: saving
            ? SizedBox.square(
                dimension: layout.size(20, tv: 32),
                child: const CircularProgressIndicator(strokeWidth: 2.5),
              )
            : Text(
                label,
                style: VxText.body(
                  layout.size(16, tv: 26),
                  weight: FontWeight.w700,
                  color: enabled ? VxColors.accent : VxColors.textMuted,
                ),
              ),
      ),
    );
  }
}

/// The top of the page, like the top of the profile page: the cover (across the screen on a phone,
/// in the column with rounded corners elsewhere) with a camera in its middle, and the avatar half
/// over its bottom with a camera over it. A press on either offers to change it ([onCover],
/// [onAvatar]); [coverKey] and [avatarKey] place the menu next to what was pressed.
class _EditableTop extends StatelessWidget {
  const _EditableTop({
    required this.coverKey,
    required this.avatarKey,
    required this.cover,
    required this.avatar,
    required this.onCover,
    required this.onAvatar,
    this.autofocus = false,
  });

  final GlobalKey coverKey;
  final GlobalKey avatarKey;
  final Widget cover;
  final Widget Function(double size) avatar;
  final VoidCallback? onCover;
  final VoidCallback? onAvatar;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final size = layout.size(96, tv: 170);
    final ring = layout.size(4, tv: 6);
    final veil = Colors.black.withValues(alpha: 0.35);
    final camera = Colors.white.withValues(alpha: 0.9);
    return LayoutBuilder(
      builder: (context, constraints) {
        final phone = layout.isPhone;
        final gutter = layout.gutter;
        // The column of the profile page (ProfileColumn): the page's margins, 900 wide at most.
        final column = math.min(constraints.maxWidth - 2 * gutter, layout.size(900, tv: 1500));
        final width = phone ? constraints.maxWidth : column;
        final height = math.min(width / coverAspectRatio * 2, layout.size(400, tv: 680));
        final radius = phone ? 0.0 : layout.size(VxRadius.card, tv: VxRadius.cardTv);
        return SizedBox(
          height: height + size / 2 + ring,
          child: Stack(
            children: [
              Positioned(
                left: phone ? 0 : gutter,
                top: 0,
                width: width,
                height: height,
                child: VxFocusable(
                  borderRadius: radius,
                  focusScale: 1,
                  semanticLabel: 'Changer la couverture',
                  onPressed: onCover,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(radius),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        cover,
                        ColoredBox(color: veil),
                        Center(
                          child: Icon(
                            Icons.add_a_photo_outlined,
                            key: coverKey,
                            size: layout.size(30, tv: 48),
                            color: camera,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              // Half over the bottom of the cover, in a ring of the page's color.
              Positioned(
                left: gutter - ring,
                top: height - size / 2 - ring,
                child: Container(
                  key: avatarKey,
                  padding: EdgeInsets.all(ring),
                  decoration: const BoxDecoration(color: VxColors.background, shape: BoxShape.circle),
                  child: VxFocusable(
                    autofocus: autofocus,
                    borderRadius: size / 2,
                    semanticLabel: 'Changer la photo de profil',
                    onPressed: onAvatar,
                    child: SizedBox.square(
                      dimension: size,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          avatar(size),
                          DecoratedBox(decoration: BoxDecoration(color: veil, shape: BoxShape.circle)),
                          Center(
                            child: Icon(Icons.photo_camera_outlined, size: size * 0.3, color: camera),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
