import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/api/api_exception.dart';
import '../../core/design.dart';
import '../../core/device/layout.dart';
import '../../core/theme.dart';
import '../../core/widgets/choice.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/focusable.dart';
import '../../core/widgets/form_field.dart';
import '../auth/session.dart';
import '../catalog/where_to_watch.dart' show CountryFlag;
import 'info_page.dart';

// The account's phone number, verified by SMS (developer's request, 01/12/2026: « retrouver tes
// amis en ajoutant ton numéro avec vérification SMS » ; API: vixeo_backend/docs/social.md). People
// who have it in their contacts find the account (« Laisser mes amis me retrouver »).

/// A country the API sends SMS to.
class PhoneCountry {
  const PhoneCountry({required this.code, required this.name, required this.callingCode});

  factory PhoneCountry.fromJson(Map<String, dynamic> json) => PhoneCountry(
    code: json['code'] as String? ?? '',
    name: json['name'] as String? ?? '',
    callingCode: json['calling_code'] as String? ?? '',
  );

  /// ISO 3166-1 (`FR`).
  final String code;
  final String name;

  /// Without the « + » (`33`).
  final String callingCode;
}

/// `GET /me/phone`: the verified number, and whether one can be verified here.
class PhoneState {
  const PhoneState({this.phone, this.display, this.available = false, this.countries = const []});

  factory PhoneState.fromJson(Map<String, dynamic> json) => PhoneState(
    phone: json['phone'] as String?,
    display: json['display'] as String?,
    available: json['available'] as bool? ?? false,
    countries: [
      for (final country in json['countries'] as List<dynamic>? ?? const [])
        if (country is Map<String, dynamic>) PhoneCountry.fromJson(country),
    ],
  );

  /// E.164 (`+33612345678`), null without a verified number.
  final String? phone;

  /// `+33 6 12 34 56 78`.
  final String? display;

  /// The API can send SMS (otherwise: « pas encore disponible »).
  final bool available;
  final List<PhoneCountry> countries;

  bool get verified => phone != null;

  /// The country of the verified number, else the first one.
  PhoneCountry? get country {
    if (countries.isEmpty) return null;
    final phone = this.phone;
    if (phone != null) {
      for (final country in countries) {
        if (phone.startsWith('+${country.callingCode}')) return country;
      }
    }
    return countries.first;
  }
}

class PhoneRepository {
  PhoneRepository(this._api);

  final ApiClient _api;

  Future<PhoneState> get() async => PhoneState.fromJson(_data(await _api.get('/me/phone')));

  /// Sends a code; the number as the API wrote it (`+33 6 12 34 56 78`).
  Future<String> sendCode(String phone, String? country) async {
    final json = await _api.post('/me/phone', body: {'phone': phone, 'country': country});
    return _data(json)['display'] as String? ?? phone;
  }

  Future<PhoneState> verify(String code) async =>
      PhoneState.fromJson(_data(await _api.post('/me/phone/verify', body: {'code': code})));

  Future<PhoneState> remove() async => PhoneState.fromJson(_data(await _api.delete('/me/phone')));

  static Map<String, dynamic> _data(Map<String, dynamic> json) => json['data'] as Map<String, dynamic>? ?? const {};
}

final phoneRepositoryProvider = Provider<PhoneRepository>((ref) => PhoneRepository(ref.read(apiClientProvider)));

/// The account's number; read again after a change.
final phoneProvider = FutureProvider.autoDispose<PhoneState>((ref) {
  ref.watch(sessionProvider.select((s) => s.user?.id));
  return ref.read(phoneRepositoryProvider).get();
});

/// « Numéro de téléphone » (`/settings/phone`): the number, then the six digits received by SMS.
/// Closes once verified.
class PhoneNumberScreen extends ConsumerStatefulWidget {
  const PhoneNumberScreen({super.key});

  static const location = '/settings/phone';

  @override
  ConsumerState<PhoneNumberScreen> createState() => _PhoneNumberScreenState();
}

class _PhoneNumberScreenState extends ConsumerState<PhoneNumberScreen> {
  final _phone = TextEditingController();
  final _code = TextEditingController();
  PhoneCountry? _country;

  /// The number the code was sent to (`+33 6 12 34 56 78`); null: the number is asked.
  String? _sentTo;
  bool _loading = false;
  ApiException? _error;

