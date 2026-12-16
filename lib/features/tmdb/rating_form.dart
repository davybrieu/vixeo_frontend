import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../core/theme.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/focusable.dart';
import '../../core/widgets/form_field.dart';
import 'tmdb.dart';

/// The score, the stars (they have the focus) and the optional comment, « Contient des
/// spoilers », then « Enregistrer » and [actions] under it: the form of the page « Noter » / « Mon
/// avis » (review_screen.dart; no dialog, developer's request, 23/11/2026). [scale]: 1 on phones,
/// the TV factor on large screens.
class RatingForm extends StatefulWidget {
  const RatingForm({
    super.key,
    required this.onSave,
    this.current,
    this.actions = const [],
    this.scale = 1,
    this.saving = false,
  });

  final ValueChanged<MyRating> onSave;
  final MyRating? current;
  final List<Widget> actions;
  final double scale;

  /// Saving: « Enregistrer » shows it and waits.
  final bool saving;

  @override
  State<RatingForm> createState() => _RatingFormState();
}

class _RatingFormState extends State<RatingForm> {
  /// Longest comment (the API's limit).
  static const maxComment = 2000;

  late double _value = widget.current?.value ?? 0;
  late final _comment = TextEditingController(text: widget.current?.comment ?? '');
  late bool _spoilers = widget.current?.spoilers ?? false;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  void _save() {
    if (_value == 0 || widget.saving) return;
    final comment = _comment.text.trim();
    widget.onSave(
      MyRating(_value, comment: comment.isEmpty ? null : comment, spoilers: comment.isNotEmpty && _spoilers),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.scale;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          _value == 0 ? '– / 5' : '${formatReviewScore(_value)} / 5',
          textAlign: TextAlign.center,
          style: VxText.title(
            34 * s,
            weight: FontWeight.w800,
            color: _value == 0 ? VxColors.textMuted : VxColors.accent,
          ),
        ),
        SizedBox(height: 10 * s),
        RatingStars(
          value: _value,
          starSize: 30 * s,
          autofocus: true,
          onChanged: (value) => setState(() => _value = value),
          onSubmitted: _save,
        ),
        SizedBox(height: 18 * s),
        VxField(
          label: 'Commentaire (facultatif)',
          child: TextField(
            controller: _comment,
            minLines: 2,
            maxLines: 5,
            maxLength: maxComment,
            textCapitalization: TextCapitalization.sentences,
            style: VxText.body(15 * s),
            decoration: vxFieldDecoration(context, hint: 'Ce que vous en avez pensé…', counter: true),
          ),
        ),
        // The comment reveals the story: the other members see « Contient des spoilers · Afficher ».
        SpoilerSwitch(value: _spoilers, scale: s, onChanged: (value) => setState(() => _spoilers = value)),
        SizedBox(height: 10 * s),
        VxButton(
          label: 'Enregistrer',
          icon: Icons.check_rounded,
          expand: true,
          loading: widget.saving,
          onPressed: _value > 0 ? _save : null,
        ),
        for (final action in widget.actions) ...[SizedBox(height: 10 * s), action],
      ],
    );
  }
}

/// 5 stars, by half stars (developer's request, 01/12/2026: reviews on 5): tap or drag (finger,
/// mouse), ← → (remote, keyboard), digits 1-5. OK / Enter calls [onSubmitted]. Read as a slider
/// by screen readers. The value stays on 10, the API's scale (a half star = 1 point).
class RatingStars extends StatefulWidget {
  const RatingStars({
    super.key,
    required this.value,
    required this.onChanged,
    this.onSubmitted,
    this.starSize = 30,
    this.autofocus = false,
    this.alignment = Alignment.center,
  });

  /// Where the stars sit in their room: centered (a rating page) or at the left (a comment).
  final AlignmentGeometry alignment;

  /// 0 (nothing chosen) or 1 to 10 (an older review: 0.5 to 10), on 10.
  final double value;
  final ValueChanged<double> onChanged;
  final VoidCallback? onSubmitted;
  final double starSize;
  final bool autofocus;

  @override
  State<RatingStars> createState() => _RatingStarsState();
}

class _RatingStarsState extends State<RatingStars> {
  /// The last value sent: several key presses can come before the next frame.
  late double _value = widget.value;

  static final _digits = {
    LogicalKeyboardKey.digit1: 2.0,
    LogicalKeyboardKey.digit2: 4.0,
    LogicalKeyboardKey.digit3: 6.0,
    LogicalKeyboardKey.digit4: 8.0,
    LogicalKeyboardKey.digit5: 10.0,
  };

  late final _arrows = _RatingArrows(onStep: (delta) => _set(_value + delta));

  @override
  void didUpdateWidget(RatingStars oldWidget) {
    super.didUpdateWidget(oldWidget);
    _value = widget.value;
  }

