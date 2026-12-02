import 'package:flutter/material.dart';

import 'coach_tool_result_surface.dart';

/// List-style dominant result chrome (warm-up sets, plates per side).
class CoachToolResultListCard extends StatelessWidget {
  const CoachToolResultListCard({
    super.key,
    required this.label,
    this.errorText,
    this.hint,
    this.lines,
    this.footer,
  });

  final String label;
  final String? errorText;
  final String? hint;

  /// Content rows shown when there is no error.
  ///
  /// Pass `null` (or omit) when no result is ready yet — the card shows `—`.
  /// Pass an empty list only when you intentionally have a custom empty row
  /// already represented (prefer a single placeholder widget in [lines]).
  final List<Widget>? lines;

  /// Optional trailing block under the lines (e.g. achieved / remainder).
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final hasLines = lines != null && lines!.isNotEmpty;

    late final Widget content;
    if (hasLines) {
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < lines!.length; i++) ...[
            if (i > 0) const SizedBox(height: 10),
            lines![i],
          ],
        ],
      );
    } else {
      content = CoachToolResultSurface.emptyDash(context);
    }

    return CoachToolResultSurface(
      label: label,
      errorText: errorText,
      hint: hint,
      footer: footer,
      content: content,
    );
  }
}
