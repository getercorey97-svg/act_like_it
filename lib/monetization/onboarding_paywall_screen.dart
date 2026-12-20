import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../auth/auth_service.dart';
import '../auth/nda_tester_gate.dart';
import '../dashboard_marquee.dart';
import '../legal/legal_documents_screen.dart';
import '../platform/cross_platform_runtime.dart';
import '../platform/pending_room_invite_controller.dart';
import '../ui/brand_logo.dart';
import 'paywall_placeholder_service.dart';

/// Day-0 3-Screen Multi-Page Pre-Launch Onboarding Paywall.
///
/// Shown ONCE after first-time onboarding ONLY for organic non-VIP accounts
/// (`!AuthService.instance.hasFullPaywallBypass && !AuthService.instance.isVipUnlimitedActive`)
/// and NEVER for players joining via a `?room=` multiplayer invite link.
class OnboardingPaywallScreen extends StatefulWidget {
  const OnboardingPaywallScreen({super.key});

  static const String _kSeenPrefix = 'act_like_it_onboarding_paywall_seen_v1_';

  /// Determines whether the current user should see the Day-0 Onboarding Paywall.
  static Future<bool> shouldShowForCurrentUser() async {
    final auth = AuthService.instance;
    if (auth.hasFullPaywallBypass || auth.isVipUnlimitedActive) {
      return false;
    }
    if (PendingRoomInviteController.instance.hasPendingInvite ||
        CrossPlatformRuntime.hasPendingDeepLinkRoom ||
        (OfficialClosedAlphaNdaGateWrapper.pendingDeepLinkRoomCode != null &&
            OfficialClosedAlphaNdaGateWrapper.pendingDeepLinkRoomCode!
                .trim()
                .isNotEmpty)) {
      return false;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final uid = auth.currentProfile?.userId ?? 'anonymous';
      return prefs.getBool('$_kSeenPrefix$uid') != true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> markSeenForCurrentUser() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final uid = AuthService.instance.currentProfile?.userId ?? 'anonymous';
      await prefs.setBool('$_kSeenPrefix$uid', true);
    } catch (_) {}
  }

  @override
  State<OnboardingPaywallScreen> createState() =>
      _OnboardingPaywallScreenState();
}

class _OnboardingPaywallScreenState extends State<OnboardingPaywallScreen> {
  final PageController _pageController = PageController();
  int _pageIndex = 0;
  bool _enableFourteenDayTrial = true;
  String _selectedProductId = 'actlikeit_vip_annual';

