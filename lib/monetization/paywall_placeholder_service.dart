import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../auth/auth_service.dart';
import '../legal/legal_documents_screen.dart';
import '../main.dart';
import '../qa/qa_overlay.dart';

/// Product catalog descriptor for ACT LIKE IT™ pre-launch paywall placeholders.
/// Zero live billing SDKs are invoked; tapping any item logs anonymous product
/// interest to `public.paywall_intent_logs` and presents the Midnight Premiere
/// & 24K Gold placeholder modal with VIP/Promo Code redemption.
class PaywallPlaceholderProduct {
  final String productId;
  final String title;
  final String priceLabel;
  final String badgeLabel;
  final String tagline;
  final List<String> perks;
  final Color accentColor;
  final bool isRecommended;

  const PaywallPlaceholderProduct({
    required this.productId,
    required this.title,
    required this.priceLabel,
    required this.badgeLabel,
    required this.tagline,
    required this.perks,
    required this.accentColor,
    this.isRecommended = false,
  });
}

/// Centralized Pre-Launch Paywall Placeholder & Promo Code Redemption Service.
///
/// Guarantees:
/// - Zero live billing SDK crashes (`purchases_flutter`, Stripe, Google Play Billing, itch.io).
/// - Zero raw credit card or CVC inputs anywhere in the app.
/// - Automatic full bypass whenever `AuthService.instance.hasFullPaywallBypass == true`
///   (Founder Tech-Staff or any of the 12 Hidden VIP Testers).
class PaywallPlaceholderService extends ChangeNotifier {
  PaywallPlaceholderService._internal();

  static final PaywallPlaceholderService instance =
      PaywallPlaceholderService._internal();

  static const List<PaywallPlaceholderProduct> catalog =
      <PaywallPlaceholderProduct>[
    PaywallPlaceholderProduct(
      productId: 'actlikeit_vip_annual',
      title: 'VIP Studio Pass (Annual)',
      priceLabel: '\$39.99/yr',
      badgeLabel: '14-DAY FREE TRIAL · SAVE 52%',
      tagline: 'Unlimited AI Director Judging, All Scene Vaults & 4K Clean Reels',
      perks: <String>[
        'Unlimited AI Director Takes & Writer\'s Room Scripts',
        'Instant Binge Access to All 35 Story Mode Episodes',
        'All 90+ Parody Scenes & 18+ Midnight Speakeasy',
        '4K Watermark-Free Premiere Reel & Scorecard Exports',
      ],
      accentColor: Color(0xFFFFD700),
      isRecommended: true,
    ),
    PaywallPlaceholderProduct(
      productId: 'actlikeit_vip_monthly',
      title: 'VIP Studio Pass (Monthly)',
      priceLabel: '\$6.99/mo',
      badgeLabel: 'FLEXIBLE MONTHLY VIP',
      tagline: 'Full Studio All-Access Pass — Cancel Anytime Once Live',
      perks: <String>[
        'Unlimited AI Director Judging & Quick Play Rolls',
        'All Expansion Vaults & 18+ Midnight Speakeasy',
        '4K Watermark-Free Premiere Exports',
      ],
      accentColor: Color(0xFF0CB6D4),
    ),
    PaywallPlaceholderProduct(
      productId: 'actlikeit_lifetime_mogul',
      title: 'Lifetime Studio Mogul',
      priceLabel: '\$89.99',
      badgeLabel: 'ONE-TIME · OWN FOREVER',
      tagline: 'Permanent All-Access Membership + Founding Mogul Crest',
      perks: <String>[
        'Permanent Unlimited AI Tokens & All Future Vaults',
        'Zero Recurring Subscription Ever',
        '4K Watermark-Free Reels & Golden Studio Crest',
      ],
      accentColor: Color(0xFFE11342),
    ),
    PaywallPlaceholderProduct(
      productId: 'actlikeit_vault_expansion',
      title: '60-Scene Expansion Vault',
      priceLabel: '\$3.99',
      badgeLabel: '60 PARODY SCENES',
      tagline: 'Unlock Emmy Prestige, Cult Classics, or Sci-Fi Villain Vault',
      perks: <String>[
        '60 Handcrafted Copyright-Safe Parody Scripts',
        'Solo Monologues + 50/50 Split-Screen Duet Scripts',
        '15-Second Director\'s Curveball Twists Included',
      ],
      accentColor: Color(0xFFA855F7),
    ),
    PaywallPlaceholderProduct(
      productId: 'actlikeit_watermark_pro',
      title: 'Watermark-Free 4K Export Pro',
      priceLabel: '\$2.99',
      badgeLabel: 'CREATOR PRO',
      tagline: 'Remove the ACT LIKE IT™ watermark on Reels & Golden Scorecards',
      perks: <String>[
        'Clean 4K TikTok, Reels & YouTube Shorts Exports',
        'Unbranded Hollywood Critic\'s Scorecard PNGs',
      ],
      accentColor: Color(0xFFF59E0B),
    ),
    PaywallPlaceholderProduct(
      productId: 'actlikeit_winner_contract',
      title: 'Oscar Winner\'s Studio Contract',
      priceLabel: '\$4.99',
      badgeLabel: 'SAVE 60% · CELEBRATION',
      tagline: '50 AI Director Tokens + Permanent 4K Watermark-Free Pro',
      perks: <String>[
        '50 Instant AI Director Tokens',
        'Permanent 4K Watermark-Free Exports',
      ],
      accentColor: Color(0xFFE11342),
    ),
    PaywallPlaceholderProduct(
      productId: 'actlikeit_tokens_15',
      title: '15 AI Director Tokens',
      priceLabel: '\$1.99',
      badgeLabel: 'STARTER BOOST',
      tagline: '15 Extra AI Takes, Story Binges, or Writer\'s Room Scripts',
      perks: <String>[
        '15 AI Director Tokens (Never Expire)',
        'Works Across Story Mode, Quick Play & Multiplayer',
      ],
      accentColor: Color(0xFF0CB6D4),
    ),
    PaywallPlaceholderProduct(
      productId: 'actlikeit_tokens_50',
      title: '50 AI Director Tokens',
      priceLabel: '\$4.99',
      badgeLabel: 'MOST POPULAR',
      tagline: '50 Extra AI Director Takes & Custom Writer\'s Room Scenes',
      perks: <String>[
        '50 AI Director Tokens (Never Expire)',
        'Best Mid-Size Pack for Weekend Party Lobbies',
      ],
      accentColor: Color(0xFFFFD700),
    ),
    PaywallPlaceholderProduct(
      productId: 'actlikeit_tokens_160',
      title: '160 AI Director Tokens',
      priceLabel: '\$12.99',
      badgeLabel: 'BEST VALUE',
      tagline: '160 AI Director Tokens for Non-Stop Cast Nights',
      perks: <String>[
        '160 AI Director Tokens (Never Expire)',
        'Lowest Cost Per AI Director Take',
      ],
      accentColor: Color(0xFF10B981),
    ),
  ];

