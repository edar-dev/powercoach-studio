/// Meet-day rack / grip / equipment setup card (device-local prefs).
library;

/// Soft rack-height bounds (cm). Null height is allowed (unset).
const double kMinMeetSetupHeightCm = 0;
const double kMaxMeetSetupHeightCm = 300;

/// Soft max length for free-text grip / notes fields (UI).
const int kMaxMeetSetupTextLength = 200;

/// Persisted meet setup card.
class MeetSetupCard {
  const MeetSetupCard({
    this.squatRackHeightCm,
    this.benchRackHeightCm,
    this.squatGrip = '',
    this.benchGrip = '',
    this.equipmentNotes = '',
  });

  factory MeetSetupCard.empty() => const MeetSetupCard();

  final double? squatRackHeightCm;
  final double? benchRackHeightCm;
  final String squatGrip;
  final String benchGrip;
  final String equipmentNotes;

  bool get isEmpty =>
      squatRackHeightCm == null &&
      benchRackHeightCm == null &&
      squatGrip.trim().isEmpty &&
      benchGrip.trim().isEmpty &&
      equipmentNotes.trim().isEmpty;

  MeetSetupCard copyWith({
    double? squatRackHeightCm,
    double? benchRackHeightCm,
    String? squatGrip,
    String? benchGrip,
    String? equipmentNotes,
    bool clearSquatRackHeightCm = false,
    bool clearBenchRackHeightCm = false,
  }) {
    return MeetSetupCard(
      squatRackHeightCm: clearSquatRackHeightCm
          ? null
          : (squatRackHeightCm ?? this.squatRackHeightCm),
      benchRackHeightCm: clearBenchRackHeightCm
          ? null
          : (benchRackHeightCm ?? this.benchRackHeightCm),
      squatGrip: squatGrip ?? this.squatGrip,
      benchGrip: benchGrip ?? this.benchGrip,
      equipmentNotes: equipmentNotes ?? this.equipmentNotes,
    );
  }

  Map<String, dynamic> toJson() => {
        if (squatRackHeightCm != null) 'squatRackHeightCm': squatRackHeightCm,
        if (benchRackHeightCm != null) 'benchRackHeightCm': benchRackHeightCm,
        'squatGrip': squatGrip,
        'benchGrip': benchGrip,
        'equipmentNotes': equipmentNotes,
      };

  static MeetSetupCard fromJson(Map<String, dynamic> json) {
    double? parseHeight(Object? raw) {
      if (raw == null) return null;
      final v = raw is num ? raw.toDouble() : double.tryParse(raw.toString());
      if (v == null) return null;
      if (validateMeetSetupHeightCm(v) != null) return null;
      return v;
    }

    String parseText(Object? raw) {
      final text = raw?.toString() ?? '';
      if (text.length <= kMaxMeetSetupTextLength) return text;
      return text.substring(0, kMaxMeetSetupTextLength);
    }

    return MeetSetupCard(
      squatRackHeightCm: parseHeight(json['squatRackHeightCm']),
      benchRackHeightCm: parseHeight(json['benchRackHeightCm']),
      squatGrip: parseText(json['squatGrip']),
      benchGrip: parseText(json['benchGrip']),
      equipmentNotes: parseText(json['equipmentNotes']),
    );
  }
}

/// Validates an optional rack height in cm.
///
/// Null is OK. Code: `height_out_of_range`.
String? validateMeetSetupHeightCm(double? cm) {
  if (cm == null) return null;
  if (!cm.isFinite ||
      cm < kMinMeetSetupHeightCm ||
      cm > kMaxMeetSetupHeightCm) {
    return 'height_out_of_range';
  }
  return null;
}