  @override
  void initState() {
    super.initState();
    OnboardingPaywallScreen.markSeenForCurrentUser();
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _goToDashboard() async {
    HapticFeedback.mediumImpact();
    await OnboardingPaywallScreen.markSeenForCurrentUser();
    if (!mounted) return;
    await Navigator.of(context).pushReplacement<void, void>(
      MaterialPageRoute<void>(
        builder: (_) => const EscaladeVipDashboardScreen(),
      ),
    );
  }

  Future<void> _nextPage() async {
    HapticFeedback.selectionClick();
    if (_pageIndex < 2) {
      await _pageController.nextPage(
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    } else {
      final unlocked = await PaywallPlaceholderService.instance
          .requestPlaceholderPurchase(
        context,
        productId: _selectedProductId,
        surface: 'onboarding_paywall_day0',
      );
      if (unlocked && mounted) {
        await _goToDashboard();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF07090E),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Top bar with step dots and discreet Skip / Free Starter button
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 14, 6),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0x26FFD700),
                      borderRadius: BorderRadius.circular(99),
                      border: Border.all(color: const Color(0xFFFFD700)),
                    ),
                    child: Text(
                      'VIP STUDIO PASS · STEP ${_pageIndex + 1}/3',
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFFFFD700),
                      ),
                    ),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: _goToDashboard,
                    child: const Text(
                      'FREE STARTER',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF94A3B8),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            // Progress dots
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
              child: Row(
                children: List<Widget>.generate(3, (i) {
                  final active = i == _pageIndex;
                  return Expanded(
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      height: 4,
                      margin: EdgeInsets.only(right: i < 2 ? 6 : 0),
                      decoration: BoxDecoration(
                        color: active
                            ? const Color(0xFFFFD700)
                            : const Color(0xFF1E293B),
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  );
                }),
              ),
            ),
            Expanded(
              child: PageView(
                controller: _pageController,
                onPageChanged: (idx) => setState(() => _pageIndex = idx),
                children: <Widget>[
                  _buildPageOneValue(),
                  _buildPageTwoTrialTimeline(),
                  _buildPageThreeOfferCards(),
                ],
              ),
            ),
            // Bottom action footer
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFFFD700),
                      foregroundColor: const Color(0xFF07090E),
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: _nextPage,
                    icon: Icon(
                      _pageIndex < 2
                          ? Icons.arrow_forward_rounded
                          : Icons.workspace_premium_rounded,
                    ),
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        _pageIndex < 2
                            ? 'CONTINUE'
                            : (_enableFourteenDayTrial &&
                                    _selectedProductId ==
                                        'actlikeit_vip_annual'
                                ? 'PREVIEW 14-DAY FREE TRIAL (PLACEHOLDER)'
                                : 'PREVIEW VIP PLAN (PLACEHOLDER)'),
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextButton(
                          onPressed: _goToDashboard,
                          child: const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              'Continue with Free Starter Pass',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFFF5DEB3),
                              ),
                            ),
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () async {
                          final ok = await PaywallPlaceholderService.instance
                              .showRedeemPromoCodeDialog(context);
                          if (ok && mounted) {
                            await _goToDashboard();
                          }
                        },
                        child: const FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            'Have a VIP / Promo Code?',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF0CB6D4),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      GestureDetector(
                        onTap: () => LegalDocumentsScreen.open(
                          context,
                          type: LegalDocumentType.privacyPolicy,
                        ),
                        child: const Text(
                          'Privacy Policy',
                          style: TextStyle(
                            fontSize: 11,
                            color: Color(0xFF64748B),
                            decoration: TextDecoration.underline,
                          ),
                        ),
                      ),
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 10),
                        child: Text(
                          '·',
                          style: TextStyle(color: Color(0xFF64748B)),
                        ),
                      ),
                      GestureDetector(
                        onTap: () => LegalDocumentsScreen.open(
                          context,
                          type: LegalDocumentType.termsOfService,
                        ),
                        child: const Text(
                          'Terms of Service',
                          style: TextStyle(
                            fontSize: 11,
                            color: Color(0xFF64748B),
                            decoration: TextDecoration.underline,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPageOneValue() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 10, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Center(
            child: ActLikeItBrandLogo(
              height: 92,
              compact: true,
              enableHero: false,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'STEP INTO THE SPOTLIGHT',
            textAlign: TextAlign.center,
            style: GoogleFonts.cinzel(
              fontSize: 22,
              fontWeight: FontWeight.w900,
              color: const Color(0xFFFFD700),
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Unlock the complete Hollywood Soundstage with our 3-Judge Virtual Academy AI Panel and every iconic parody vault.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              color: Color(0xFFCBD5E1),
              height: 1.45,
            ),
          ),
          const SizedBox(height: 18),
          _benefitCard(
            icon: Icons.auto_awesome_rounded,
            accent: const Color(0xFFFFD700),
            title: 'Unlimited AI Director Judging',
            subtitle:
                'Full 4-channel facial, vocal, line-accuracy & millisecond receipt scorecards on every take.',
          ),
          _benefitCard(
            icon: Icons.movie_creation_rounded,
            accent: const Color(0xFF0CB6D4),
            title: 'All 35 Story Episodes & 90+ Vault Scenes',
            subtitle:
                'Binge HOLLYWOOD RISE Season 1, unlock 18+ Midnight Speakeasy, and craft custom Writer\'s Room scripts.',
          ),
          _benefitCard(
            icon: Icons.hd_rounded,
            accent: const Color(0xFFE11342),
            title: '4K Watermark-Free Premiere Reels',
            subtitle:
                'Export clean vertical reels and Golden Scorecards ready for TikTok, Reels & YouTube Shorts.',
          ),
        ],
      ),
    );
  }

  Widget _buildPageTwoTrialTimeline() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'HOW YOUR 14-DAY FREE TRIAL WORKS',
            textAlign: TextAlign.center,
            style: GoogleFonts.cinzel(
              fontSize: 20,
              fontWeight: FontWeight.w900,
              color: const Color(0xFFFFD700),
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Zero surprise charges. During pre-launch testing, store checkout is disabled so you can explore the full Free Starter Pass risk-free.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5,
              color: Color(0xFFCBD5E1),
              height: 1.45,
            ),
          ),
          const SizedBox(height: 20),
          _timelineStep(
            step: 'TODAY',
            accent: const Color(0xFF10B981),
            title: 'Full Studio Access Unlocked',
            detail:
                'Enjoy unlimited AI Director judging, Story Mode bingeing, all Scene Vaults, and clean 4K exports.',
          ),
          _timelineStep(
            step: 'DAY 12',
            accent: const Color(0xFF0CB6D4),
            title: 'Friendly Heads-Up Reminder',
            detail:
                'When official launch checkout goes live, you receive a clear reminder before any renewal.',
          ),
          _timelineStep(
            step: 'DAY 14',
            accent: const Color(0xFFFFD700),
            title: 'Cancel Anytime in 1 Tap',
            detail:
                'Keep VIP Studio Pass at \$39.99/yr (SAVE 52%) or drop back to the Free Starter Pass with 50 starter tokens.',
          ),
        ],
      ),
    );
  }

  Widget _buildPageThreeOfferCards() {
    final annual = PaywallPlaceholderService.instance
        .resolveProduct('actlikeit_vip_annual');
    final monthly = PaywallPlaceholderService.instance
        .resolveProduct('actlikeit_vip_monthly');
    final lifetime = PaywallPlaceholderService.instance
        .resolveProduct('actlikeit_lifetime_mogul');

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 10, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'CHOOSE YOUR STUDIO PASS',
            textAlign: TextAlign.center,
            style: GoogleFonts.cinzel(
              fontSize: 20,
              fontWeight: FontWeight.w900,
              color: const Color(0xFFFFD700),
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'PRE-LAUNCH PLACEHOLDER · NO CHARGE OCCURS TODAY',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: 10,
              fontWeight: FontWeight.w900,
              color: Color(0xFF0CB6D4),
            ),
          ),
          const SizedBox(height: 14),
          // Interactive 14-Day Free Trial Toggle
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFF0F1524),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: _enableFourteenDayTrial
                    ? const Color(0xFFFFD700)
                    : const Color(0xFF334155),
              ),
            ),
            child: Row(
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Enable 14-Day Free Trial',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                      Text(
                        'Highlights VIP Annual Pass (SAVE 52%)',
                        style: TextStyle(
                          fontSize: 11,
                          color: Color(0xFF94A3B8),
                        ),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: _enableFourteenDayTrial,
                  activeThumbColor: const Color(0xFFFFD700),
                  onChanged: (val) {
                    HapticFeedback.selectionClick();
                    setState(() {
                      _enableFourteenDayTrial = val;
                      if (val) {
                        _selectedProductId = 'actlikeit_vip_annual';
                      }
                    });
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _planCard(annual),
          const SizedBox(height: 10),
          _planCard(monthly),
          const SizedBox(height: 10),
          _planCard(lifetime),
        ],
      ),
    );
  }

  Widget _benefitCard({
    required IconData icon,
    required Color accent,
    required String title,
    required String subtitle,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF0E1320),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent.withValues(alpha: 0.45)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: accent, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF94A3B8),
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _timelineStep({
    required String step,
    required Color accent,
    required String title,
    required String detail,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF0E1320),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent.withValues(alpha: 0.55)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 64,
            padding: const EdgeInsets.symmetric(vertical: 6),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: accent),
            ),
            child: Text(
              step,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 10.5,
                fontWeight: FontWeight.w900,
                color: accent,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  detail,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF94A3B8),
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _planCard(PaywallPlaceholderProduct product) {
    final bool selected = _selectedProductId == product.productId;
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() {
          _selectedProductId = product.productId;
          _enableFourteenDayTrial =
              product.productId == 'actlikeit_vip_annual';
        });
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF1A160B) : const Color(0xFF0E1320),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? product.accentColor : const Color(0xFF283548),
            width: selected ? 2.0 : 1.2,
          ),
        ),
        child: Row(
          children: [
            Icon(
              selected
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_unchecked_rounded,
              color: selected ? product.accentColor : const Color(0xFF64748B),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          product.title,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        product.priceLabel,
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 13.5,
                          fontWeight: FontWeight.w900,
                          color: product.accentColor,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: product.accentColor.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Text(
                          product.badgeLabel,
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 9.5,
                            fontWeight: FontWeight.w900,
                            color: product.accentColor,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1E293B),
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: const Text(
                          'COMING SOON',
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF94A3B8),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
