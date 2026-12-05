import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/core/settings/settings_prefs_keys.dart';
import 'package:powercoach_studio/features/exercise_library/data/pinned_exercises_store.dart';
import 'package:powercoach_studio/features/exercise_library/data/recent_exercises_store.dart';
import 'package:powercoach_studio/features/settings/data/user_preferences_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late UserPreferencesRepository repository;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    repository = UserPreferencesRepository.instance;
  });

  group('locale', () {
    test('defaults to Italian', () async {
      expect(await repository.getLocaleCode(), 'it');
    });

    test('persists locale code', () async {
      await repository.setLocaleCode('en');
      expect(await repository.getLocaleCode(), 'en');
    });
  });

  group('notifications', () {
    test('defaults to enabled', () async {
      expect(await repository.getNotificationsEnabled(), isTrue);
    });

    test('persists disabled state', () async {
      await repository.setNotificationsEnabled(false);
      expect(await repository.getNotificationsEnabled(), isFalse);
    });
  });

  group('calendar reminders', () {
    test('defaults to disabled with 24h lead', () async {
      expect(await repository.getCalendarRemindersEnabled(), isFalse);
      expect(await repository.getCalendarReminderLeadHours(), 24);
    });

    test('persists calendar reminder settings', () async {
      await repository.setCalendarRemindersEnabled(true);
      await repository.setCalendarReminderLeadHours(48);
      expect(await repository.getCalendarRemindersEnabled(), isTrue);
      expect(await repository.getCalendarReminderLeadHours(), 48);
    });
  });

  group('loadAll', () {
    test('returns snapshot from stored prefs', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        SettingsPrefsKeys.appLocaleCode: 'en',
        SettingsPrefsKeys.notificationsEnabled: false,
        SettingsPrefsKeys.calendarRemindersEnabled: true,
        SettingsPrefsKeys.calendarReminderLeadHours: 12,
      });

      final snapshot = await repository.loadAll();
      expect(snapshot.localeCode, 'en');
      expect(snapshot.notificationsEnabled, isFalse);
      expect(snapshot.calendarRemindersEnabled, isTrue);
      expect(snapshot.calendarReminderLeadHours, 12);
      expect(snapshot.workoutBuilderCompactAdd, isNull);
      expect(snapshot.workoutBuilderIncludeMobilityDefault, isFalse);
    });
  });

  group('workout builder prefs', () {
    test('compact add tri-state', () async {
      expect(await repository.getWorkoutBuilderCompactAdd(), isNull);
      await repository.setWorkoutBuilderCompactAdd(true);
      expect(await repository.getWorkoutBuilderCompactAdd(), isTrue);
      await repository.setWorkoutBuilderCompactAdd(null);
      expect(await repository.getWorkoutBuilderCompactAdd(), isNull);
    });

    test('include mobility default is off', () async {
      expect(await repository.getWorkoutBuilderIncludeMobilityDefault(), isFalse);
      await repository.setWorkoutBuilderIncludeMobilityDefault(true);
      expect(await repository.getWorkoutBuilderIncludeMobilityDefault(), isTrue);
      await repository.setWorkoutBuilderIncludeMobilityDefault(false);
      expect(await repository.getWorkoutBuilderIncludeMobilityDefault(), isFalse);
    });
  });

  group('maximal weight rounding', () {
    test('defaults to 2.5 kg', () async {
      expect(await repository.getMaximalWeightRoundingKg(), 2.5);
      expect(normalizeMaximalWeightRoundingKg(99), 2.5);
    });

    test('persists allowed increments', () async {
      for (final kg in kAllowedMaximalWeightRoundingIncrements) {
        await repository.setMaximalWeightRoundingKg(kg);
        expect(await repository.getMaximalWeightRoundingKg(), kg);
      }
    });

    test('normalizes invalid stored value on read', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        SettingsPrefsKeys.maximalWeightRoundingKg: 3.0,
      });
      expect(await repository.getMaximalWeightRoundingKg(), 2.5);
    });

    test('set normalizes invalid input before persist', () async {
      await repository.setMaximalWeightRoundingKg(7.5);
      expect(await repository.getMaximalWeightRoundingKg(), 2.5);
    });

    test('exportForBackup and applyFromBackupMap round-trip', () async {
      await repository.setMaximalWeightRoundingKg(0.5);
      final map = await repository.exportForBackup();
      expect(map[SettingsPrefsKeys.maximalWeightRoundingKg], 0.5);

      SharedPreferences.setMockInitialValues(<String, Object>{});
      await repository.applyFromBackupMap({
        SettingsPrefsKeys.maximalWeightRoundingKg: 1,
      });
      expect(await repository.getMaximalWeightRoundingKg(), 1.0);

      await repository.applyFromBackupMap({
        SettingsPrefsKeys.maximalWeightRoundingKg: 2.5,
      });
      expect(await repository.getMaximalWeightRoundingKg(), 2.5);
    });

    test('loadAll includes maximalWeightRoundingKg', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        SettingsPrefsKeys.maximalWeightRoundingKg: 1.0,
      });
      final snapshot = await repository.loadAll();
      expect(snapshot.maximalWeightRoundingKg, 1.0);
    });
  });

  group('backup pin/recent id lists', () {
    test('exportForBackup emits native Lists', () async {
      await PinnedExercisesStore.instance.replaceAll({'ex-a', 'ex-b'});
      await RecentExercisesStore.instance.replaceAll(['ex-b', 'ex-c']);

      final map = await repository.exportForBackup();
      expect(
        map[SettingsPrefsKeys.pinnedExerciseIdsJson],
        isA<List>(),
      );
      expect(
        map[SettingsPrefsKeys.recentExerciseIdsJson],
        isA<List>(),
      );
      expect(
        (map[SettingsPrefsKeys.pinnedExerciseIdsJson] as List).toSet(),
        {'ex-a', 'ex-b'},
      );
      expect(
        map[SettingsPrefsKeys.recentExerciseIdsJson],
        ['ex-b', 'ex-c'],
      );
    });

    test('exportForBackup always emits empty pin/recent arrays', () async {
      await PinnedExercisesStore.instance.replaceAll({});
      await RecentExercisesStore.instance.replaceAll([]);

      final map = await repository.exportForBackup();
      expect(map[SettingsPrefsKeys.pinnedExerciseIdsJson], isEmpty);
      expect(map[SettingsPrefsKeys.recentExerciseIdsJson], isEmpty);
      expect(map.containsKey(SettingsPrefsKeys.pinnedExerciseIdsJson), isTrue);
      expect(map.containsKey(SettingsPrefsKeys.recentExerciseIdsJson), isTrue);
    });

    test('applyFromBackupMap accepts List and legacy JSON string', () async {
      await PinnedExercisesStore.instance.replaceAll({});
      await RecentExercisesStore.instance.replaceAll([]);

      await repository.applyFromBackupMap({
        SettingsPrefsKeys.pinnedExerciseIdsJson: <String>['ex-list'],
        SettingsPrefsKeys.recentExerciseIdsJson: jsonEncode(['ex-string']),
      });

      expect(await PinnedExercisesStore.instance.getPinnedIds(), {'ex-list'});
      expect(await RecentExercisesStore.instance.getRecentIds(), ['ex-string']);
    });

    test('mergeExerciseUsageFromBackupMap unions pins and cloud-first recents',
        () async {
      await PinnedExercisesStore.instance.replaceAll({'local-pin', 'shared'});
      await RecentExercisesStore.instance.replaceAll([
        'local-recent',
        'shared-recent',
      ]);

      await repository.mergeExerciseUsageFromBackupMap({
        SettingsPrefsKeys.pinnedExerciseIdsJson: <String>[
          'cloud-pin',
          'shared',
        ],
        SettingsPrefsKeys.recentExerciseIdsJson: <String>[
          'cloud-recent',
          'shared-recent',
        ],
      });

      expect(
        await PinnedExercisesStore.instance.getPinnedIds(),
        {'local-pin', 'shared', 'cloud-pin'},
      );
      expect(
        await RecentExercisesStore.instance.getRecentIds(),
        ['cloud-recent', 'shared-recent', 'local-recent'],
      );
    });

    test('merge with empty cloud arrays keeps local pins/recents', () async {
      await PinnedExercisesStore.instance.replaceAll({'keep-pin'});
      await RecentExercisesStore.instance.replaceAll(['keep-recent']);

      await repository.mergeExerciseUsageFromBackupMap({
        SettingsPrefsKeys.pinnedExerciseIdsJson: <String>[],
        SettingsPrefsKeys.recentExerciseIdsJson: <String>[],
      });

      expect(await PinnedExercisesStore.instance.getPinnedIds(), {'keep-pin'});
      expect(
        await RecentExercisesStore.instance.getRecentIds(),
        ['keep-recent'],
      );
    });

    test('applyFromBackupMap with empty arrays clears pins/recents', () async {
      await PinnedExercisesStore.instance.replaceAll({'gone'});
      await RecentExercisesStore.instance.replaceAll(['gone']);

      await repository.applyFromBackupMap({
        SettingsPrefsKeys.pinnedExerciseIdsJson: <String>[],
        SettingsPrefsKeys.recentExerciseIdsJson: <String>[],
      });

      expect(await PinnedExercisesStore.instance.getPinnedIds(), isEmpty);
      expect(await RecentExercisesStore.instance.getRecentIds(), isEmpty);
    });

    test('pin/recent save bumps exerciseUsageUpdatedAt', () async {
      expect(await repository.getExerciseUsageUpdatedAt(), isNull);
      await PinnedExercisesStore.instance.toggle('ex-1');
      final afterPin = await repository.getExerciseUsageUpdatedAt();
      expect(afterPin, isNotNull);

      await Future<void>.delayed(const Duration(milliseconds: 2));
      await RecentExercisesStore.instance.recordUse('ex-2');
      final afterRecent = await repository.getExerciseUsageUpdatedAt();
      expect(afterRecent!.isAfter(afterPin!) || afterRecent == afterPin, isTrue);
    });
  });
}
