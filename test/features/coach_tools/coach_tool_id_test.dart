import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/core/routing/app_paths.dart';
import 'package:powercoach_studio/features/coach_tools/domain/coach_tool_id.dart';

void main() {
  test('CoachToolId paths and route segments stay aligned with AppPaths', () {
    expect(CoachToolId.values, hasLength(24));

    for (final tool in CoachToolId.values) {
      expect(tool.path.startsWith('${AppPaths.tools}/'), isTrue);
      expect(tool.path.endsWith('/${tool.routeSegment}'), isTrue);
    }

    expect(CoachToolId.meetOpener.path, AppPaths.toolsMeetOpener);
    expect(CoachToolId.attemptPlanner.path, AppPaths.toolsAttemptPlanner);
    expect(CoachToolId.meetTotal.path, AppPaths.toolsMeetTotal);
    expect(CoachToolId.pointsCompare.path, AppPaths.toolsPointsCompare);
    expect(CoachToolId.strengthStandards.path, AppPaths.toolsStrengthStandards);
    expect(CoachToolId.peaking.path, AppPaths.toolsPeaking);
    expect(CoachToolId.weightCut.path, AppPaths.toolsWeightCut);
    expect(CoachToolId.meetSetup.path, AppPaths.toolsMeetSetup);
    expect(CoachToolId.equippedRaw.path, AppPaths.toolsEquippedRaw);
    expect(CoachToolId.meetTimer.path, AppPaths.toolsMeetTimer);
    expect(CoachToolId.progression.path, AppPaths.toolsProgression);
    expect(CoachToolId.weeklyVolume.path, AppPaths.toolsWeeklyVolume);
    expect(CoachToolId.oneRm.path, AppPaths.toolsOneRm);
    expect(CoachToolId.oneRmFormulas.path, AppPaths.toolsOneRmFormulas);
    expect(CoachToolId.load.path, AppPaths.toolsLoad);
    expect(CoachToolId.rpeTable.path, AppPaths.toolsRpeTable);
    expect(CoachToolId.points.path, AppPaths.toolsPoints);
    expect(CoachToolId.pointsTarget.path, AppPaths.toolsPointsTarget);
    expect(CoachToolId.warmup.path, AppPaths.toolsWarmup);
    expect(CoachToolId.barConvert.path, AppPaths.toolsBarConvert);
    expect(CoachToolId.plates.path, AppPaths.toolsPlates);
    expect(CoachToolId.tempoDensity.path, AppPaths.toolsTempoDensity);
    expect(CoachToolId.bodyComposition.path, AppPaths.toolsBodyComp);
    expect(CoachToolId.restTimer.path, AppPaths.toolsRestTimer);
  });
}
