import 'package:flutter/material.dart';

import '../../../../l10n/app_localizations.dart';
import '../../domain/coach_mass_unit.dart';
import 'coach_tool_labeled_dropdown.dart';

/// Shared kg/lb dropdown for coach calculator bodies (session-local).
class CoachToolMassUnitDropdown extends StatelessWidget {
  const CoachToolMassUnitDropdown({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final CoachMassUnit value;
  final ValueChanged<CoachMassUnit> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return CoachToolLabeledDropdown<CoachMassUnit>(
      label: l10n.coachToolsMassUnitLabel,
      value: value,
      items: [
        DropdownMenuItem(
          value: CoachMassUnit.kg,
          child: Text(l10n.coachToolsUnitKg),
        ),
        DropdownMenuItem(
          value: CoachMassUnit.lb,
          child: Text(l10n.coachToolsUnitLb),
        ),
      ],
      onChanged: (next) {
        if (next != null) onChanged(next);
      },
    );
  }
}

/// Unit label string for the active [CoachMassUnit].
String coachMassUnitLabel(AppLocalizations l10n, CoachMassUnit unit) =>
    unit == CoachMassUnit.kg ? l10n.coachToolsUnitKg : l10n.coachToolsUnitLb;
