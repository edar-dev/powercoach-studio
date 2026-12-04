import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/features/exercise_library/data/custom_exercise_item.dart';

void main() {
  test('serializes and deserializes muscle group fields', () {
    final now = DateTime.utc(2026, 3, 4, 12);
    final item = CustomExerciseItem(
      id: 'cex1',
      name: 'Panca',
      primaryMuscleGroup: 'chest',
      secondaryMuscleGroups: const ['shoulders', 'arms'],
      createdAt: now,
      updatedAt: now,
    );

    final json = item.toJson();
    expect(json['primaryMuscleGroup'], 'chest');
    expect(json['secondaryMuscleGroups'], ['shoulders', 'arms']);

    final roundTrip = CustomExerciseItem.fromJson(json);
    expect(roundTrip.primaryMuscleGroup, 'chest');
    expect(roundTrip.secondaryMuscleGroups, ['shoulders', 'arms']);
  });

  test('tolerates missing muscle fields in legacy JSON', () {
    final item = CustomExerciseItem.fromJson({
      'id': 'legacy',
      'name': 'Old',
      'createdAt': '2026-01-01T00:00:00.000Z',
      'updatedAt': '2026-01-01T00:00:00.000Z',
    });
    expect(item.primaryMuscleGroup, isNull);
    expect(item.secondaryMuscleGroups, isEmpty);
  });
}