  /// Maps canonical or legacy product keys onto a valid placeholder product.
  PaywallPlaceholderProduct resolveProduct(String rawKey) {
    final normalized = rawKey.trim().toLowerCase();
    for (final item in catalog) {
      if (item.productId == normalized) return item;
    }
    switch (normalized) {
      case 'watermark_free_pro':
        return resolveProduct('actlikeit_watermark_pro');
      case 'tokens_100':
      case 'tokens_50':
        return resolveProduct('actlikeit_tokens_50');
      case 'tokens_15':
        return resolveProduct('actlikeit_tokens_15');
      case 'tokens_160':
        return resolveProduct('actlikeit_tokens_160');
      case 'emmy_cult_bundle':
      case 'all_era_bundle':
      case 'vault_expansion':
        return resolveProduct('actlikeit_vault_expansion');
      case 'vip_speakeasy_pass':
      case 'vip_studio_pass':
      case 'studio_vip_monthly':
        return resolveProduct('actlikeit_vip_monthly');
      case 'winner_contract':
        return resolveProduct('actlikeit_winner_contract');
      default:
        return catalog.first;
    }
  }

  String _currentPlatformLabel() {
    if (kIsWeb) return 'web_pwa';
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return 'android';
      case TargetPlatform.iOS:
        return 'ios';
      case TargetPlatform.macOS:
        return 'macos';
      case TargetPlatform.windows:
        return 'windows';
      case TargetPlatform.linux:
        return 'linux';
      case TargetPlatform.fuchsia:
        return 'fuchsia';
    }
  }

  /// Non-blocking insert into `public.paywall_intent_logs` + QA telemetry log.
  Future<void> logPaywallIntent({
    required String productId,
    required String surface,
  }) async {
    final profileId =
        AuthService.instance.currentProfile?.userId ?? 'anonymous';
    final platform = _currentPlatformLabel();

    unawaited(
      QaTelemetryRepository.instance.submitFeedback(
        bugType: 'PURCHASE_INTENT_TELEMETRY',
        testerNote:
            'Pre-launch placeholder tapped: $productId on $surface ($platform)',
        activeRoute: surface,
      ),
    );

    if (!AppConfig.hasCloudSupabase) return;
    try {
      await Supabase.instance.client.from('paywall_intent_logs').insert(
        <String, dynamic>{
          'profile_id': profileId,
          'product_id': productId,
          'surface': surface,
          'platform': platform,
        },
      ).timeout(const Duration(seconds: 4));
    } catch (_) {
      // Never block or crash UI if offline.
    }
  }

  /// Standard drop-in placeholder paywall entry point for every monetization gate.
  /// Returns `true` if full bypass is active or if the user redeems a valid VIP/Promo code.
  Future<bool> requestPlaceholderPurchase(
    BuildContext context, {
    required String productId,
    required String surface,
  }) async {
    final auth = AuthService.instance;
    if (auth.hasFullPaywallBypass) {
      HapticFeedback.lightImpact();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFF065F46),
            content: Text(
              '${auth.membershipStatusBadge} ACTIVE — Already Unlocked!',
              style: const TextStyle(
                fontFamily: 'monospace',
                fontWeight: FontWeight.w900,
                color: Colors.white,
              ),
            ),
          ),
        );
      }
      return true;
    }

    final product = resolveProduct(productId);
    HapticFeedback.mediumImpact();
    unawaited(
      logPaywallIntent(
        productId: product.productId,
        surface: surface,
      ),
    );

    if (!context.mounted) return false;
    final bool? unlockedViaPromo = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24.0),
            child: Container(
              padding: const EdgeInsets.all(24.0),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: <Color>[Color(0xFF141828), Color(0xFF07090E)],
                ),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: product.accentColor,
                  width: 1.8,
                ),
                boxShadow: const <BoxShadow>[
                  BoxShadow(
                    color: Color(0x99000000),
                    blurRadius: 32,
                    offset: Offset(0, 12),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0x26FFD700),
                            borderRadius: BorderRadius.circular(99),
                            border: Border.all(color: const Color(0xFFFFD700)),
                          ),
                          child: const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              'PRE-LAUNCH PLACEHOLDER · CHECKOUT OPENING SOON',
                              style: TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 9.5,
                                fontWeight: FontWeight.w900,
                                color: Color(0xFFFFD700),
                                letterSpacing: 0.7,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        onPressed: () => Navigator.of(sheetCtx).pop(false),
                        icon: const Icon(
                          Icons.close_rounded,
                          color: Color(0xFF94A3B8),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    product.title,
                    style: GoogleFonts.cinzel(
                      fontSize: 20,
                      fontWeight: FontWeight.w900,
                      color: const Color(0xFFF5DEB3),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Text(
                        product.priceLabel,
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 22,
                          fontWeight: FontWeight.w900,
                          color: product.accentColor,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: product.accentColor.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: product.accentColor),
                          ),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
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
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    product.tagline,
                    style: const TextStyle(
                      fontSize: 13,
                      color: Color(0xFFCBD5E1),
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 14),
                  for (final perk in product.perks)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 7),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.verified_rounded,
                            size: 16,
                            color: product.accentColor,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              perk,
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0A0F1A),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFF1E293B)),
                    ),
                    child: const Text(
                      'No charge was made. Live App Store, Google Play, and Web checkout will activate at public launch. Have an early-access VIP or Promo Code? Redeem it below right now!',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: Color(0xFF94A3B8),
                        height: 1.4,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFFFD700),
                      foregroundColor: const Color(0xFF07090E),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: () async {
                      final redeemed = await showRedeemPromoCodeDialog(sheetCtx);
                      if (redeemed && sheetCtx.mounted) {
                        Navigator.of(sheetCtx).pop(true);
                      }
                    },
                    icon: const Icon(Icons.confirmation_number_rounded, size: 18),
                    label: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        '🎟️ REDEEM VIP / PROMO CODE',
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFFF5DEB3),
                      side: const BorderSide(color: Color(0xFF334155)),
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: () => Navigator.of(sheetCtx).pop(false),
                    child: const Text(
                      'CONTINUE FREE',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      TextButton(
                        onPressed: () => LegalDocumentsScreen.open(
                          sheetCtx,
                          type: LegalDocumentType.privacyPolicy,
                        ),
                        child: const Text(
                          'Privacy Policy',
                          style: TextStyle(
                            fontSize: 11,
                            color: Color(0xFF0CB6D4),
                          ),
                        ),
                      ),
                      const Text(
                        '·',
                        style: TextStyle(color: Color(0xFF64748B)),
                      ),
                      TextButton(
                        onPressed: () => LegalDocumentsScreen.open(
                          sheetCtx,
                          type: LegalDocumentType.termsOfService,
                        ),
                        child: const Text(
                          'Terms of Service',
                          style: TextStyle(
                            fontSize: 11,
                            color: Color(0xFF0CB6D4),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );

    return unlockedViaPromo == true;
  }

  /// Opens the VIP / Supporter Promo Code redemption dialog backed by the
  /// server-side `redeem_supporter_code` Supabase RPC.
  Future<bool> showRedeemPromoCodeDialog(BuildContext context) async {
    final codeCtrl = TextEditingController();
    String? errorMsg;
    bool isSubmitting = false;

    final bool? redeemed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            Future<void> submit() async {
              final rawCode = codeCtrl.text.trim().toUpperCase();
              if (rawCode.length < 4) {
                setDialogState(() {
                  errorMsg = 'Enter a valid VIP or Promo code (e.g., ALI-VIP30-XXXXXX).';
                });
                return;
              }
              if (!AppConfig.hasCloudSupabase) {
                setDialogState(() {
                  errorMsg = 'Cloud connection required to redeem promo codes.';
                });
                return;
              }
              setDialogState(() {
                isSubmitting = true;
                errorMsg = null;
              });
              try {
                final userId = AuthService.instance.currentProfile?.userId ?? '';
                final dynamic rawResp = await Supabase.instance.client
                    .rpc(
                      'redeem_supporter_code',
                      params: <String, dynamic>{
                        'p_user_id': userId,
                        'p_code': rawCode,
                      },
                    )
                    .timeout(const Duration(seconds: 8));
                final Map<String, dynamic> resp = rawResp is Map
                    ? Map<String, dynamic>.from(rawResp)
                    : const <String, dynamic>{};

                if (resp['success'] == true) {
                  final rewardType =
                      (resp['reward_type'] ?? 'vip_30d').toString();
                  final summary =
                      await AuthService.instance.applyRedeemedReward(rewardType);
                  if (ctx.mounted) {
                    ScaffoldMessenger.of(ctx).showSnackBar(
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
                    Navigator.of(ctx).pop(true);
                  }
                } else {
                  setDialogState(() {
                    errorMsg = (resp['error'] ??
                            'Invalid, expired, or already-used promo code.')
                        .toString();
                  });
                }
              } catch (e) {
                setDialogState(() {
                  errorMsg =
                      'Could not verify code right now. Check connection and try again.';
                });
              } finally {
                if (ctx.mounted) {
                  setDialogState(() => isSubmitting = false);
                }
              }
            }

            return AlertDialog(
              backgroundColor: const Color(0xFF0B101B),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: const BorderSide(color: Color(0xFFFFD700), width: 1.5),
              ),
              title: const Text(
                '🎟️ REDEEM VIP / PROMO CODE',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 13.5,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFFFFD700),
                ),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Enter an official ACT LIKE IT™ promo or supporter code to unlock VIP perks immediately.',
                      style: TextStyle(
                        fontSize: 12,
                        color: Color(0xFFCBD5E1),
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: codeCtrl,
                      textCapitalization: TextCapitalization.characters,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                      ),
                      decoration: InputDecoration(
                        labelText: 'PROMO CODE',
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
                    if (errorMsg != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        errorMsg!,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: Color(0xFFFCA5A5),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed:
                      isSubmitting ? null : () => Navigator.of(ctx).pop(false),
                  child: const Text(
                    'CANCEL',
                    style: TextStyle(color: Color(0xFF94A3B8)),
                  ),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFFFD700),
                    foregroundColor: const Color(0xFF07090E),
                  ),
                  onPressed: isSubmitting ? null : submit,
                  child: Text(
                    isSubmitting ? 'VERIFYING...' : 'REDEEM',
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );

    codeCtrl.dispose();
    return redeemed == true;
  }
}
