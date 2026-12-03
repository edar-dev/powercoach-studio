import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/features/coach_tools/domain/coach_tool_id.dart';

void main() {
  test('every coach tool maps to a hub category', () {
    expect(CoachToolId.meetOpener.category, CoachToolCategory.powerlifting);
    expect(CoachToolId.attemptPlanner.category, CoachToolCategory.powerlifting);
    expect(CoachToolId.meetTotal.category, CoachToolCategory.powerlifting);
    expect(CoachToolId.pointsCompare.category, CoachToolCategory.powerlifting);
    expect(
      CoachToolId.strengthStandards.category,
      CoachToolCategory.powerlifting,
    );
    expect(CoachToolId.peaking.category, CoachToolCategory.powerlifting);
    expect(CoachToolId.weightCut.category, CoachToolCategory.powerlifting);
    expect(CoachToolId.meetSetup.category, CoachToolCategory.powerlifting);
    expect(CoachToolId.equippedRaw.category, CoachToolCategory.powerlifting);
    expect(CoachToolId.meetTimer.category, CoachToolCategory.powerlifting);
    expect(CoachToolId.progression.category, CoachToolCategory.programming);
    expect(CoachToolId.weeklyVolume.category, CoachToolCategory.programming);
    expect(CoachToolId.oneRm.category, CoachToolCategory.strength);
    expect(CoachToolId.oneRmFormulas.category, CoachToolCategory.strength);
    expect(CoachToolId.load.category, CoachToolCategory.strength);
    expect(CoachToolId.rpeTable.category, CoachToolCategory.strength);
    expect(CoachToolId.points.category, CoachToolCategory.strength);
    expect(CoachToolId.pointsTarget.category, CoachToolCategory.strength);
    expect(CoachToolId.warmup.category, CoachToolCategory.strength);
    expect(CoachToolId.barConvert.category, CoachToolCategory.loads);
    expect(CoachToolId.plates.category, CoachToolCategory.loads);
    expect(CoachToolId.tempoDensity.category, CoachToolCategory.timer);
    expect(CoachToolId.restTimer.category, CoachToolCategory.timer);
    expect(CoachToolId.bodyComposition.category, CoachToolCategory.body);

    for (final tool in CoachToolId.values) {
      expect(tool.category, isNotNull);
    }
  });
}
