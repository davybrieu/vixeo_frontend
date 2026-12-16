import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:material_ui/material_ui.dart';

import '../design.dart';
import '../device/layout.dart';
import '../theme.dart';

/// A form field of the app, like those of « Modifier le profil » (developer's request, 16/12/2026:
/// the only kind of text field): its name in small capitals **above** it ([label]), then the field
/// ([child], a `TextField` decorated by [vxFieldDecoration]). Never a name inside the field's border
/// (`labelText`).
///
/// In Vue terms: a `<label>` over an `<input>`, both in one component.
class VxField extends StatelessWidget {
  const VxField({super.key, required this.label, required this.child});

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

/// The text a [VxField] holds, at the field's size.
TextStyle vxFieldStyle(BuildContext context) => VxText.body(Layout.of(context).size(16, tv: 26));

/// The look of every text field: filled (`VxColors.field`), no border, rounded like a button, a jade
/// outline while it has the focus, red with an error. [hint] = an example of what to type; [prefix]
/// = text before the value (« @ »); [icon] = a Font Awesome icon on the left (a social network);
/// [counter] = « 42/160 » under a field with a limit; [error] = the API's message under the field.
InputDecoration vxFieldDecoration(
  BuildContext context, {
  String? hint,
  String? prefix,
  FaIconData? icon,
  String? error,
  bool counter = false,
  int? errorMaxLines,
}) {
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
    counterText: counter ? null : '',
    errorText: error,
    errorMaxLines: errorMaxLines,
    contentPadding: EdgeInsets.symmetric(horizontal: horizontal, vertical: layout.size(14, tv: 22)),
    border: border(),
    enabledBorder: border(),
    disabledBorder: border(),
    focusedBorder: border(VxColors.accent),
    errorBorder: border(VxColors.error),
    focusedErrorBorder: border(VxColors.error),
  );
}
