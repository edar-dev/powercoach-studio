import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../core/theme/stitch_mobile_colors.dart';
import '../../../../l10n/app_localizations.dart';

/// Builds a relative or absolute shareable coach-tool URL.
///
/// When [origin] is null/empty, returns a path-only URI (preferred for tests
/// and in-app share text). Query entries with empty values are omitted.
String buildCoachToolDeepLink({
  required String path,
  Map<String, String> query = const {},
  String? origin,
}) {
  final cleaned = <String, String>{
    for (final e in query.entries)
      if (e.key.trim().isNotEmpty && e.value.trim().isNotEmpty)
        e.key.trim(): e.value.trim(),
  };
  final relative = Uri(
    path: path,
    queryParameters: cleaned.isEmpty ? null : cleaned,
  );
  final base = origin?.trim();
  if (base == null || base.isEmpty) {
    return relative.toString();
  }
  return Uri.parse(base).resolveUri(relative).toString();
}

/// Builds plain-text share payload for a coach tool result.
///
/// When [deepLink] is set, it is appended as the last line.
String buildCoachToolShareText({
  required String label,
  required String value,
  String? subtitle,
  String? deepLink,
}) {
  final buffer = StringBuffer()
    ..writeln(label.trim())
    ..writeln(value.trim());
  final sub = subtitle?.trim();
  if (sub != null && sub.isNotEmpty) {
    buffer.writeln(sub);
  }
  final link = deepLink?.trim();
  if (link != null && link.isNotEmpty) {
    buffer.writeln(link);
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