  /// A whole point on 10 (a half star): an older review's half point is rounded at the first move.
  void _set(double value) {
    _value = value.round().clamp(1, 10).toDouble();
    widget.onChanged(_value);
  }

  /// Half stars (points on 10) from the position on the row of stars.
  void _pick(double dx, double width) => _set(((dx / width) * 10).ceil().clamp(1, 10).toDouble());

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    // Narrow dialog (phone): smaller stars, never wider than the room.
    builder: (context, constraints) => _stars(math.min(widget.starSize * 1.6, constraints.maxWidth / 5.4)),
  );

  Widget _stars(double size) {
    final value = widget.value;
    final width = size * 5;
    return Semantics(
      slider: true,
      label: 'Note sur 5',
      value: value == 0 ? 'aucune' : formatReviewScore(value),
      increasedValue: formatReviewScore((value.round() + 1).clamp(1, 10).toDouble()),
      decreasedValue: formatReviewScore((value.round() - 1).clamp(1, 10).toDouble()),
      onIncrease: () => _set(_value + 1),
      onDecrease: () => _set(_value - 1),
      excludeSemantics: true,
      child: Actions(
        // ← → change the rating; ↑ ↓ still move between the dialog's buttons.
        actions: {DirectionalFocusIntent: _arrows},
        child: Focus(
          canRequestFocus: false,
          skipTraversal: true,
          onKeyEvent: (node, event) {
            final digit = _digits[event.logicalKey];
            if (digit == null || event is KeyUpEvent) return KeyEventResult.ignored;
            _set(digit);
            return KeyEventResult.handled;
          },
          child: Align(
            alignment: widget.alignment,
            // At the left: the first star's drawing against the edge (an icon has a margin of
            // 1/12 of its size).
            child: Transform.translate(
              offset: Offset(widget.alignment == AlignmentDirectional.centerStart ? -size / 12 : 0, 0),
              child: VxFocusable(
              autofocus: widget.autofocus,
              borderRadius: size * 0.4,
              focusScale: 1.02,
              onPressed: widget.onSubmitted ?? () {},
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (d) => _pick(d.localPosition.dx, width),
                // Takes the tap: a tap on the stars chooses, it doesn't submit.
                onTapUp: (_) {},
                onHorizontalDragUpdate: (d) => _pick(d.localPosition.dx, width),
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: size * 0.2),
                  child: StarRow(value: value, size: size),
                ),
              ),
            ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 5 stars, filled by half stars up to [value] (on 10, the API's scale: 7 = 3 stars and a half),
/// read only: the rating of a review in « Mes avis », the stars of [RatingStars].
class StarRow extends StatelessWidget {
  const StarRow({super.key, required this.value, required this.size});

  final double value;
  final double size;

  @override
  Widget build(BuildContext context) {
    // An older review's half point on 10 is rounded, as its score (formatReviewScore).
    final value = this.value.roundToDouble();
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 1; i <= 5; i++)
        Icon(
          value >= 2 * i
              ? Icons.star_rounded
              : (value >= 2 * i - 1 ? Icons.star_half_rounded : Icons.star_outline_rounded),
          size: size,
          color: value >= 2 * i - 1 ? VxColors.accent : VxColors.lineStrong,
        ),
      ],
    );
  }
}

class _RatingArrows extends DirectionalFocusOrFirstAction {
  _RatingArrows({required this.onStep});

  final void Function(double delta) onStep;

  @override
  void invoke(DirectionalFocusIntent intent) => switch (intent.direction) {
    TraversalDirection.left => onStep(-1),
    TraversalDirection.right => onStep(1),
    _ => move(intent),
  };
}

/// « Contient des spoilers », under a review or a comment: the whole line is the switch (remote: OK
/// toggles it).
class SpoilerSwitch extends StatelessWidget {
  const SpoilerSwitch({super.key, required this.value, required this.onChanged, this.scale = 1});

  final bool value;
  final ValueChanged<bool> onChanged;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final s = scale;
    return Semantics(
      toggled: value,
      child: VxFocusable(
        borderRadius: 12 * s,
        focusScale: 1.02,
        semanticLabel: 'Contient des spoilers, ${value ? 'activé' : 'désactivé'}',
        onPressed: () => onChanged(!value),
        child: ExcludeSemantics(
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: 4 * s),
            child: Row(
              children: [
                // The line handles taps and the remote: the switch only shows the state.
                IgnorePointer(
                  child: ExcludeFocus(
                    child: Transform.scale(
                      scale: s * 0.85,
                      child: Switch(value: value, onChanged: (_) {}, activeThumbColor: VxColors.accent),
                    ),
                  ),
                ),
                SizedBox(width: 6 * s),
                Expanded(
                  child: Text('Contient des spoilers', style: VxText.body(14 * s, color: VxColors.textSoft)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
