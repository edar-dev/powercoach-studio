import '../domain/exercise_catalog_source.dart';

/// Single item in the user's custom exercise library (flat or tree node).
class CustomExerciseItem {
  const CustomExerciseItem({
    required this.id,
    required this.name,
    this.description,
    this.parentId,
    this.sortOrder,
    this.isMobility = false,
    this.catalogSource = ExerciseCatalogSource.manual,
    this.primaryMuscleGroup,
    this.secondaryMuscleGroups = const [],
    required this.createdAt,
    required this.updatedAt,
    this.rowVersion = 1,
    this.children = const [],
  });

  final String id;
  final String name;
  final String? description;
  final String? parentId;
  final int? sortOrder;
  final bool isMobility;
  final String catalogSource;

  /// Persisted primary muscle group id (`chest`, `back`, …) — never `all`.
  final String? primaryMuscleGroup;

  /// Persisted secondary muscle group ids (same vocabulary as primary).
  final List<String> secondaryMuscleGroups;

  final DateTime createdAt;
  final DateTime updatedAt;
  final int rowVersion;
  final List<CustomExerciseItem> children;

  factory CustomExerciseItem.fromJson(Map<String, dynamic> json) {
    final childrenJson = json['children'] as List<dynamic>?;
    final secondaryRaw = json['secondaryMuscleGroups'];
    final secondary = <String>[];
    if (secondaryRaw is List) {
      for (final e in secondaryRaw) {
        final s = e?.toString().trim() ?? '';
        if (s.isNotEmpty) secondary.add(s);
      }
    }
    return CustomExerciseItem(
      id: json['id']?.toString() ?? '',
      name: json['name'] as String? ?? '',
      description: json['description'] as String?,
      parentId: json['parentId']?.toString(),
      sortOrder: json['sortOrder'] as int?,
      isMobility: json['isMobility'] as bool? ?? false,
      catalogSource:
          json['catalogSource'] as String? ?? ExerciseCatalogSource.manual,
      primaryMuscleGroup: _nullableTrimmedString(json['primaryMuscleGroup']),
      secondaryMuscleGroups: secondary,
      createdAt:
          DateTime.tryParse(json['createdAt']?.toString() ?? '') ??
          DateTime.now(),
      updatedAt:
          DateTime.tryParse(json['updatedAt']?.toString() ?? '') ??
          DateTime.now(),
      rowVersion: (json['rowVersion'] as num?)?.toInt() ?? 1,
      children: childrenJson != null
          ? childrenJson
              .map((e) => CustomExerciseItem.fromJson(e as Map<String, dynamic>))
              .toList()
          : [],
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'description': description,
        'parentId': parentId,
        'sortOrder': sortOrder,
        'isMobility': isMobility,
        'catalogSource': catalogSource,
        'primaryMuscleGroup': primaryMuscleGroup,
        'secondaryMuscleGroups': secondaryMuscleGroups,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
        'rowVersion': rowVersion,
      };

  /// Flatten tree to list (depth-first).
  List<CustomExerciseItem> get flat {
    final out = <CustomExerciseItem>[];
    void visit(CustomExerciseItem node) {
      out.add(node);
      for (final c in node.children) {
        visit(c);
      }
    }

    visit(this);
    return out;
  }
}

String? _nullableTrimmedString(Object? value) {
  final s = value?.toString().trim();
  if (s == null || s.isEmpty) return null;
  return s;
}
