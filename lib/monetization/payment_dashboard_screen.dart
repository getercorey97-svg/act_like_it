import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../auth/auth_service.dart';
import '../legal/legal_documents_screen.dart';
import '../main.dart';
import '../qa/qa_overlay.dart';
import '../social/cutting_room_feed.dart';
import '../ui/soundstage_audio_controller.dart';
import 'paywall_placeholder_service.dart';

/// Drop-In Pre-Launch VIP Box Office & Promo Code Redemption Screen
/// (`lib/monetization/payment_dashboard_screen.dart`).
///
/// Security & App-Store Compliance:
/// - ZERO live billing SDKs yet (`purchases_flutter`, Stripe, Google Play Billing, itch.io).
/// - ZERO raw credit card or CVC `TextField` inputs.
/// - Automatic full unlock for Founder Tech-Staff (`isGodModeActive`) and all
///   12 Hidden VIP Testers (`isVipTesterBypass` via `hasFullPaywallBypass`).
/// - Working server-side VIP / Promo Code redemption (`redeem_supporter_code`),
///   Casting Director Duty (+2 free tokens daily), Cloud Entitlement Refresh,
///   and hosted Privacy Policy / Terms of Service links.
typedef PaywallScreen = PaymentDashboardScreen;

class PaymentDashboardScreen extends StatefulWidget {
  final String? highlightProductKey;
  final String? contextBannerText;
  final bool returnOnUnlock;

  const PaymentDashboardScreen({
    super.key,
    this.highlightProductKey,
    this.contextBannerText,
    this.returnOnUnlock = false,
  });

  @override
  State<PaymentDashboardScreen> createState() => _PaymentDashboardScreenState();
}

