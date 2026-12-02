import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../core/theme/stitch_mobile_colors.dart';
import '../../../../l10n/app_localizations.dart';

/// Builds plain-text share payload for a coach tool result.
String buildCoachToolShareText({
  required String label,
  required String value,
  String? subtitle,
}) {
  final buffer = StringBuffer()
    ..writeln(label.trim())
    ..writeln(value.trim());
  final sub = subtitle?.trim();
  if (sub != null && sub.isNotEmpty) {
    buffer.writeln(sub);
  }
  return buffer.toString().trimRight();
}

/// Compact share control for [CoachToolResultCard.footer].
class CoachToolShareButton extends StatelessWidget {
  const CoachToolShareButton({
    super.key,
    required this.shareText,
  });

  final String shareText;

  Future<void> _share(BuildContext context) async {
    final box = context.findRenderObject() as RenderBox?;
    final origin = box == null
        ? const Rect.fromLTWH(0, 0, 1, 1)
        : box.localToGlobal(Offset.zero) & box.size;
    await Share.share(
      shareText,
      sharePositionOrigin: origin,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        onPressed: () => _share(context),
        style: TextButton.styleFrom(
          visualDensity: VisualDensity.compact,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          foregroundColor: StitchMobileColors.primary,
        ),
        icon: const Icon(Icons.share_outlined, size: 18),
        label: Text(l10n.coachToolsShareResult),
      ),
    );
  }
}
