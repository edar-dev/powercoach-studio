import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:powercoach_studio/core/storage/offline_local_store.dart';
import 'package:powercoach_studio/core/sync/offline_repository_support.dart';
import 'package:powercoach_studio/core/theme/stitch_m3_theme.dart';
import 'package:powercoach_studio/features/customers/data/customer_maximal_repository.dart';
import 'package:powercoach_studio/features/customers/data/customer_measurement_repository.dart';
import 'package:powercoach_studio/features/customers/data/models/customer_measurement.dart';
import 'package:powercoach_studio/features/customers/presentation/widgets/customer_detail_maximals_tab.dart';
import 'package:powercoach_studio/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_path_provider_platform.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late CustomerMeasurementRepository measurementRepo;
  late CustomerMaximalRepository maximalRepo;
  var reloadCount = 0;

  setUpAll(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    PathProviderPlatform.instance = FakePathProviderPlatform(
      prefix: 'powercoach_customer_detail_maximals_tab_test_',
    );
  });

  setUp(() async {
    await OfflineLocalStore.instance.clear();
    final offline = OfflineRepositorySupport();
    measurementRepo = CustomerMeasurementRepository(offline: offline);
    maximalRepo = CustomerMaximalRepository(offline: offline);
    reloadCount = 0;
  });

  Future<void> allowDriftWork(WidgetTester tester) async {
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
  }

  Future<void> pumpTab(
    WidgetTester tester, {
    required List<CustomerMeasurement> measurements,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: StitchM3Theme.dark,
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: CustomerDetailMaximalsTab(
            customerId: 'c1',
            measurements: measurements,
            measurementRepository: measurementRepo,
            repository: maximalRepo,
            onReloadMeasurements: () => reloadCount++,
          ),
        ),
      ),
    );
    await allowDriftWork(tester);
    await tester.pumpAndSettle();
  }

  testWidgets('shows soft empty SBD cards and custom empty state',
      (tester) async {
    await pumpTab(tester, measurements: const []);

    expect(find.text('Main lifts'), findsOneWidget);
    expect(find.text('From measurements'), findsOneWidget);
    expect(find.text('Custom'), findsOneWidget);
    expect(find.text('— kg'), findsNWidgets(3));
    expect(find.text('No record yet'), findsNWidgets(3));
    expect(find.text('Set from measurements'), findsNWidgets(3));
    expect(find.text('No custom exercises yet'), findsOneWidget);
    expect(
      find.textContaining(
        'Main maximals come from measurements',
        skipOffstage: false,
      ),
      findsOneWidget,
    );
  });

  testWidgets('renders measurement SBD values and custom maximals',
      (tester) async {
    late CustomerMeasurement measurement;
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(() async {
      measurement = await measurementRepo.create('c1', {
        'measurementDate':
            CustomerMeasurement.toDateString(DateTime(2025, 1, 15)),
        'squat1RM': 180.0,
        'benchPress1RM': 140.0,
        'deadlift1RM': 220.0,
      });
      await maximalRepo.create('c1', {
        'label': 'Military press',
        'weightKg': 60.0,
      });
    });

    await pumpTab(tester, measurements: [measurement]);

    expect(find.text('180 kg'), findsOneWidget);
    expect(find.text('140 kg'), findsOneWidget);
    expect(find.text('220 kg'), findsOneWidget);
    expect(find.text('Military press'), findsOneWidget);
    expect(find.text('60 kg'), findsOneWidget);
    expect(find.text('Add maximal'), findsOneWidget);
  });
}
