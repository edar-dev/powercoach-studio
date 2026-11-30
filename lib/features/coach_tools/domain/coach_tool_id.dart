import 'package:powercoach_studio/core/routing/app_paths.dart';

/// Identifiers for the six public coach calculator tools.
enum CoachToolId {
  oneRm,
  load,
  points,
  warmup,
  barConvert,
  plates;

  String get path {
    switch (this) {
      case CoachToolId.oneRm:
        return AppPaths.toolsOneRm;
      case CoachToolId.load:
        return AppPaths.toolsLoad;
      case CoachToolId.points:
        return AppPaths.toolsPoints;
      case CoachToolId.warmup:
        return AppPaths.toolsWarmup;
      case CoachToolId.barConvert:
        return AppPaths.toolsBarConvert;
      case CoachToolId.plates:
        return AppPaths.toolsPlates;
    }
  }

  /// Relative segment under [AppPaths.tools] for nested GoRouter registration.
  String get routeSegment {
    switch (this) {
      case CoachToolId.oneRm:
        return 'one-rm';
      case CoachToolId.load:
        return 'load';
      case CoachToolId.points:
        return 'points';
      case CoachToolId.warmup:
        return 'warmup';
      case CoachToolId.barConvert:
        return 'bar-convert';
      case CoachToolId.plates:
        return 'plates';
    }
  }
}
