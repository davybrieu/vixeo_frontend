import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../core/widgets/common.dart';

/// The filters of « Sorties au cinéma » (developer's request, 07/12/2026: the place, the radius
/// and the day, nothing else).
class CinemaFilters {
  const CinemaFilters({required this.radiusKm, required this.date, this.changePlace = false});

  static const defaultRadiusKm = 20;

  final int radiusKm;
  final DateTime date;

  /// « Modifier le lieu » was pressed: open « Lieu » instead of applying.
  final bool changePlace;

  bool get isDefault => radiusKm == defaultRadiusKm;

  CinemaFilters copyWith({int? radiusKm, DateTime? date, bool? changePlace}) => CinemaFilters(
    radiusKm: radiusKm ?? this.radiusKm,
    date: date ?? this.date,
    changePlace: changePlace ?? this.changePlace,
  );
}

/// The filter panel (a bottom sheet): the place ([placeLabel], « Modifier le lieu »), the radius
/// and the day (today and the 6 days after it). Gives the filters chosen, or null.
Future<CinemaFilters?> showCinemaFilters(
  BuildContext context, {
  required CinemaFilters initial,
  required String placeLabel,
}) => showModalBottomSheet<CinemaFilters>(
  context: context,
  useRootNavigator: true,
  isScrollControlled: true,
  showDragHandle: true,
  backgroundColor: VxColors.surface,
  builder: (_) => _CinemaFiltersSheet(initial: initial, placeLabel: placeLabel),
);

class _CinemaFiltersSheet extends StatefulWidget {
  const _CinemaFiltersSheet({required this.initial, required this.placeLabel});

  final CinemaFilters initial;
  final String placeLabel;

  @override
  State<_CinemaFiltersSheet> createState() => _CinemaFiltersSheetState();
}

class _CinemaFiltersSheetState extends State<_CinemaFiltersSheet> {
  late int _radius = widget.initial.radiusKm;
  late DateTime _date = widget.initial.date;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final selectedDate =
        '${_date.day.toString().padLeft(2, '0')}/${_date.month.toString().padLeft(2, '0')}/${_date.year}';
    final secondary = VxText.body(14, color: VxColors.textSecondary);

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Filtres', style: VxText.title(22)),
            const SizedBox(height: 20),
            Text('Lieu', style: VxText.title(16)),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.location_on_outlined),
              title: Text(widget.placeLabel),
              subtitle: Text('Modifier le lieu', style: VxText.body(13, color: VxColors.accent)),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => Navigator.of(context).pop(widget.initial.copyWith(changePlace: true)),
            ),
            const SizedBox(height: 12),
            Text('Rayon de recherche', style: VxText.title(16)),
            Text('Dans un rayon de $_radius km', style: secondary),
            Slider(
              value: _radius.toDouble(),
              min: 1,
              max: 100,
              divisions: 99,
              label: '$_radius km',
              onChanged: (value) => setState(() => _radius = value.round()),
            ),
            const SizedBox(height: 12),
            Text('Date', style: VxText.title(16)),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.calendar_today_rounded),
              title: Text(selectedDate),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: _date.isBefore(today) ? today : _date,
                  firstDate: today,
                  lastDate: today.add(const Duration(days: 6)),
                  helpText: 'Choisir une date de séance',
                );
                if (picked != null) setState(() => _date = picked);
              },
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  // The same buttons as every other sheet (developer's request, 07/12/2026).
                  child: VxButton(
                    label: 'Réinitialiser',
                    kind: VxButtonKind.outline,
                    expand: true,
                    onPressed: () => setState(() {
                      _radius = CinemaFilters.defaultRadiusKm;
                      _date = today;
                    }),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: VxButton(
                    label: 'Appliquer',
                    expand: true,
                    onPressed: () => Navigator.of(context).pop(CinemaFilters(radiusKm: _radius, date: _date)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
