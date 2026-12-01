import 'package:powercoach_studio/core/routing/app_paths.dart';

/// Identifiers for the public coach calculator tools.
enum CoachToolId {
  oneRm,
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

  String get path {
    switch (this) {
      case CoachToolId.oneRm:
        return AppPaths.toolsOneRm;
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
      case CoachToolId.oneRm:
        return 'one-rm';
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
