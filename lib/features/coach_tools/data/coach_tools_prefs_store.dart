import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/settings/settings_prefs_keys.dart';
import '../domain/bar_conversion.dart';
import '../domain/coach_mass_unit.dart';
import '../domain/meet_setup.dart';
import '../domain/meet_timer.dart';
import '../domain/rest_timer.dart';

/// Named bar-convert factor profile persisted locally.
class CoachToolsBarProfile {
  const CoachToolsBarProfile({
    required this.name,
    required this.factors,
  });

  final String name;
  final Map<BarVariant, double> factors;

  Map<String, dynamic> toJson() => {
        'name': name,
        'factors': {
          for (final e in factors.entries) e.key.name: e.value,
        },
      };

  static CoachToolsBarProfile? fromJson(Map<String, dynamic> json) {
    final name = json['name']?.toString().trim() ?? '';
    if (name.isEmpty) return null;
    final raw = json['factors'];
    if (raw is! Map) return null;
    final factors = <BarVariant, double>{};
    for (final variant in BarVariant.values) {
      final v = raw[variant.name];
      final parsed = v is num
          ? v.toDouble()
          : double.tryParse(v?.toString() ?? '');
      if (parsed != null &&
          parsed >= kMinBarConvertFactor &&
          parsed <= kMaxBarConvertFactor) {
        factors[variant] = parsed;
      }
    }
    if (factors.isEmpty) return null;
    return CoachToolsBarProfile(name: name, factors: {
      for (final variant in BarVariant.values)
        variant: factors[variant] ?? defaultBarFactor(variant),
    });
  }
}

/// Local SharedPreferences for coach tools (not cloud / coach_entities).
class CoachToolsPrefsStore extends ChangeNotifier {
  CoachToolsPrefsStore._();

  static final CoachToolsPrefsStore instance = CoachToolsPrefsStore._();

  /// Test / injectable override (cleared after [load] when null).
  @visibleForTesting
  static CoachToolsPrefsStore? debugOverride;

  static CoachToolsPrefsStore get current => debugOverride ?? instance;

  CoachMassUnit _massUnit = CoachMassUnit.kg;
  Map<BarVariant, double> _barFactors = Map.of(kDefaultBarFactors);
  List<CoachToolsBarProfile> _barProfiles = const [];
  int _restTimerDefaultSec = kDefaultRestTimerSec;
  int _meetTimerCallDefaultSec = kDefaultMeetCallSec;
  int _meetTimerIntervalDefaultSec = kDefaultMeetIntervalSec;
  int _rpeTableMaxReps = 10;
  Map<double, int> _plateInventoryCapsKg = const {};
  Map<double, int> _plateInventoryCapsLb = const {};
  double? _specialtyBarWeightKg;
  double? _specialtyBarWeightLb;
  MeetSetupCard _meetSetup = MeetSetupCard.empty();
  String? _lastPrefillCustomerId;
  bool _loaded = false;

  bool get isLoaded => _loaded;
  CoachMassUnit get massUnit => _massUnit;
  String? get lastPrefillCustomerId => _lastPrefillCustomerId;
  Map<BarVariant, double> get barFactors => Map.unmodifiable(_barFactors);
  List<CoachToolsBarProfile> get barProfiles =>
      List.unmodifiable(_barProfiles);
  int get restTimerDefaultSec => _restTimerDefaultSec;
  int get meetTimerCallDefaultSec => _meetTimerCallDefaultSec;
  int get meetTimerIntervalDefaultSec => _meetTimerIntervalDefaultSec;
  int get rpeTableMaxReps => _rpeTableMaxReps;
  MeetSetupCard get meetSetup => _meetSetup;

  Map<double, int> plateInventoryCapsFor({required bool kg}) =>
      Map.unmodifiable(kg ? _plateInventoryCapsKg : _plateInventoryCapsLb);

