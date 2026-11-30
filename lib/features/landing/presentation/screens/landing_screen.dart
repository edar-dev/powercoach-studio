import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:powercoach_studio/core/auth/supabase_bootstrap.dart';
import 'package:powercoach_studio/core/routing/app_paths.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/analytics/product_analytics.dart';
import '../../../../core/routing/app_navigation.dart';
import '../../../../l10n/app_localizations.dart';
import '../landing_colors.dart';
import '../widgets/landing_cta_section.dart';
import '../widgets/landing_faq_section.dart';
import '../widgets/landing_features_section.dart';
import '../widgets/landing_footer_section.dart';
import '../widgets/landing_hero_section.dart';
import '../widgets/landing_how_it_works_section.dart';
import '../widgets/landing_pricing_section.dart';
import '../widgets/landing_pwa_hint_section.dart';
import '../widgets/landing_screen_app_bar.dart';
import '../widgets/landing_tools_section.dart';

/// Landing page: dark Stitch redesign — hero, features, pricing, FAQ, CTA.
class LandingScreen extends StatefulWidget {
  const LandingScreen({super.key});

  @override
  State<LandingScreen> createState() => _LandingScreenState();
}

class _LandingScreenState extends State<LandingScreen> {
  final GlobalKey _featuresKey = GlobalKey();
  final GlobalKey _phasesKey = GlobalKey();
  final GlobalKey _pricingKey = GlobalKey();
  StreamSubscription<dynamic>? _authSubscription;
  int _deferredSectionsStage = 0;
  bool _isLoggedIn = false;