class _PaymentDashboardScreenState extends State<PaymentDashboardScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final TextEditingController _promoCodeCtrl = TextEditingController();
  bool _isRedeemingCode = false;
  bool _isRefreshing = false;
  String? _promoStatusMessage;
  bool _promoStatusIsError = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    unawaited(
      SoundstageAudioController.instance.enterZone(
        SoundstageZone.boxOfficeStore,
      ),
    );
  }

  @override
  void dispose() {
    _tabController.dispose();
    _promoCodeCtrl.dispose();
    super.dispose();
  }

  Future<void> _handlePlaceholderTap(PaywallPlaceholderProduct product) async {
    final unlocked = await PaywallPlaceholderService.instance
        .requestPlaceholderPurchase(
      context,
      productId: product.productId,
      surface: 'vip_box_office_store',
    );
    if (unlocked && widget.returnOnUnlock && mounted) {
      Navigator.of(context).pop(true);
    }
  }

  Future<void> _handleInlinePromoRedeem() async {
    final code = _promoCodeCtrl.text.trim().toUpperCase();
    if (code.length < 4) {
      setState(() {
        _promoStatusIsError = true;
        _promoStatusMessage =
            'Enter a valid VIP or Promo code (e.g., ALI-VIP30-XXXXXX).';
      });
      return;
    }
    if (!AppConfig.hasCloudSupabase) {
      setState(() {
        _promoStatusIsError = true;
        _promoStatusMessage =
            'Cloud connection required to verify VIP / Promo codes.';
      });
      return;
    }

    HapticFeedback.mediumImpact();
    setState(() {
      _isRedeemingCode = true;
      _promoStatusMessage = null;
      _promoStatusIsError = false;
    });

    try {
      final userId = AuthService.instance.currentProfile?.userId ?? '';
      final dynamic rawResp = await Supabase.instance.client
          .rpc(
            'redeem_supporter_code',
            params: <String, dynamic>{
              'p_user_id': userId,
              'p_code': code,
            },
          )
          .timeout(const Duration(seconds: 8));

      final Map<String, dynamic> resp = rawResp is Map
          ? Map<String, dynamic>.from(rawResp)
          : const <String, dynamic>{};

      if (resp['success'] == true) {
        final rewardType = (resp['reward_type'] ?? 'vip_30d').toString();
        final summary =
            await AuthService.instance.applyRedeemedReward(rewardType);
        unawaited(
          QaTelemetryRepository.instance.submitFeedback(
            bugType: 'PURCHASE_INTENT_TELEMETRY',
            testerNote: 'Promo code redeemed ($rewardType)',
            activeRoute: 'vip_box_office_store',
          ),
        );
        if (!mounted) return;
        _promoCodeCtrl.clear();
        setState(() {
          _promoStatusIsError = false;
          _promoStatusMessage = summary;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFF065F46),
            content: Text(
              '🎟️ $summary',
              style: const TextStyle(
                fontFamily: 'monospace',
                fontWeight: FontWeight.w900,
                color: Colors.white,
              ),
            ),
          ),
        );
        if (widget.returnOnUnlock) {
          Navigator.of(context).pop(true);
        }
      } else {
        setState(() {
          _promoStatusIsError = true;
          _promoStatusMessage = (resp['error'] ??
                  'Invalid, expired, or already-used promo code.')
              .toString();
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _promoStatusIsError = true;
        _promoStatusMessage =
            'Could not verify promo code right now. Please check your connection.';
      });
    } finally {
      if (mounted) {
        setState(() => _isRedeemingCode = false);
      }
    }
  }

  Future<void> _handleRefreshEntitlements() async {
    if (_isRefreshing) return;
    HapticFeedback.selectionClick();
    setState(() => _isRefreshing = true);
    try {
      final msg = await AuthService.instance.refreshEntitlementsFromCloud();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFF0B101B),
          content: Text(
            msg,
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 11.5,
              color: Color(0xFFF5DEB3),
            ),
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isRefreshing = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AuthService.instance,
      builder: (context, _) {
        final auth = AuthService.instance;
        final badge = auth.membershipStatusBadge;
        final bool hasBypass = auth.hasFullPaywallBypass;
        final Color badgeColor = auth.isGodModeActive
            ? const Color(0xFFFFD700)
            : (auth.isVipTesterBypass
                ? const Color(0xFF00FF88)
                : (auth.isVipUnlimitedActive
                    ? const Color(0xFF0CB6D4)
                    : const Color(0xFFF5DEB3)));

        return Scaffold(
          backgroundColor: const Color(0xFF07090E),
          appBar: AppBar(
            backgroundColor: const Color(0xFF07090E),
            iconTheme: const IconThemeData(color: Color(0xFFFFD700)),
            title: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                'VIP BOX OFFICE · PRE-LAUNCH',
                style: GoogleFonts.cinzel(
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                  color: const Color(0xFFFFD700),
                  letterSpacing: 1.0,
                ),
              ),
            ),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: badgeColor.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(99),
                      border: Border.all(color: badgeColor),
                    ),
                    child: Text(
                      auth.aiTokenDisplayLabel,
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                        color: badgeColor,
                      ),
                    ),
                  ),
                ),
              ),
            ],
            bottom: TabBar(
              controller: _tabController,
              indicatorColor: const Color(0xFFFFD700),
              labelColor: const Color(0xFFFFD700),
              unselectedLabelColor: const Color(0xFF94A3B8),
              labelStyle: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 11,
                fontWeight: FontWeight.w900,
              ),
              tabs: const <Tab>[
                Tab(text: '1. PASSES & TOKENS'),
                Tab(text: '2. REDEEM CODE & STATUS'),
              ],
            ),
          ),
          body: SafeArea(
            child: TabBarView(
              controller: _tabController,
              children: <Widget>[
                _buildStoreCatalogTab(auth, badge, badgeColor, hasBypass),
                _buildRedeemAndEntitlementsTab(auth, badge, badgeColor),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildStoreCatalogTab(
    AuthService auth,
    String badge,
    Color badgeColor,
    bool hasBypass,
  ) {
    final highlightedId = widget.highlightProductKey != null
        ? PaywallPlaceholderService.instance
            .resolveProduct(widget.highlightProductKey!)
            .productId
        : null;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 96),
      children: [
        // Membership status header card
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: <Color>[Color(0xFF171324), Color(0xFF0A0E18)],
            ),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: badgeColor, width: 1.6),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: badgeColor.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(99),
                      border: Border.all(color: badgeColor),
                    ),
                    child: Text(
                      badge,
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 10.5,
                        fontWeight: FontWeight.w900,
                        color: badgeColor,
                      ),
                    ),
                  ),
                  const Spacer(),
                  const Text(
                    'PRE-LAUNCH STORE',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF94A3B8),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                hasBypass
                    ? 'BETA TESTER \$0.00 SANDBOX UNLOCK — All VIP Passes, Scene Vaults, 18+ Speakeasy & 4K Watermark-Free Exports are active on this account.'
                    : 'Checkout is opening soon for commercial launch. Tap any item below to preview pricing or redeem an early-access VIP / Promo Code.',
                style: const TextStyle(
                  fontSize: 12.5,
                  height: 1.45,
                  color: Color(0xFFE2E8F0),
                ),
              ),
              if (widget.contextBannerText != null &&
                  widget.contextBannerText!.trim().isNotEmpty) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0x26E11342),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFE11342)),
                  ),
                  child: Text(
                    widget.contextBannerText!,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFFF5DEB3),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Free Earn-to-Play: Casting Director Duty (+2 Free AI Tokens Daily)
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFF0A1624),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFF0CB6D4), width: 1.4),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.theaters_rounded,
                color: Color(0xFF0CB6D4),
                size: 28,
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Casting Director Duty (+2 Free AI Tokens Daily)',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Watch & rate takes in the Cutting Room Floor to earn free AI Tokens every day.',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: Color(0xFF94A3B8),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0CB6D4),
                  foregroundColor: const Color(0xFF07090E),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                ),
                onPressed: () {
                  HapticFeedback.mediumImpact();
                  Navigator.of(context).push<void>(
                    MaterialPageRoute<void>(
                      builder: (_) => const CuttingRoomFeedScreen(),
                    ),
                  );
                },
                child: const Text(
                  'EARN +2',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        const Text(
          'VIP STUDIO PASSES & EXPANSIONS (COMING SOON)',
          style: TextStyle(
            fontFamily: 'monospace',
            fontSize: 11,
            fontWeight: FontWeight.w900,
            color: Color(0xFFFFD700),
            letterSpacing: 0.9,
          ),
        ),
        const SizedBox(height: 10),

        for (final product in PaywallPlaceholderService.catalog)
          _buildProductPlaceholderCard(
            product: product,
            isHighlighted: highlightedId == product.productId,
            hasBypass: hasBypass,
          ),

        const SizedBox(height: 12),
        _buildLegalFooterRow(),
      ],
    );
  }

  Widget _buildProductPlaceholderCard({
    required PaywallPlaceholderProduct product,
    required bool isHighlighted,
    required bool hasBypass,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isHighlighted ? const Color(0xFF1A160B) : const Color(0xFF0E1320),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isHighlighted || product.isRecommended
              ? product.accentColor
              : const Color(0xFF283548),
          width: isHighlighted || product.isRecommended ? 1.8 : 1.1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  product.title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                product.priceLabel,
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                  color: product.accentColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: product.accentColor.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(6),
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
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFF1E293B),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  hasBypass ? 'UNLOCKED VIA BYPASS' : 'COMING SOON',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                    color: hasBypass
                        ? const Color(0xFF00FF88)
                        : const Color(0xFF94A3B8),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            product.tagline,
            style: const TextStyle(
              fontSize: 12,
              color: Color(0xFFCBD5E1),
              height: 1.35,
            ),
          ),
          const SizedBox(height: 12),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor:
                  hasBypass ? const Color(0xFF10B981) : product.accentColor,
              foregroundColor: const Color(0xFF07090E),
              padding: const EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () => _handlePlaceholderTap(product),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                hasBypass
                    ? 'ACTIVE ON YOUR ACCOUNT'
                    : 'PREVIEW PLACEHOLDER (${product.priceLabel})',
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 11.5,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRedeemAndEntitlementsTab(
    AuthService auth,
    String badge,
    Color badgeColor,
  ) {
    final unlocked =
        auth.currentProfile?.unlockedScenePacks ?? const <String>[];

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 96),
      children: [
        // Redeem VIP / Promo Code Box
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: const Color(0xFF0E1320),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFFFFD700), width: 1.6),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                '🎟️ REDEEM VIP / PROMO CODE',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 12.5,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFFFFD700),
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Enter an official studio promo or supporter code to activate VIP access, extra AI Tokens, Expansion Vaults, or 4K Watermark-Free Exports.',
                style: TextStyle(
                  fontSize: 12,
                  color: Color(0xFFCBD5E1),
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _promoCodeCtrl,
                textCapitalization: TextCapitalization.characters,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                ),
                decoration: InputDecoration(
                  labelText: 'VIP OR PROMO CODE',
                  hintText: 'ALI-VIP30-XXXXXX',
                  labelStyle: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11,
                    color: Color(0xFFFFD700),
                  ),
                  filled: true,
                  fillColor: const Color(0xFF07090E),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              if (_promoStatusMessage != null) ...[
                const SizedBox(height: 10),
                Text(
                  _promoStatusMessage!,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: _promoStatusIsError
                        ? const Color(0xFFFCA5A5)
                        : const Color(0xFF6EE7B7),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFFFD700),
                  foregroundColor: const Color(0xFF07090E),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: _isRedeemingCode ? null : _handleInlinePromoRedeem,
                icon: const Icon(Icons.confirmation_number_rounded, size: 18),
                label: Text(
                  _isRedeemingCode ? 'VERIFYING CODE...' : 'REDEEM CODE NOW',
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Active Entitlements Card
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: const Color(0xFF0E1320),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: badgeColor, width: 1.5),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'ACTIVE ENTITLEMENTS · $badge',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 11.5,
                  fontWeight: FontWeight.w900,
                  color: badgeColor,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                '• AI Token Balance: ${auth.aiTokenDisplayLabel}\n'
                '• Full Paywall Bypass: ${auth.hasFullPaywallBypass ? "ACTIVE" : "STANDARD"}\n'
                '• 18+ Midnight Speakeasy VIP: ${auth.hasVipSpeakeasyPass ? "UNLOCKED" : "LOCKED"}\n'
                '• Emmy & Cult Vault Pass: ${auth.hasEmmyAndCultVault ? "UNLOCKED" : "LOCKED"}\n'
                '• Watermark-Free Creator Pro: ${auth.hasWatermarkFreePro ? "UNLOCKED" : "LOCKED"}\n'
                '• Unlocked Pack Keys: ${unlocked.isEmpty ? "Starter Vault" : unlocked.join(", ")}',
                style: const TextStyle(
                  fontSize: 12.5,
                  height: 1.55,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 14),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF0CB6D4),
                  side: const BorderSide(color: Color(0xFF0CB6D4)),
                  padding: const EdgeInsets.symmetric(vertical: 13),
                ),
                onPressed: _isRefreshing ? null : _handleRefreshEntitlements,
                icon: const Icon(Icons.sync_rounded, size: 18),
                label: Text(
                  _isRefreshing ? 'SYNCING...' : 'Refresh Entitlements',
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _buildLegalFooterRow(),
      ],
    );
  }

  Widget _buildLegalFooterRow() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        TextButton(
          onPressed: () => LegalDocumentsScreen.open(
            context,
            type: LegalDocumentType.privacyPolicy,
          ),
          child: const Text(
            'Privacy Policy',
            style: TextStyle(fontSize: 11.5, color: Color(0xFF0CB6D4)),
          ),
        ),
        const Text('·', style: TextStyle(color: Color(0xFF64748B))),
        TextButton(
          onPressed: () => LegalDocumentsScreen.open(
            context,
            type: LegalDocumentType.termsOfService,
          ),
          child: const Text(
            'Terms of Service',
            style: TextStyle(fontSize: 11.5, color: Color(0xFF0CB6D4)),
          ),
        ),
      ],
    );
  }
}
