import 'package:material_ui/material_ui.dart';

import '../place.dart';
import '../theme.dart';

/// Nerede çalıştın? Okul / Ev / Dershane / Kurs / Kütüphane.
class PlaceChips extends StatelessWidget {
  const PlaceChips({super.key, required this.value, required this.onChanged});
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final x in places)
          ChoiceChip(
            label: Text('${x.icon} ${x.label}'),
            selected: value == x.key,
            onSelected: (_) => onChanged(value == x.key ? '' : x.key),
            selectedColor: p.accent.withValues(alpha: 0.22),
            labelStyle: TextStyle(fontWeight: value == x.key ? FontWeight.w800 : FontWeight.w600, fontSize: 13),
          ),
      ],
    );
  }
}