  @override
  void initState() {
    super.initState();
    _isLoggedIn = SupabaseBootstrap.currentUser != null;
    _bindAuthState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_revealDeferredSections());
    });
  }

  Future<void> _revealDeferredSections() async {
    for (var stage = 1; stage <= 7; stage++) {
      if (!mounted) return;
      await Future<void>.delayed(const Duration(milliseconds: 16));
      if (!mounted) return;
      setState(() {
        _deferredSectionsStage = stage;
      });
    }
  }

  Future<void> _bindAuthState() async {
    await SupabaseBootstrap.ensureInitialized();
    if (!mounted) return;
    final initialLoggedIn = SupabaseBootstrap.currentUser != null;
    if (initialLoggedIn != _isLoggedIn) {
      setState(() {
        _isLoggedIn = initialLoggedIn;
      });
    }
    try {
      final stream = Supabase.instance.client.auth.onAuthStateChange;
      _authSubscription = stream.listen((_) {
        if (!mounted) return;
        final nextLoggedIn = SupabaseBootstrap.currentUser != null;
        if (nextLoggedIn == _isLoggedIn) return;
        setState(() {
          _isLoggedIn = nextLoggedIn;
        });
      });
    } catch (_) {
      // Ignore when auth is not ready yet.
    }
  }

  void _scrollTo(GlobalKey key) {
    final ctx = key.currentContext;
    if (ctx == null) return;
    Scrollable.ensureVisible(
      ctx,
      alignment: 0.08,
      duration: const Duration(milliseconds: 500),
      curve: Curves.easeInOut,
    );
  }

  void _navigateStartFree({String cta = 'start_free'}) {
    ProductAnalytics.landingCtaClicked(cta: cta);
    HapticFeedback.mediumImpact();
    if (_isLoggedIn) {
      navigateTo(context, AppPaths.customers);
    } else {
      navigateTo(context, '/login');
    }
  }

  void _navigateUpgradePro() {
    ProductAnalytics.landingCtaClicked(cta: 'pricing_pro');
    HapticFeedback.mediumImpact();
    if (_isLoggedIn) {
      navigateTo(context, AppPaths.subscription);
    } else {
      navigateTo(context, '/login');
    }
  }

  void _onNavLibrary() {
    HapticFeedback.mediumImpact();
    if (_isLoggedIn) {
      navigateTo(context, AppPaths.exerciseLibrary);
    } else {
      _scrollTo(_featuresKey);
    }
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isLoggedIn = _isLoggedIn;

    return Scaffold(
      backgroundColor: LandingColors.bg,
      appBar: LandingScreenAppBar(
        isLoggedIn: isLoggedIn,
        onScrollToFeatures: () {
          HapticFeedback.mediumImpact();
          _scrollTo(_featuresKey);
        },
        onScrollToLibrary: _onNavLibrary,
        onScrollToPhases: () {
          HapticFeedback.mediumImpact();
          _scrollTo(_phasesKey);
        },
        onScrollToPricing: () {
          HapticFeedback.mediumImpact();
          _scrollTo(_pricingKey);
        },
      ),
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: LandingHeroSection(
              titlePrefix: l10n.landingTitlePrefix,
              titleSuffix: l10n.landingTitleSuffix,
              leadBefore: l10n.landingHeroLeadBefore,
              leadEmphasis: l10n.landingHeroLeadEmphasis,
              leadAfter: l10n.landingHeroLeadAfter,
              supporting: l10n.landingHeroSupporting,
              ctaPrimary: isLoggedIn
                  ? l10n.landingCtaSectionButtonLoggedIn
                  : l10n.landingCtaStartFreeNoCard,
              ctaSecondary: l10n.landingCtaSeePricingDemo,
              trustExercises: l10n.landingTrustExercises,
              trustOffline: l10n.landingTrustOffline,
              trustExport: l10n.landingTrustExport,
              previewEditorLabel: l10n.landingPreviewEditorLabel,
              onPrimary: () {
                ProductAnalytics.landingCtaClicked(cta: 'hero_primary');
                HapticFeedback.mediumImpact();
                if (isLoggedIn) {
                  navigateTo(context, AppPaths.dashboard);
                } else {
                  navigateTo(context, '/login');
                }
              },
              onSecondary: () {
                ProductAnalytics.landingCtaClicked(cta: 'hero_secondary');
                HapticFeedback.mediumImpact();
                _scrollTo(_pricingKey);
              },
            ),
          ),
          if (_deferredSectionsStage >= 1)
            SliverToBoxAdapter(
              key: _featuresKey,
              child: LandingFeaturesSection(l10n: l10n),
            ),
          if (_deferredSectionsStage >= 2)
            SliverToBoxAdapter(
              child: LandingToolsSection(l10n: l10n),
            ),
          if (_deferredSectionsStage >= 3)
            SliverToBoxAdapter(
              key: _phasesKey,
              child: LandingHowItWorksSection(
                l10n: l10n,
                onPrimary: () => _navigateStartFree(cta: 'how_primary'),
                onSecondary: _onNavLibrary,
              ),
            ),
          if (_deferredSectionsStage >= 4)
            SliverToBoxAdapter(
              key: _pricingKey,
              child: LandingPricingSection(
                l10n: l10n,
                isLoggedIn: isLoggedIn,
                onStartFree: () => _navigateStartFree(cta: 'pricing_free'),
                onUpgradePro: _navigateUpgradePro,
              ),
            ),
          if (_deferredSectionsStage >= 5)
            SliverToBoxAdapter(
              child: LandingFaqSection(l10n: l10n),
            ),
          if (_deferredSectionsStage >= 6)
            SliverToBoxAdapter(
              child: LandingCtaSection(
                title: l10n.landingCtaSectionTitle,
                subtext: isLoggedIn
                    ? l10n.landingCtaSectionSubtextLoggedIn
                    : l10n.landingCtaSectionSubtext,
                buttonLabel: isLoggedIn
                    ? l10n.landingPricingProCtaLoggedIn
                    : l10n.landingCtaCreateAccount,
                footnote: isLoggedIn ? null : l10n.landingCtaFootnote,
                onCta: () {
                  if (isLoggedIn) {
                    ProductAnalytics.landingCtaClicked(cta: 'bottom_cta');
                    navigateTo(context, AppPaths.subscription);
                  } else {
                    _navigateStartFree(cta: 'bottom_cta');
                  }
                },
              ),
            )
          else
            const SliverToBoxAdapter(
              child: SizedBox(height: 24),
            ),
          if (_deferredSectionsStage >= 7) ...[
            SliverToBoxAdapter(child: LandingPwaHintSection(l10n: l10n)),
            SliverToBoxAdapter(child: LandingFooterSection(l10n: l10n)),
          ],
          const SliverToBoxAdapter(child: SizedBox(height: 24)),
        ],
      ),
    );
  }
}
