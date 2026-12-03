import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/features/coach_tools/data/coach_tools_prefs_store.dart';
import 'package:powercoach_studio/features/coach_tools/domain/bar_conversion.dart';
import 'package:powercoach_studio/features/coach_tools/domain/coach_mass_unit.dart';
import 'package:powercoach_studio/features/coach_tools/domain/meet_setup.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    CoachToolsPrefsStore.debugOverride = null;
    await CoachToolsPrefsStore.instance.load();
  });

  test('persists mass unit, rest default, and rpe max reps', () async {
    final store = CoachToolsPrefsStore.instance;
    await store.setMassUnit(CoachMassUnit.lb);
    await store.setRestTimerDefaultSec(120);
    await store.setRpeTableMaxReps(15);

    final reloaded = CoachToolsPrefsStore.instance;
    await reloaded.load();
    expect(reloaded.massUnit, CoachMassUnit.lb);
    expect(reloaded.restTimerDefaultSec, 120);
    expect(reloaded.rpeTableMaxReps, 15);
  });

  test('persists last prefill customer id', () async {
    final store = CoachToolsPrefsStore.instance;
    await store.setLastPrefillCustomerId('cust-42');
    await store.load();
    expect(store.lastPrefillCustomerId, 'cust-42');

    await store.setLastPrefillCustomerId(null);
    await store.load();
    expect(store.lastPrefillCustomerId, isNull);
  });

  test('persists meet timer call and interval defaults', () async {
    final store = CoachToolsPrefsStore.instance;
    await store.setMeetTimerCallDefaultSec(90);
    await store.setMeetTimerIntervalDefaultSec(300);

    await store.load();
    expect(store.meetTimerCallDefaultSec, 90);
    expect(store.meetTimerIntervalDefaultSec, 300);
  });

  test('persists bar factors and named profiles', () async {
    final store = CoachToolsPrefsStore.instance;
    final custom = Map<BarVariant, double>.of(kDefaultBarFactors)
      ..[BarVariant.safetySquat] = 1.15;
    await store.setBarFactors(custom);
    await store.saveBarProfile('My gym');

    await store.resetBarFactorsToDefaults();
    expect(store.barFactors[BarVariant.safetySquat], 1.10);

    await store.loadBarProfile('My gym');
    expect(store.barFactors[BarVariant.safetySquat], 1.15);
    expect(store.barProfiles.map((p) => p.name), contains('My gym'));
  });

  test('persists plate inventory caps and specialty bar', () async {
    final store = CoachToolsPrefsStore.instance;
    await store.setPlateInventoryCaps(kg: true, caps: {25.0: 2, 20.0: 1});
    await store.setSpecialtyBarWeight(kg: true, weight: 15);

    await store.load();
    expect(store.plateInventoryCapsFor(kg: true)[25.0], 2);
    expect(store.specialtyBarWeightFor(kg: true), 15);
  });

  test('persists meet setup card JSON round-trip', () async {
    final store = CoachToolsPrefsStore.instance;
    const card = MeetSetupCard(
      squatRackHeightCm: 118,
      benchRackHeightCm: 42,
      squatGrip: 'index on ring',
      benchGrip: 'pinky on ring',
      equipmentNotes: 'Belt',
    );
    await store.saveMeetSetup(card);

    await store.load();
    expect(store.meetSetup.squatRackHeightCm, 118);
    expect(store.meetSetup.benchRackHeightCm, 42);
    expect(store.meetSetup.squatGrip, 'index on ring');
    expect(store.meetSetup.equipmentNotes, 'Belt');

    await store.saveMeetSetup(MeetSetupCard.empty());
    await store.load();
    expect(store.meetSetup.isEmpty, isTrue);
  });
}