  @override
  void dispose() {
    _phone.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final phone = _phone.text.trim();
    if (phone.isEmpty || _loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final sentTo = await ref.read(phoneRepositoryProvider).sendCode(phone, _country?.code);
      if (!mounted) return;
      _code.clear();
      setState(() => _sentTo = sentTo);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _verify() async {
    final code = _code.text.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      setState(() => _error = const ApiException('Saisissez les 6 chiffres reçus par SMS.', fieldErrors: {
        'code': ['Saisissez les 6 chiffres reçus par SMS.'],
      }));
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await ref.read(phoneRepositoryProvider).verify(code);
      if (!mounted) return;
      ref.invalidate(phoneProvider);
      showVxSnack(context, 'Numéro vérifié');
      final router = GoRouter.maybeOf(context);
      if (router != null && router.canPop()) {
        router.pop(true);
      } else {
        context.go('/settings');
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _pickCountry(List<PhoneCountry> countries) async {
    final choice = await showVxChoice<String>(
      context,
      title: 'Pays',
      selected: _country?.code,
      options: [for (final c in countries) (c.code, '${c.name} (+${c.callingCode})')],
    );
    final code = choice?.$1;
    if (code == null || !mounted) return;
    setState(() => _country = countries.firstWhere((c) => c.code == code, orElse: () => countries.first));
  }

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final state = ref.watch(phoneProvider);
    return InfoPage(
      title: 'Numéro de téléphone',
      fallback: '/settings',
      children: [
        state.when(
          loading: () => Padding(
            padding: EdgeInsets.only(top: layout.size(48, tv: 72)),
            child: const Center(child: CircularProgressIndicator()),
          ),
          error: (error, _) => EmptyState(
            icon: Icons.cloud_off_rounded,
            title: 'Numéro indisponible',
            message: error is ApiException ? error.message : 'Impossible de charger votre numéro.',
            action: VxButton(label: 'Réessayer', onPressed: () => ref.invalidate(phoneProvider)),
          ),
          data: (phone) {
            if (!phone.available || phone.countries.isEmpty) {
              return const EmptyState(
                icon: Icons.sms_outlined,
                title: 'Bientôt disponible',
                message: 'La vérification par SMS n’est pas encore disponible.',
              );
            }
            _country ??= phone.country;
            return _sentTo == null ? _numberForm(layout, phone) : _codeForm(layout);
          },
        ),
      ],
    );
  }

  Widget _numberForm(Layout layout, PhoneState phone) {
    final country = _country!;
    final error = _error;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InfoIntro(
          phone.verified
              ? 'Votre numéro actuel est le ${phone.display}. Saisissez le nouveau : Vixeo vous envoie un code par '
                    'SMS pour le vérifier.'
              : 'Saisissez votre numéro de mobile : Vixeo vous envoie un code par SMS pour le vérifier. Vos amis '
                    'qui l’ont dans leurs contacts pourront vous retrouver.',
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            VxFocusable(
              borderRadius: layout.size(VxRadius.button, tv: VxRadius.buttonTv),
              semanticLabel: 'Pays : ${country.name}, +${country.callingCode}. Changer',
              onPressed: phone.countries.length > 1 ? () => _pickCountry(phone.countries) : null,
              child: Container(
                height: layout.size(56, tv: 84),
                padding: EdgeInsets.symmetric(horizontal: layout.size(12, tv: 18)),
                decoration: BoxDecoration(
                  color: VxColors.surfaceHigh,
                  borderRadius: BorderRadius.circular(layout.size(VxRadius.button, tv: VxRadius.buttonTv)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CountryFlag(country.code, width: layout.size(24, tv: 36)),
                    SizedBox(width: layout.size(8, tv: 12)),
                    Text('+${country.callingCode}', style: VxText.body(layout.size(15, tv: 23))),
                    if (phone.countries.length > 1)
                      Icon(Icons.arrow_drop_down_rounded, size: layout.size(22, tv: 32), color: VxColors.textMuted),
                  ],
                ),
              ),
            ),
            SizedBox(width: layout.size(10, tv: 16)),
            Expanded(
              child: VxField(
                label: 'Numéro de mobile',
                child: TextField(
                  controller: _phone,
                  autofocus: !DeviceInfo.isTv,
                  keyboardType: TextInputType.phone,
                  autofillHints: const [AutofillHints.telephoneNumberNational],
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9+ .\-()]'))],
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _send(),
                  style: vxFieldStyle(context),
                  decoration: vxFieldDecoration(
                    context,
                    hint: country.code == 'FR' ? '06 12 34 56 78' : null,
                    error: error?.field('phone'),
                    errorMaxLines: 3,
                  ),
                ),
              ),
            ),
          ],
        ),
        if (error != null && error.fieldErrors.isEmpty) ...[
          SizedBox(height: layout.space(VxSpace.s)),
          Text(error.message, style: VxText.body(layout.size(14, tv: 21), color: VxColors.error)),
        ],
        SizedBox(height: layout.space(VxSpace.l)),
        VxButton(label: 'Recevoir le code', expand: true, loading: _loading, onPressed: _send),
      ],
    );
  }

  Widget _codeForm(Layout layout) {
    final error = _error;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InfoIntro('Un code à 6 chiffres a été envoyé au $_sentTo. Il est valable 10 minutes.'),
        VxField(
          label: 'Code reçu par SMS',
          child: TextField(
            controller: _code,
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            autofillHints: const [AutofillHints.oneTimeCode],
            maxLength: 6,
            textAlign: TextAlign.center,
            style: VxText.title(layout.size(26, tv: 38)).copyWith(letterSpacing: 10),
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _verify(),
            decoration: vxFieldDecoration(
              context,
              error: error?.field('code') ?? error?.field('phone'),
              errorMaxLines: 3,
            ),
          ),
        ),
        if (error != null && error.fieldErrors.isEmpty) ...[
          SizedBox(height: layout.space(VxSpace.s)),
          Text(error.message, style: VxText.body(layout.size(14, tv: 21), color: VxColors.error)),
        ],
        SizedBox(height: layout.space(VxSpace.l)),
        VxButton(label: 'Vérifier', expand: true, loading: _loading, onPressed: _verify),
        SizedBox(height: layout.space(VxSpace.xs)),
        TextButton(onPressed: _loading ? null : _send, child: const Text('Renvoyer le code')),
        TextButton(
          onPressed: _loading
              ? null
              : () => setState(() {
                  _sentTo = null;
                  _error = null;
                }),
          child: const Text('Changer de numéro'),
        ),
      ],
    );
  }
}
