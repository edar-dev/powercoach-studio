import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:powercoach_studio/core/auth/supabase_bootstrap.dart';
import 'package:powercoach_studio/core/billing/entitlement_refresh_coordinator.dart';
import 'package:powercoach_studio/core/billing/entitlement_repository.dart';
import 'package:powercoach_studio/core/backup/cloud_snapshot_scheduler.dart';
import 'package:powercoach_studio/core/backup/web_persistence_coordinator.dart';
import 'package:powercoach_studio/core/remote/coach_entities_sync_coordinator.dart';
import 'package:powercoach_studio/core/locale/app_locale_controller.dart';
import 'package:powercoach_studio/core/notifications/calendar_reminder_scheduler.dart';
import 'package:powercoach_studio/core/notifications/notification_scheduler_service.dart';
import 'package:powercoach_studio/core/analytics/posthog_bootstrap.dart';
import 'package:powercoach_studio/core/monitoring/sentry_release.dart';
import 'package:powercoach_studio/core/platform/app_env_loader.dart';
import 'package:powercoach_studio/core/platform/sqlite_android_workaround.dart';
import 'package:powercoach_studio/core/platform/web_url_strategy.dart';
import 'package:powercoach_studio/core/routing/go_router_config.dart';
import 'package:powercoach_studio/features/coach_tools/data/coach_tools_prefs_store.dart';
import 'package:powercoach_studio/features/settings/data/maximal_weight_rounding_controller.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

import 'app.dart';

Future<void> main() async {
  configureWebUrlStrategy();
  // Imported for side effect: sets GoRouter.optionURLReflectsImperativeAPIs.
  assert(goRouterOptionsConfigured);
  final startupWatch = Stopwatch()..start();
  WidgetsFlutterBinding.ensureInitialized();
  configureAppRouter();
  _installDebugFrameTimingProbe();
  try {
    await loadAppEnv();
    _logStartupStep('dotenv.load completed', startupWatch);
  } catch (_) {
    debugPrint('powercoach-studio: $appEnvAssetPath not found; Supabase may not work.');
    _logStartupStep('dotenv.load skipped (missing $appEnvAssetPath)', startupWatch);
  }

  // Web PostHog: consent-gated init (see bootstrapWithConsent in _initializeApp).
  PostHogBootstrap.bindRouter(appGoRouter);
  _logStartupStep('PostHog router registered', startupWatch);

  final dsn = dotenv.env['SENTRY_DSN']?.trim();
  final useSentry = kReleaseMode && (dsn != null && dsn.isNotEmpty);

  if (useSentry) {
    _logStartupStep('Sentry init start', startupWatch);
    SentryWidgetsFlutterBinding.ensureInitialized();
    await SentryFlutter.init(
      (options) {
        options.dsn = dsn;
        options.tracesSampleRate = 1.0;
        options.enableAutoNativeBreadcrumbs = true;
        options.attachScreenshot = true;
        options.sendDefaultPii = false;
        // Release-only init: default production so missing env does not land
        // prod crashes under "development". Local release tests should set
        // SENTRY_ENVIRONMENT=development in .env.
        final env = dotenv.env['SENTRY_ENVIRONMENT']?.trim();
        options.environment =
            (env != null && env.isNotEmpty) ? env : 'production';
        options.release = SentryReleaseInfo.release;
        options.dist = SentryReleaseInfo.dist;
      },
      appRunner: () {
        _logStartupStep('Sentry appRunner invoked', startupWatch);
        _runApp(wrapWithSentry: true);
      },
    );
  } else {
    if (kDebugMode) {
      debugPrint('powercoach-studio: Sentry disabled in debug mode.');
    } else if (kProfileMode) {
      debugPrint('powercoach-studio: Sentry disabled in profile mode.');
    } else {
      debugPrint('powercoach-studio: SENTRY_DSN not set; Sentry disabled.');
    }
    _runApp(wrapWithSentry: false);
    _logStartupStep('runApp invoked (no sentry)', startupWatch);
  }
}

void _runApp({required bool wrapWithSentry}) {
  if (wrapWithSentry) {
    runApp(SentryWidget(child: const _BootstrapApp()));
  } else {
    runApp(const _BootstrapApp());
  }
}

class _BootstrapApp extends StatefulWidget {
  const _BootstrapApp();

  @override
  State<_BootstrapApp> createState() => _BootstrapAppState();
}

