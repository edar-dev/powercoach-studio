List<Map<String, dynamic>> buildDefaultExerciseCatalogJson() {
  final items = <Map<String, dynamic>>[];

  void addFamily({
    required String key,
    required String rootName,
    required List<String> variants,
    required bool isMobility,
    String? primaryMuscleGroup,
    List<String> secondaryMuscleGroups = const [],
  }) {
    final rootId = '${key}_root';
    final muscleFields = <String, dynamic>{
      'primaryMuscleGroup': primaryMuscleGroup,
      'secondaryMuscleGroups': secondaryMuscleGroups,
    };
    items.add(<String, dynamic>{
      'id': rootId,
      'name': rootName,
      'description': null,
      'parentId': null,
      'sortOrder': 0,
      'isMobility': isMobility,
      ...muscleFields,
    });

    for (var i = 0; i < variants.length; i++) {
      items.add(<String, dynamic>{
        'id': '${key}_v${i + 1}',
        'name': variants[i],
        'description': null,
        'parentId': rootId,
        'sortOrder': i,
        'isMobility': isMobility,
        ...muscleFields,
      });
    }
  }

  /// Strength / hypertrophy + powerlifting competition lifts and accessories.
  /// Names are Italian (primary locale); common English cues kept where coaches
  /// search that way (e.g. Spoto, SSB, RDL).
  final standardFamilies =
      <
        ({
          String name,
          List<String> variants,
          String primary,
          List<String> secondary,
        })
      >[
        // --- Competition lower ---
        (
          name: 'Squat con bilanciere',
          variants: [
            'High bar',
            'Low bar',
            'Con pausa',
            'Tempo 3-1-1',
            'Box squat',
            'Pin squat',
            'Con catene',
            'Con bande',
          ],
          primary: 'legs',
          secondary: const ['core', 'back'],
        ),
        (
          name: 'Front squat',
          variants: [
            'Presa clean',
            'Braccia incrociate',
            'Con pausa',
            'Tempo 3-1-1',
            'Con bilanciere di sicurezza',
          ],
          primary: 'legs',
          secondary: const ['core'],
        ),
        (
          name: 'Safety bar squat (SSB)',
          variants: [
            'High bar feel',
            'Con pausa',
            'Box squat',
            'Camminata in rack',
          ],
          primary: 'legs',
          secondary: const ['core', 'back'],
        ),
        (
          name: 'Stacco da terra',
          variants: [
            'Classico',
            'Sumo',
            'Deficit',
            'Con pausa',
            'Block pull',
            'Rack pull',
            'Snatch grip',
            'Con catene',
          ],
          primary: 'back',
          secondary: const ['legs', 'core'],
        ),
        (
          name: 'Stacco rumeno (RDL)',
          variants: [
            'Bilanciere',
            'Manubri',
            'Gamba singola',
            'Con pausa al ginocchio',
            'Deficit',
          ],
          primary: 'back',
          secondary: const ['legs'],
        ),
        (
          name: 'Trap bar deadlift',
          variants: [
            'Maniglie alte',
            'Maniglie basse',
            'Deficit',
            'Con pausa',
          ],
          primary: 'legs',
          secondary: const ['back', 'core'],
        ),
        (
          name: 'Good morning',
          variants: [
            'Bilanciere in piedi',
            'Seduto',
            'Arch back',
            'Con banda',
            'Safety bar',
          ],
          primary: 'back',
          secondary: const ['legs', 'core'],
        ),
        (
          name: 'Hip hinge accessori',
          variants: [
            'Pull through al cavo',
            'Kettlebell swing',
            'Stacco a gambe tese',
            '45° back extension',
            'GHD back extension',
          ],
          primary: 'back',
          secondary: const ['legs'],
        ),
        // --- Competition upper / press ---
        (
          name: 'Panca piana',
          variants: [
            'Presa media',
            'Presa larga',
            'Presa stretta',
            'Con fermo al petto',
            'Touch and go',
            'Spoto press',
            'Pin press',
            'Board press',
            'Floor press',
            'Con catene',
            'Con bande',
            'Tempo 3-1-1',
          ],
          primary: 'chest',
          secondary: const ['shoulders', 'arms'],
        ),
        (
          name: 'Panca inclinata',
          variants: [
            'Bilanciere',
            'Manubri',
            'Smith machine',
            'Presa neutra',
            'Con pausa',
          ],
          primary: 'chest',
          secondary: const ['shoulders', 'arms'],
        ),
        (
          name: 'Panca declinata',
          variants: [
            'Bilanciere',
            'Manubri',
            'Presa stretta',
            'Con pausa',
          ],
          primary: 'chest',
          secondary: const ['arms'],
        ),
        (
          name: 'Floor press',
          variants: [
            'Bilanciere',
            'Manubri',
            'Presa stretta',
            'Con fermo',
          ],
          primary: 'chest',
          secondary: const ['arms', 'shoulders'],
        ),
        (
          name: 'Military press',
          variants: [
            'In piedi bilanciere',
            'Seduto manubri',
            'Push press',
            'Arnold press',
            'Z press',
          ],
          primary: 'shoulders',
          secondary: const ['arms', 'core'],
        ),
        (
          name: 'Lento avanti',
          variants: [
            'Bilanciere',
            'Manubri alternati',
            'Unilaterale',
            'Con pausa in alto',
          ],
          primary: 'shoulders',
          secondary: const ['arms'],
        ),
        // --- Pull / back ---
        (
          name: 'Trazioni alla sbarra',
          variants: [
            'Presa prona',
            'Presa supina',
            'Presa neutra',
            'Zavorrate',
          ],
          primary: 'back',
          secondary: const ['arms'],
        ),
        (
          name: 'Lat machine',
          variants: [
            'Presa larga',
            'Presa stretta',
            'Presa neutra',
            'Monobraccio',
          ],
          primary: 'back',
          secondary: const ['arms'],
        ),
        (
          name: 'Rematore bilanciere',
          variants: [
            'Pendlay',
            'Yates',
            'Presa inversa',
            'Con fermo',
            'Chest supported',
          ],
          primary: 'back',
          secondary: const ['arms'],
        ),
        (
          name: 'Rematore manubrio',
          variants: [
            'Su panca',
            'A busto libero',
            'Unilaterale',
            'Con pausa',
          ],
          primary: 'back',
          secondary: const ['arms'],
        ),
        (
          name: 'Seal row',
          variants: [
            'Bilanciere',
            'Manubri',
            'Presa prona',
            'Presa neutra',
          ],
          primary: 'back',
          secondary: const ['arms'],
        ),
        (
          name: 'Pulley basso',
          variants: [
            'Impugnatura stretta',
            'Impugnatura larga',
            'Corda',
            'Monobraccio',
          ],
          primary: 'back',
          secondary: const ['arms'],
        ),
        // --- Legs accessories ---
        (
          name: 'Leg press',
          variants: [
            'Piedi alti',
            'Piedi bassi',
            'Presa stretta',
            'Monolaterale',
          ],
          primary: 'legs',
          secondary: const [],
        ),
        (
          name: 'Hack squat',
          variants: [
            'Piedi alti',
            'Piedi bassi',
            'Con pausa',
            'Monolaterale',
          ],
          primary: 'legs',
          secondary: const [],
        ),
        (
          name: 'Belt squat',
          variants: [
            'Libero',
            'Con pausa',
            'Tempo lento',
            'Camminata',
          ],
          primary: 'legs',
          secondary: const [],
        ),
        (
          name: 'Affondi',
          variants: [
            'Camminati',
            'Indietro',
            'Bulgari',
            'Laterali',
          ],
          primary: 'legs',
          secondary: const [],
        ),
        (
          name: 'Step up',
          variants: [
            'Manubri',
            'Bilanciere',
            'Panca alta',
            'Panca bassa',
          ],
          primary: 'legs',
          secondary: const [],
        ),
        (
          name: 'Hip thrust',
          variants: [
            'Bilanciere',
            'Manubrio',
            'Banda elastica',
            'Monolaterale',
          ],
          primary: 'legs',
          secondary: const ['core'],
        ),
        (
          name: 'Glute bridge',
          variants: [
            'Bilanciere',
            'A corpo libero',
            'Con fermo',
            'Monolaterale',
          ],
          primary: 'legs',
          secondary: const ['core'],
        ),
        (
          name: 'Leg curl',
          variants: [
            'Sdraiato',
            'Seduto',
            'Nordic curl',
            'Monolaterale',
          ],
          primary: 'legs',
          secondary: const [],
        ),
        (
          name: 'Leg extension',
          variants: [
            'Seduto',
            'Monolaterale',
            'Con fermo in alto',
            'Tempo lento',
          ],
          primary: 'legs',
          secondary: const [],
        ),
        (
          name: 'Calf raise',
          variants: [
            'In piedi',
            'Seduto',
            'Leg press calf',
            'Monolaterale',
          ],
          primary: 'legs',
          secondary: const [],
        ),
        // --- Shoulders / arms ---
        (
          name: 'Alzate laterali',
          variants: [
            'Manubri',
            'Cavo',
            'Unilaterali',
            'Parziali',
          ],
          primary: 'shoulders',
          secondary: const [],
        ),
        (
          name: 'Alzate frontali',
          variants: [
            'Manubri',
            'Bilanciere',
            'Disco',
            'Cavo',
          ],
          primary: 'shoulders',
          secondary: const [],
        ),
        (
          name: 'Face pull',
          variants: [
            'Corda alta',
            'Corda bassa',
            'Con extra rotazione',
            'Unilaterale',
          ],
          primary: 'back',
          secondary: const ['shoulders'],
        ),
        (
          name: 'Curl bicipiti',
          variants: [
            'Bilanciere',
            'Manubri alternati',
            'Hammer curl',
            'Panca inclinata',
          ],
          primary: 'arms',
          secondary: const [],
        ),
        (
          name: 'Curl al cavo',
          variants: [
            'Barra dritta',
            'Barra EZ',
            'Corda',
            'Unilaterale',
          ],
          primary: 'arms',
          secondary: const [],
        ),
        (
          name: 'Estensioni tricipiti',
          variants: [
            'French press',
            'Corda al cavo',
            'Overhead manubrio',
            'JM press',
            'Skull crusher',
          ],
          primary: 'arms',
          secondary: const [],
        ),
        (
          name: 'Dip alle parallele',
          variants: [
            'A corpo libero',
            'Zavorrate',
            'Assisted machine',
            'Con pausa',
          ],
          primary: 'chest',
          secondary: const ['arms', 'shoulders'],
        ),
        // --- Core / bracing (powerlifting) ---
        (
          name: 'Core bracing',
          variants: [
            'Plank',
            'Dead bug',
            'Pallof press',
            'Ab wheel',
            'GHD sit-up',
            'Hanging leg raise',
          ],
          primary: 'core',
          secondary: const [],
        ),
      ];

  final mobilityFamilies =
      <
        ({
          String name,
          List<String> variants,
          String? primary,
          List<String> secondary,
        })
      >[
        (
          name: 'Mobilita anca',
          variants: [
            'Transizioni 90/90',
            'Stretch del piccione',
            'Couch stretch',
            'CARs anca',
          ],
          primary: 'legs',
          secondary: const [],
        ),
        (
          name: 'Mobilita caviglia',
          variants: [
            'Knee to wall',
            'Dorsiflessione con banda',
            'Stretch polpaccio',
            'Affondo dinamico caviglia',
          ],
          primary: 'legs',
          secondary: const [],
        ),
        (
          name: 'Mobilita toracica',
          variants: [
            'Open book',
            'Thread the needle',
            'Estensione su foam roller',
            'Rotazioni in quadrupedia',
          ],
          primary: 'back',
          secondary: const ['shoulders'],
        ),
        (
          name: 'Mobilita spalla',
          variants: [
            'Wall slide',
            'Pass through con bastone',
            'Sleeper stretch',
            'CARs spalla',
          ],
          primary: 'shoulders',
          secondary: const [],
        ),
        (
          name: 'Mobilita femorali',
          variants: [
            'Slanci dinamici',
            'Stretch seduto',
            'Jefferson curl leggero',
            'PNF femorali',
          ],
          primary: 'legs',
          secondary: const [],
        ),
        (
          name: 'Mobilita adduttori',
          variants: [
            'Cossack squat',
            'Frog stretch',
            'Rock back adduttori',
            'Affondo laterale dinamico',
          ],
          primary: 'legs',
          secondary: const [],
        ),
        (
          name: 'Attivazione glutei',
          variants: [
            'Clamshell con banda',
            'Monster walk',
            'Glute bridge isometrico',
            'Fire hydrant',
          ],
          primary: 'legs',
          secondary: const [],
        ),
        (
          name: 'Stabilita core',
          variants: [
            'Dead bug',
            'Bird dog',
            'Pallof press',
            'Plank respirato',
          ],
          primary: 'core',
          secondary: const [],
        ),
        (
          name: 'Controllo scapolare',
          variants: [
            'Scap push up',
            'Scap pull up',
            'Y raise prono',
            'Wall angels',
          ],
          primary: 'back',
          secondary: const ['shoulders'],
        ),
        (
          name: 'Riscaldamento totale',
          variants: [
            'World greatest stretch',
            'Inchworm walkout',
            'Deep squat pry',
            'Cat-cow dinamico',
          ],
          primary: null,
          secondary: const [],
        ),
      ];

  for (var i = 0; i < standardFamilies.length; i++) {
    final family = standardFamilies[i];
    addFamily(
      key: 'std_${(i + 1).toString().padLeft(2, '0')}',
      rootName: family.name,
      variants: family.variants,
      isMobility: false,
      primaryMuscleGroup: family.primary,
      secondaryMuscleGroups: family.secondary,
    );
  }

  for (var i = 0; i < mobilityFamilies.length; i++) {
    final family = mobilityFamilies[i];
    addFamily(
      key: 'mob_${(i + 1).toString().padLeft(2, '0')}',
      rootName: family.name,
      variants: family.variants,
      isMobility: true,
      primaryMuscleGroup: family.primary,
      secondaryMuscleGroups: family.secondary,
    );
  }

  return items;
}

/// Number of nodes produced by [buildDefaultExerciseCatalogJson] (roots + variants).
int defaultExerciseCatalogNodeCount() =>
    buildDefaultExerciseCatalogJson().length;
