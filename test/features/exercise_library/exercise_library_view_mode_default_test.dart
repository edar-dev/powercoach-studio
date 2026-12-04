import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/features/exercise_library/presentation/widgets/exercise_library_toolbar.dart';

void main() {
  testWidgets('phone defaults to list view mode', (tester) async {
    late ExerciseLibraryViewMode mode;

    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: Size(390, 844)),
        child: Builder(
          builder: (context) {
            mode = defaultExerciseLibraryViewMode(context);
            return const SizedBox.shrink();
          },
        ),
      ),
    );

    expect(mode, ExerciseLibraryViewMode.list);
  });

  testWidgets('tablet/desktop defaults to grid view mode', (tester) async {
    late ExerciseLibraryViewMode mode;

    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: Size(1024, 768)),
        child: Builder(
          builder: (context) {
            mode = defaultExerciseLibraryViewMode(context);
            return const SizedBox.shrink();
          },
        ),
      ),
    );

    expect(mode, ExerciseLibraryViewMode.grid);
  });
}