class _BootstrapAppState extends State<_BootstrapApp> with WidgetsBindingObserver {
  bool _ready = false;
  String? _error;
  final Stopwatch _bootstrapWatch = Stopwatch();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _bootstrapWatch.start();
    _logStartupStep('bootstrap widget initState', _bootstrapWatch);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _logStartupStep('first frame rendered (bootstrap)', _bootstrapWatch);
      _initializeApp();
    });
  }

  Future<void> _initializeApp() async {
    try {
      _logStartupStep('bootstrap init start', _bootstrapWatch);
      await applySqliteAndroidWorkaroundIfNeeded();
      _logStartupStep('sqlite workaround step completed', _bootstrapWatch);

      final supabaseUrl = dotenv.env['SUPABASE_URL']?.trim() ?? '';
      final supabaseAnonKey = dotenv.env['SUPABASE_ANON_KEY']?.trim() ?? '';
      SupabaseBootstrap.configure(
        url: supabaseUrl,
        anonKey: supabaseAnonKey,
      );
      // PostHog init only after consent (EU); no-op off-web / without key.
      await PostHogBootstrap.bootstrapWithConsent(appGoRouter);
      _logStartupStep('PostHog consent bootstrap completed', _bootstrapWatch);

      if (supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty) {
        await SupabaseBootstrap.ensureInitialized();
        _logStartupStep('Supabase init completed', _bootstrapWatch);
        PostHogBootstrap.bindAuthIdentity();
        EntitlementRefreshCoordinator.instance.start();
        WebPersistenceCoordinator.instance.start();
        CoachEntitiesSyncCoordinator.instance.start();
        if (SupabaseBootstrap.currentUser != null) {
          unawaited(EntitlementRepository.instance.refresh());
        }
      } else {
        SupabaseBootstrap.markAuthReadyWithoutSupabase();
        _logStartupStep(
          'Supabase init unavailable (missing env)',
          _bootstrapWatch,
        );
      }

      await AppLocaleController.instance.load();
      _logStartupStep('locale controller loaded', _bootstrapWatch);

      await MaximalWeightRoundingController.instance.load();
      _logStartupStep('maximal weight rounding loaded', _bootstrapWatch);

      await CoachToolsPrefsStore.instance.load();
      _logStartupStep('coach tools prefs loaded', _bootstrapWatch);

      await NotificationSchedulerService.instance.ensureInitialized();
      await NotificationSchedulerService.instance.syncWithNotificationPreference();
      await CalendarReminderScheduler.instance.rescheduleUpcoming();
      _logStartupStep('local notifications synced', _bootstrapWatch);

      if (!mounted) return;
      setState(() {
        _ready = true;
      });
      _logStartupStep('bootstrap ready=true', _bootstrapWatch);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
      });
      _logStartupStep('bootstrap error: $e', _bootstrapWatch);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(CalendarReminderScheduler.instance.rescheduleUpcoming());
      EntitlementRefreshCoordinator.instance.onAppResumed();
      CoachEntitiesSyncCoordinator.instance.onAppResumed();
      // Pull newer cloud snapshots so pins/recents from other devices land
      // without requiring a fresh sign-in (watermark-gated).
      unawaited(WebPersistenceCoordinator.instance.pullCloudSync());
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached) {
      unawaited(CloudSnapshotScheduler.instance.flushNow());
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_ready) return const PowerCoachStudioApp();

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: Center(
          child: _error == null
              ? const CircularProgressIndicator()
              : Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    'Startup error: $_error',
                    textAlign: TextAlign.center,
                  ),
                ),
        ),
      ),
    );
  }
}

void _logStartupStep(String label, Stopwatch watch) {
  if (kReleaseMode) return;
  final elapsedMs = watch.elapsedMilliseconds;
  final previousMs = _startupLastElapsedByWatch[watch] ?? 0;
  _startupLastElapsedByWatch[watch] = elapsedMs;
  final deltaMs = elapsedMs - previousMs;
  debugPrint('powercoach-startup: ${elapsedMs}ms (+${deltaMs}ms) - $label');
}

final Map<Stopwatch, int> _startupLastElapsedByWatch = <Stopwatch, int>{};

void _installDebugFrameTimingProbe() {
  if (!kDebugMode) return;

  const sampleFrames = 120;
  const frameBudgetMs = 16;
  var observedFrames = 0;
  var slowBuildFrames = 0;
  var slowRasterFrames = 0;

  late final TimingsCallback callback;
  callback = (timings) {
    for (final timing in timings) {
      observedFrames++;
      final buildMs = timing.buildDuration.inMilliseconds;
      final rasterMs = timing.rasterDuration.inMilliseconds;
      if (buildMs > frameBudgetMs) {
        slowBuildFrames++;
      }
      if (rasterMs > frameBudgetMs) {
        slowRasterFrames++;
      }

      if (observedFrames >= sampleFrames) {
        SchedulerBinding.instance.removeTimingsCallback(callback);
        debugPrint(
          'powercoach-startup-frame-probe: sampled=$observedFrames, '
          'slowBuild=$slowBuildFrames, slowRaster=$slowRasterFrames',
        );
        break;
      }
    }
  };

  SchedulerBinding.instance.addTimingsCallback(callback);
}
