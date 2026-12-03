/// Canonical GoRouter paths for full-page features.
///
/// Every important screen must have a dedicated top-level path (see
/// `.cursor/rules/15-dedicated-routes.mdc`). Prefer these constants over
/// string literals when navigating or linking.
///
/// Removed surfaces (gym hub, plan-diff, coach stats, release notes) keep
/// legacy URL redirects in [resolveAppRouteRedirect] / [buildAppRoutes] only —
/// do not reintroduce path constants for those destinations.
abstract final class AppPaths {
  /// Coach hub / Today — authenticated back & Home fallback.
  static const dashboard = '/dashboard';

  /// Calendar nested under Today (shell branch 0).
  static const calendar = '/dashboard/calendar';

  static const customers = '/customers';

  static const customersNew = '/customers/new';

  static const workoutBuilder = '/workouts/builder';

  static const workoutDiary = '/workouts/diary';

  static const exerciseLibrary = '/exercise-library';

  static const subscription = '/subscription';

  /// Public coach calculators hub (also usable while authenticated).
  static const tools = '/tools';

  static const toolsMeetOpener = '/tools/meet-opener';

  static const toolsAttemptPlanner = '/tools/attempt-planner';

  static const toolsMeetTotal = '/tools/meet-total';

  static const toolsPointsCompare = '/tools/points-compare';

  static const toolsStrengthStandards = '/tools/strength-standards';

  static const toolsPeaking = '/tools/peaking';

  static const toolsWeightCut = '/tools/weight-cut';

  static const toolsMeetSetup = '/tools/meet-setup';

  static const toolsEquippedRaw = '/tools/equipped-raw';

  static const toolsMeetTimer = '/tools/meet-timer';

  static const toolsProgression = '/tools/progression';

  static const toolsWeeklyVolume = '/tools/weekly-volume';

  static const toolsOneRm = '/tools/one-rm';

  static const toolsOneRmFormulas = '/tools/one-rm-formulas';

  static const toolsLoad = '/tools/load';

  static const toolsRpeTable = '/tools/rpe-table';

  static const toolsPoints = '/tools/points';

  static const toolsPointsTarget = '/tools/points-target';

  static const toolsWarmup = '/tools/warmup';

  static const toolsBarConvert = '/tools/bar-convert';

  static const toolsPlates = '/tools/plates';

  static const toolsTempoDensity = '/tools/tempo-density';

  static const toolsBodyComp = '/tools/body-comp';

  static const toolsRestTimer = '/tools/rest-timer';

  /// Legacy nested path; kept for redirects and external bookmarks.
  static const subscriptionLegacy = '/settings/subscription';

  static const settings = '/settings';

  /// Personal info (canonical destination for legacy `/profile`).
  static const personalInfo = '/settings/personal-info';

  /// PDF brand kit (studio name, accent, logo, disclaimer).
  static const pdfBrand = '/settings/pdf-brand';

  /// Local data health scan and safe preference orphan repair.
  static const dataHealth = '/settings/data-health';

  /// UI localization (language + format preview).
  static const localization = '/settings/localization';
}
