import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import 'cinemas.dart';

class CinemaFilters {
  const CinemaFilters({required this.radiusKm, required this.date, this.cinemaIds = const {}, this.genre, this.minRating, this.changePlace = false});
  final int radiusKm;
  final DateTime date;
  final Set<String> cinemaIds;
  final String? genre;
  final double? minRating;
  final bool changePlace;

  bool get isDefault => radiusKm == 20 && cinemaIds.isEmpty && genre == null && minRating == null;

  CinemaFilters copyWith({int? radiusKm, DateTime? date, Set<String>? cinemaIds, String? genre, bool clearGenre = false, double? minRating, bool clearRating = false, bool? changePlace}) => CinemaFilters(
    radiusKm: radiusKm ?? this.radiusKm,
    date: date ?? this.date,
    cinemaIds: cinemaIds ?? this.cinemaIds,
    genre: clearGenre ? null : genre ?? this.genre,
    minRating: clearRating ? null : minRating ?? this.minRating,
    changePlace: changePlace ?? this.changePlace,
  );
}

Future<CinemaFilters?> showCinemaFilters(BuildContext context, {
  required CinemaFilters initial,
  required List<NearbyCinema> cinemas,
  required List<String> genres,
}) => showModalBottomSheet<CinemaFilters>(
  context: context,
  useRootNavigator: true,
  isScrollControlled: true,
  showDragHandle: true,
  backgroundColor: VxColors.surface,
  builder: (_) => _CinemaFiltersSheet(initial: initial, cinemas: cinemas, genres: genres),
);

class _CinemaFiltersSheet extends StatefulWidget {
  const _CinemaFiltersSheet({required this.initial, required this.cinemas, required this.genres});
  final CinemaFilters initial;
  final List<NearbyCinema> cinemas;
  final List<String> genres;
  @override
  State<_CinemaFiltersSheet> createState() => _CinemaFiltersSheetState();
}

class _CinemaFiltersSheetState extends State<_CinemaFiltersSheet> {
  late int _radius = widget.initial.radiusKm;
  late DateTime _date = widget.initial.date;
  final Set<String> _cinemaIds = {};
  late String? _genre = widget.initial.genre;
  late double? _minRating = widget.initial.minRating;

  @override
  void initState() {
    super.initState();
    _cinemaIds.addAll(widget.initial.cinemaIds);
  }

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    final selectedDate = '${_date.day.toString().padLeft(2, '0')}/${_date.month.toString().padLeft(2, '0')}/${_date.year}';
    return SafeArea(child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Text('Filtres', style: VxText.title(22)),
        const SizedBox(height: 20),
        Text('Rayon de recherche', style: VxText.title(16)),
        Text('Dans un rayon de $_radius km', style: VxText.body(14, color: VxColors.textSecondary)),
        Slider(value: _radius.toDouble(), min: 1, max: 100, divisions: 99, label: '$_radius km',
          onChanged: (value) => setState(() => _radius = value.round())),
        const SizedBox(height: 12),
        Text('Date', style: VxText.title(16)),
        ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.calendar_today_rounded),
          title: Text(selectedDate), trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () async {
            final picked = await showDatePicker(context: context, initialDate: _date,
              firstDate: DateTime(today.year, today.month, today.day),
              lastDate: DateTime(today.year, today.month, today.day + 6),
              helpText: 'Choisir une date de séance');
            if (picked != null) setState(() => _date = picked);
          }),
        const SizedBox(height: 8),
        Text('Cinémas', style: VxText.title(16)),
        if (widget.cinemas.isEmpty)
          Text('Aucun cinéma disponible pour cette date.', style: VxText.body(14, color: VxColors.textSecondary))
        else ...widget.cinemas.map((cinema) => CheckboxListTile(
          contentPadding: EdgeInsets.zero, dense: true, value: _cinemaIds.contains(cinema.id),
          title: Text(cinema.name),
          onChanged: (checked) => setState(() {
            if (checked == true) { _cinemaIds.add(cinema.id); } else { _cinemaIds.remove(cinema.id); }
          }))),
        const SizedBox(height: 8),
        Text('Genre', style: VxText.title(16)),
        DropdownButtonFormField<String>(
          initialValue: _genre, isExpanded: true,
          decoration: const InputDecoration(labelText: 'Tous les genres'),
          items: [
            const DropdownMenuItem<String>(value: null, child: Text('Tous les genres')),
            for (final genre in widget.genres) DropdownMenuItem<String>(value: genre, child: Text(genre)),
          ],
          onChanged: (value) => setState(() => _genre = value)),
        const SizedBox(height: 16),
        Text('Note minimale', style: VxText.title(16)),
        Text(_minRating == null ? 'Toutes les notes' : '${_minRating!.toStringAsFixed(1).replaceAll('.', ',')} / 10 minimum',
          style: VxText.body(14, color: VxColors.textSecondary)),
        Slider(value: _minRating ?? 0, min: 0, max: 10, divisions: 20,
          label: _minRating == null ? 'Toutes' : _minRating!.toStringAsFixed(1),
          onChanged: (value) => setState(() => _minRating = value == 0 ? null : value)),
        TextButton.icon(
          onPressed: () => Navigator.of(context).pop(widget.initial.copyWith(changePlace: true)),
          icon: const Icon(Icons.location_on_outlined), label: const Text('Modifier le lieu')),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: OutlinedButton(onPressed: () => setState(() {
            _radius = 20; _date = DateTime(today.year, today.month, today.day);
            _cinemaIds.clear(); _genre = null; _minRating = null;
          }), child: const Text('Réinitialiser'))),
          const SizedBox(width: 12),
          Expanded(child: FilledButton(onPressed: () => Navigator.of(context).pop(CinemaFilters(
            radiusKm: _radius, date: _date, cinemaIds: _cinemaIds, genre: _genre, minRating: _minRating,
          )), child: const Text('Appliquer'))),
        ]),
      ]),
    ));
  }
}
