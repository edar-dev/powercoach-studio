import 'package:powercoach_studio/core/routing/app_paths.dart';

/// Hub grouping for coach calculators (beyond search).
enum CoachToolCategory {
  /// Meet-day / powerlifting attempt tools.
  powerlifting,

  /// Week-to-week programming / volume tools.
  programming,

  /// Strength / RPE / points / warmup.
  strength,

  /// Bar conversion and plate loading.
  loads,

  /// Rest timer and tempo/density.
  timer,

  /// Body composition.
  body,
}

/// Identifiers for the public coach calculator tools.
enum CoachToolId {
  meetOpener,
  attemptPlanner,
  meetTotal,
  pointsCompare,
  strengthStandards,
  peaking,
  weightCut,
  meetSetup,
  equippedRaw,
  meetTimer,
  progression,
  weeklyVolume,
  oneRm,
  oneRmFormulas,
  load,
  rpeTable,
  points,
  pointsTarget,
  warmup,
  barConvert,
  plates,
  tempoDensity,
  bodyComposition,
  restTimer;

  /// Hub section for this tool.
  CoachToolCategory get category {
    switch (this) {
      case CoachToolId.meetOpener:
      case CoachToolId.attemptPlanner:
      case CoachToolId.meetTotal:
      case CoachToolId.pointsCompare:
      case CoachToolId.strengthStandards:
      case CoachToolId.peaking:
      case CoachToolId.weightCut:
      case CoachToolId.meetSetup:
      case CoachToolId.equippedRaw:
      case CoachToolId.meetTimer:
        return CoachToolCategory.powerlifting;
      case CoachToolId.progression:
      case CoachToolId.weeklyVolume:
        return CoachToolCategory.programming;
      case CoachToolId.oneRm:
      case CoachToolId.oneRmFormulas:
      case CoachToolId.load:
      case CoachToolId.rpeTable:
      case CoachToolId.points:
      case CoachToolId.pointsTarget:
      case CoachToolId.warmup:
        return CoachToolCategory.strength;
      case CoachToolId.barConvert:
      case CoachToolId.plates:
        return CoachToolCategory.loads;
      case CoachToolId.tempoDensity:
      case CoachToolId.restTimer:
        return CoachToolCategory.timer;
      case CoachToolId.bodyComposition:
        return CoachToolCategory.body;
    }
  }

  String get path {
    switch (this) {
      case CoachToolId.meetOpener:
        return AppPaths.toolsMeetOpener;
      case CoachToolId.attemptPlanner:
        return AppPaths.toolsAttemptPlanner;
      case CoachToolId.meetTotal:
        return AppPaths.toolsMeetTotal;
      case CoachToolId.pointsCompare:
        return AppPaths.toolsPointsCompare;
      case CoachToolId.strengthStandards:
        return AppPaths.toolsStrengthStandards;
      case CoachToolId.peaking:
        return AppPaths.toolsPeaking;
      case CoachToolId.weightCut:
        return AppPaths.toolsWeightCut;
      case CoachToolId.meetSetup:
        return AppPaths.toolsMeetSetup;
      case CoachToolId.equippedRaw:
        return AppPaths.toolsEquippedRaw;
      case CoachToolId.meetTimer:
        return AppPaths.toolsMeetTimer;
      case CoachToolId.progression:
        return AppPaths.toolsProgression;
      case CoachToolId.weeklyVolume:
        return AppPaths.toolsWeeklyVolume;
      case CoachToolId.oneRm:
        return AppPaths.toolsOneRm;
      case CoachToolId.oneRmFormulas:
        return AppPaths.toolsOneRmFormulas;
      case CoachToolId.load:
        return AppPaths.toolsLoad;
      case CoachToolId.rpeTable:
        return AppPaths.toolsRpeTable;
      case CoachToolId.points:
        return AppPaths.toolsPoints;
      case CoachToolId.pointsTarget:
        return AppPaths.toolsPointsTarget;
      case CoachToolId.warmup:
        return AppPaths.toolsWarmup;
      case CoachToolId.barConvert:
        return AppPaths.toolsBarConvert;
      case CoachToolId.plates:
        return AppPaths.toolsPlates;
      case CoachToolId.tempoDensity:
        return AppPaths.toolsTempoDensity;
      case CoachToolId.bodyComposition:
        return AppPaths.toolsBodyComp;
      case CoachToolId.restTimer:
        return AppPaths.toolsRestTimer;
    }
  }

  /// Relative segment under [AppPaths.tools] for nested GoRouter registration.
  String get routeSegment {
    switch (this) {
      case CoachToolId.meetOpener:
        return 'meet-opener';
      case CoachToolId.attemptPlanner:
        return 'attempt-planner';
      case CoachToolId.meetTotal:
        return 'meet-total';
      case CoachToolId.pointsCompare:
        return 'points-compare';
      case CoachToolId.strengthStandards:
        return 'strength-standards';
      case CoachToolId.peaking:
        return 'peaking';
      case CoachToolId.weightCut:
        return 'weight-cut';
      case CoachToolId.meetSetup:
        return 'meet-setup';
      case CoachToolId.equippedRaw:
        return 'equipped-raw';
      case CoachToolId.meetTimer:
        return 'meet-timer';
      case CoachToolId.progression:
        return 'progression';
      case CoachToolId.weeklyVolume:
        return 'weekly-volume';
      case CoachToolId.oneRm:
        return 'one-rm';
      case CoachToolId.oneRmFormulas:
        return 'one-rm-formulas';
      case CoachToolId.load:
        return 'load';
      case CoachToolId.rpeTable:
        return 'rpe-table';
      case CoachToolId.points:
        return 'points';
      case CoachToolId.pointsTarget:
        return 'points-target';
      case CoachToolId.warmup:
        return 'warmup';
      case CoachToolId.barConvert:
        return 'bar-convert';
      case CoachToolId.plates:
        return 'plates';
      case CoachToolId.tempoDensity:
        return 'tempo-density';
      case CoachToolId.bodyComposition:
        return 'body-comp';
      case CoachToolId.restTimer:
        return 'rest-timer';
    }
  }
}