  double? specialtyBarWeightFor({required bool kg}) =>
      kg ? _specialtyBarWeightKg : _specialtyBarWeightLb;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _massUnit = _parseMassUnit(prefs.getString(SettingsPrefsKeys.coachToolsMassUnit));
    _barFactors = _parseBarFactors(
      prefs.getString(SettingsPrefsKeys.coachToolsBarFactorsJson),
    );
    _barProfiles = _parseBarProfiles(
      prefs.getString(SettingsPrefsKeys.coachToolsBarProfilesJson),
    );
    final rest = prefs.getInt(SettingsPrefsKeys.coachToolsRestTimerDefaultSec);
    if (rest != null &&
        validateRestTimerDurationSec(rest) == null) {
      _restTimerDefaultSec = rest;
    }
    final meetCall =
        prefs.getInt(SettingsPrefsKeys.coachToolsMeetTimerCallDefaultSec);
    if (meetCall != null &&
        validateMeetTimerDurationSec(meetCall) == null) {
      _meetTimerCallDefaultSec = meetCall;
    }
    final meetInterval =
        prefs.getInt(SettingsPrefsKeys.coachToolsMeetTimerIntervalDefaultSec);
    if (meetInterval != null &&
        validateMeetTimerDurationSec(meetInterval) == null) {
      _meetTimerIntervalDefaultSec = meetInterval;
    }
    final maxReps = prefs.getInt(SettingsPrefsKeys.coachToolsRpeTableMaxReps);
    if (maxReps != null && maxReps >= 1 && maxReps <= 20) {
      _rpeTableMaxReps = maxReps;
    }
    final caps = _parseInventoryCaps(
      prefs.getString(SettingsPrefsKeys.coachToolsPlateInventoryCapsJson),
    );
    _plateInventoryCapsKg = caps.kg;
    _plateInventoryCapsLb = caps.lb;
    final specialtyRaw =
        prefs.getString(SettingsPrefsKeys.coachToolsSpecialtyBarWeight);
    final specialty = _parseSpecialtyBar(specialtyRaw);
    _specialtyBarWeightKg = specialty.kg;
    _specialtyBarWeightLb = specialty.lb;
    _meetSetup = _parseMeetSetup(
      prefs.getString(SettingsPrefsKeys.coachToolsMeetSetupJson),
    );
    final lastCustomer =
        prefs.getString(SettingsPrefsKeys.coachToolsLastPrefillCustomerId);
    _lastPrefillCustomerId =
        (lastCustomer == null || lastCustomer.trim().isEmpty)
            ? null
            : lastCustomer.trim();
    _loaded = true;
    notifyListeners();
  }

  Future<void> setMassUnit(CoachMassUnit unit) async {
    if (_massUnit == unit && _loaded) return;
    _massUnit = unit;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(SettingsPrefsKeys.coachToolsMassUnit, unit.name);
    notifyListeners();
  }

  Future<void> setLastPrefillCustomerId(String? customerId) async {
    final next = customerId?.trim();
    final normalized = (next == null || next.isEmpty) ? null : next;
    if (_lastPrefillCustomerId == normalized && _loaded) return;
    _lastPrefillCustomerId = normalized;
    final prefs = await SharedPreferences.getInstance();
    if (normalized == null) {
      await prefs.remove(SettingsPrefsKeys.coachToolsLastPrefillCustomerId);
    } else {
      await prefs.setString(
        SettingsPrefsKeys.coachToolsLastPrefillCustomerId,
        normalized,
      );
    }
    notifyListeners();
  }

  Future<void> setBarFactors(Map<BarVariant, double> factors) async {
    final next = <BarVariant, double>{
      for (final variant in BarVariant.values)
        variant: factors[variant] ?? defaultBarFactor(variant),
    };
    for (final e in next.entries) {
      if (e.value < kMinBarConvertFactor || e.value > kMaxBarConvertFactor) {
        return;
      }
    }
    _barFactors = next;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      SettingsPrefsKeys.coachToolsBarFactorsJson,
      jsonEncode({
        for (final e in next.entries) e.key.name: e.value,
      }),
    );
    notifyListeners();
  }

  Future<void> resetBarFactorsToDefaults() async {
    await setBarFactors(Map.of(kDefaultBarFactors));
  }

  Future<void> saveBarProfile(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    final profile = CoachToolsBarProfile(
      name: trimmed,
      factors: Map.of(_barFactors),
    );
    final next = [
      for (final p in _barProfiles)
        if (p.name.toLowerCase() != trimmed.toLowerCase()) p,
      profile,
    ];
    _barProfiles = next;
    await _persistBarProfiles();
    notifyListeners();
  }

  Future<void> loadBarProfile(String name) async {
    final needle = name.trim().toLowerCase();
    CoachToolsBarProfile? match;
    for (final profile in _barProfiles) {
      if (profile.name.toLowerCase() == needle) {
        match = profile;
        break;
      }
    }
    if (match == null) return;
    await setBarFactors(match.factors);
  }

  Future<void> deleteBarProfile(String name) async {
    final next = [
      for (final p in _barProfiles)
        if (p.name.toLowerCase() != name.trim().toLowerCase()) p,
    ];
    if (next.length == _barProfiles.length) return;
    _barProfiles = next;
    await _persistBarProfiles();
    notifyListeners();
  }

  Future<void> setRestTimerDefaultSec(int seconds) async {
    if (validateRestTimerDurationSec(seconds) != null) return;
    _restTimerDefaultSec = seconds;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(
      SettingsPrefsKeys.coachToolsRestTimerDefaultSec,
      seconds,
    );
    notifyListeners();
  }

  Future<void> setMeetTimerCallDefaultSec(int seconds) async {
    if (validateMeetTimerDurationSec(seconds) != null) return;
    _meetTimerCallDefaultSec = seconds;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(
      SettingsPrefsKeys.coachToolsMeetTimerCallDefaultSec,
      seconds,
    );
    notifyListeners();
  }

  Future<void> setMeetTimerIntervalDefaultSec(int seconds) async {
    if (validateMeetTimerDurationSec(seconds) != null) return;
    _meetTimerIntervalDefaultSec = seconds;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(
      SettingsPrefsKeys.coachToolsMeetTimerIntervalDefaultSec,
      seconds,
    );
    notifyListeners();
  }

  Future<void> setRpeTableMaxReps(int maxReps) async {
    if (maxReps < 1 || maxReps > 20) return;
    _rpeTableMaxReps = maxReps;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(SettingsPrefsKeys.coachToolsRpeTableMaxReps, maxReps);
    notifyListeners();
  }

  Future<void> setPlateInventoryCaps({
    required bool kg,
    required Map<double, int> caps,
  }) async {
    final cleaned = <double, int>{};
    for (final e in caps.entries) {
      if (e.key > 0 && e.value > 0) cleaned[e.key] = e.value;
    }
    if (kg) {
      _plateInventoryCapsKg = cleaned;
    } else {
      _plateInventoryCapsLb = cleaned;
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      SettingsPrefsKeys.coachToolsPlateInventoryCapsJson,
      jsonEncode({
        'kg': {
          for (final e in _plateInventoryCapsKg.entries)
            e.key.toString(): e.value,
        },
        'lb': {
          for (final e in _plateInventoryCapsLb.entries)
            e.key.toString(): e.value,
        },
      }),
    );
    notifyListeners();
  }

  Future<void> setSpecialtyBarWeight({
    required bool kg,
    required double? weight,
  }) async {
    if (kg) {
      _specialtyBarWeightKg = weight;
    } else {
      _specialtyBarWeightLb = weight;
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      SettingsPrefsKeys.coachToolsSpecialtyBarWeight,
      jsonEncode({
        if (_specialtyBarWeightKg != null) 'kg': _specialtyBarWeightKg,
        if (_specialtyBarWeightLb != null) 'lb': _specialtyBarWeightLb,
      }),
    );
    notifyListeners();
  }

  Future<void> saveMeetSetup(MeetSetupCard card) async {
    _meetSetup = card;
    final prefs = await SharedPreferences.getInstance();
    if (card.isEmpty) {
      await prefs.remove(SettingsPrefsKeys.coachToolsMeetSetupJson);
    } else {
      await prefs.setString(
        SettingsPrefsKeys.coachToolsMeetSetupJson,
        jsonEncode(card.toJson()),
      );
    }
    notifyListeners();
  }

  Future<void> _persistBarProfiles() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      SettingsPrefsKeys.coachToolsBarProfilesJson,
      jsonEncode(_barProfiles.map((p) => p.toJson()).toList()),
    );
  }

  static CoachMassUnit _parseMassUnit(String? raw) {
    if (raw == CoachMassUnit.lb.name) return CoachMassUnit.lb;
    return CoachMassUnit.kg;
  }

  static Map<BarVariant, double> _parseBarFactors(String? raw) {
    final defaults = Map<BarVariant, double>.of(kDefaultBarFactors);
    if (raw == null || raw.trim().isEmpty) return defaults;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return defaults;
      for (final variant in BarVariant.values) {
        final v = decoded[variant.name];
        final parsed = v is num
            ? v.toDouble()
            : double.tryParse(v?.toString() ?? '');
        if (parsed != null &&
            parsed >= kMinBarConvertFactor &&
            parsed <= kMaxBarConvertFactor) {
          defaults[variant] = parsed;
        }
      }
    } catch (_) {
      // Keep defaults on corrupt JSON.
    }
    return defaults;
  }

  static List<CoachToolsBarProfile> _parseBarProfiles(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      final out = <CoachToolsBarProfile>[];
      for (final item in decoded) {
        if (item is Map<String, dynamic>) {
          final profile = CoachToolsBarProfile.fromJson(item);
          if (profile != null) out.add(profile);
        } else if (item is Map) {
          final profile = CoachToolsBarProfile.fromJson(
            item.map((k, v) => MapEntry(k.toString(), v)),
          );
          if (profile != null) out.add(profile);
        }
      }
      return out;
    } catch (_) {
      return const [];
    }
  }

  static ({Map<double, int> kg, Map<double, int> lb}) _parseInventoryCaps(
    String? raw,
  ) {
    Map<double, int> parseUnit(dynamic unitRaw) {
      if (unitRaw is! Map) return const {};
      final out = <double, int>{};
      for (final e in unitRaw.entries) {
        final weight = double.tryParse(e.key.toString());
        final count = e.value is int
            ? e.value as int
            : int.tryParse(e.value?.toString() ?? '');
        if (weight != null && weight > 0 && count != null && count > 0) {
          out[weight] = count;
        }
      }
      return out;
    }

    if (raw == null || raw.trim().isEmpty) {
      return (kg: const {}, lb: const {});
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return (kg: const {}, lb: const {});
      return (
        kg: parseUnit(decoded['kg']),
        lb: parseUnit(decoded['lb']),
      );
    } catch (_) {
      return (kg: const {}, lb: const {});
    }
  }

  static ({double? kg, double? lb}) _parseSpecialtyBar(String? raw) {
    if (raw == null || raw.trim().isEmpty) {
      return (kg: null, lb: null);
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return (kg: null, lb: null);
      final kg = decoded['kg'];
      final lb = decoded['lb'];
      return (
        kg: kg is num ? kg.toDouble() : double.tryParse(kg?.toString() ?? ''),
        lb: lb is num ? lb.toDouble() : double.tryParse(lb?.toString() ?? ''),
      );
    } catch (_) {
      return (kg: null, lb: null);
    }
  }

  static MeetSetupCard _parseMeetSetup(String? raw) {
    if (raw == null || raw.trim().isEmpty) return MeetSetupCard.empty();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return MeetSetupCard.fromJson(decoded);
      }
      if (decoded is Map) {
        return MeetSetupCard.fromJson(
          decoded.map((k, v) => MapEntry(k.toString(), v)),
        );
      }
    } catch (_) {
      // Keep empty on corrupt JSON.
    }
    return MeetSetupCard.empty();
  }
}
