import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../auth/auth_service.dart';
import '../monetization/payment_dashboard_screen.dart';
import '../social/cutting_room_feed.dart';
import '../ui/lobby_models_and_realtime.dart';
import 'story_models.dart';
import 'story_state_manager.dart';

/// Result returned when checking whether a Story Mode episode, Quick Play roll,
/// or Director's Mulligan can launch immediately.
class StoryAccessGrant {
  final bool allowed;
  final String reasonLabel;
  final bool spentAiToken;
  final bool usedFreeDailyCallSheet;

  const StoryAccessGrant({
    required this.allowed,
    required this.reasonLabel,
    this.spentAiToken = false,
    this.usedFreeDailyCallSheet = false,
  });
}

/// High-Margin Free-to-Play Economy Guard for Single-Player Quick Play & Story Mode.
///
/// Exact monetization rules:
/// - Founder Admin (`isGodModeActive`) & VIP (`isVipUnlimitedActive`) bypass all limits.
/// - Quick Play: 2 Free Quick Plays/day -> 1 AI Token per extra roll.
/// - Story Mode Act I (`actNumber == 1`): 100% FREE (0 AI Tokens).
/// - Story Mode Acts II–V: 1 Free Daily Story Call Sheet every 24h OR 1 AI Token to binge.
/// - Director's Mulligan (`<65` instant retake): 1 AI Token (Failing-Forward detour is always free).
/// - Zero-Token Sheet: Friendly 3-option sheet (Earn +2 Free Tokens via Cutting Room Feed,
///   Wait for Free Daily Call Sheet countdown, or Continue Now via `PaymentDashboardScreen`).
class StoryEconomyGuard {
  StoryEconomyGuard._();

  /// Checks and consumes access for a Story Mode Episode launch.
  static Future<StoryAccessGrant> requestStoryEpisodeAccess({
    required BuildContext context,
    required StoryEpisode episode,
  }) async {
    final auth = AuthService.instance;
    final storyMgr = StoryStateManager.instance;
    await storyMgr.ensureLoaded();

    if (auth.hasFullPaywallBypass) {
      return StoryAccessGrant(
        allowed: true,
        reasonLabel: auth.isGodModeActive
            ? 'FOUNDER ADMIN · ZERO PAYWALL'
            : 'VIP TESTER ALL-ACCESS · ZERO PAYWALL',
      );
    }

    if (auth.isVipUnlimitedActive) {
      return const StoryAccessGrant(
        allowed: true,
        reasonLabel: 'VIP STUDIO PASS · UNLIMITED ACCESS',
      );
    }

    // Act I is 100% FREE (including Boss Duet, Failing-Forward, and Career Choice branches!)
    if (episode.isActOneFree) {
      return const StoryAccessGrant(
        allowed: true,
        reasonLabel: 'ACT I · 100% FREE',
      );
    }

    // Failing-Forward detours & Season 1 Endings are ALWAYS free to experience!
    if (episode.isFailingForward || episode.isEnding) {
      return const StoryAccessGrant(
        allowed: true,
        reasonLabel: 'FREE NARRATIVE SCENE',
      );
    }

    // Acts II–V: 1 Free Daily Story Call Sheet every 24h UTC
    if (storyMgr.hasFreeDailyStoryCallSheetToday) {
      await storyMgr.markDailyStoryCallSheetUsed();
      return const StoryAccessGrant(
        allowed: true,
        reasonLabel: 'FREE DAILY STORY CALL SHEET USED',
        usedFreeDailyCallSheet: true,
      );
    }

    // Otherwise binge immediately for 1 AI Token
    final spent = await auth.consumeAiToken();
    if (spent) {
      return const StoryAccessGrant(
        allowed: true,
        reasonLabel: '1 AI TOKEN SPENT · BINGE MODE',
        spentAiToken: true,
      );
    }

    if (context.mounted) {
      await showZeroTokenSheet(
        context: context,
        headline: 'DAILY CALL SHEET USED · BINGE ACT ${episode.actNumber}',
        subheadline:
            'Your next Free Daily Story Call Sheet arrives in ${storyMgr.formattedDailyCallSheetCountdown}, or grab AI Tokens to keep rolling right now.',
      );
    }

    return const StoryAccessGrant(
      allowed: false,
      reasonLabel: 'INSUFFICIENT AI TOKENS',
    );
  }

  /// Checks and consumes 1 AI Token for an optional Director's Mulligan retake (`<65`).
  static Future<StoryAccessGrant> requestDirectorsMulliganAccess({
    required BuildContext context,
  }) async {
    final auth = AuthService.instance;
    if (auth.hasFullPaywallBypass || auth.isVipUnlimitedActive) {
      return const StoryAccessGrant(
        allowed: true,
        reasonLabel: 'VIP / FOUNDER FREE MULLIGAN',
      );
    }
    final spent = await auth.consumeAiToken();
    if (spent) {
      return const StoryAccessGrant(
        allowed: true,
        reasonLabel: 'DIRECTOR\'S MULLIGAN · 1 AI TOKEN',
        spentAiToken: true,
      );
    }
    if (context.mounted) {
      await showZeroTokenSheet(
        context: context,
        headline: 'NEED 1 AI TOKEN FOR DIRECTOR\'S MULLIGAN',
        subheadline:
            'You can always take the hilarious Failing-Forward branch for FREE, or top up tokens for an instant retake!',
      );
    }
    return const StoryAccessGrant(
      allowed: false,
      reasonLabel: 'INSUFFICIENT AI TOKENS',
    );
  }

  /// Friendly Zero-Token Bottom Sheet wired directly to `CuttingRoomFeedScreen`
  /// and `PaymentDashboardScreen` (with escaped currency literals).
  static Future<void> showZeroTokenSheet({
    required BuildContext context,
    String headline = 'OUT OF AI DIRECTOR TOKENS',
    String? subheadline,
  }) async {
    HapticFeedback.mediumImpact();
    final countdown = StoryStateManager.instance.formattedDailyCallSheetCountdown;
    final bodyText = subheadline ??
        'Act I is always 100% Free, and your next Free Daily Call Sheet resets in $countdown. Earn free tokens or unlock instant studio access below.';

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        return SafeArea(
          child: Container(
            margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
            decoration: BoxDecoration(
              color: const Color(0xFF0B101B),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: const Color(0xFFFFD700), width: 1.8),
              boxShadow: const <BoxShadow>[
                BoxShadow(
                  color: Color(0x66000000),
                  blurRadius: 28,
                  offset: Offset(0, 10),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0x26FFD700),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFFFD700)),
                      ),
                      child: const Icon(
                        Icons.local_activity_rounded,
                        color: Color(0xFFFFD700),
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          headline,
                          style: GoogleFonts.cinzel(
                            fontSize: 15,
                            fontWeight: FontWeight.w900,
                            color: const Color(0xFFFFD700),
                            letterSpacing: 0.7,
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(sheetCtx).pop(),
                      icon: const Icon(
                        Icons.close_rounded,
                        color: Color(0xFF94A3B8),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  bodyText,
                  style: const TextStyle(
                    fontSize: 12.5,
                    height: 1.4,
                    color: Color(0xFFCBD5E1),
                  ),
                ),
                const SizedBox(height: 16),

                // OPTION 1: Earn +2 Free Tokens in Cutting Room Floor
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0CB6D4),
                    foregroundColor: const Color(0xFF05070B),
                    padding: const EdgeInsets.symmetric(
                      vertical: 14,
                      horizontal: 14,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: () {
                    HapticFeedback.mediumImpact();
                    Navigator.of(sheetCtx).pop();
                    Navigator.of(context).push(
                      StageSharedTransitionRoute(
                        page: const CuttingRoomFeedScreen(),
                      ),
                    );
                  },
                  icon: const Icon(Icons.theaters_rounded, size: 18),
                  label: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      'EARN +2 FREE TOKENS · CASTING DIRECTOR DUTY',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11.5,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),

                // OPTION 2: Wait for Free Daily Call Sheet Countdown
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF121A2B),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFF334155)),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.schedule_rounded,
                        color: Color(0xFFF5DEB3),
                        size: 18,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            'WAIT FOR FREE DAILY CALL SHEET · RESETS IN $countdown',
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFFF5DEB3),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),

                // OPTION 3: Continue Now via PaymentDashboardScreen
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFFFD700),
                    foregroundColor: const Color(0xFF05070B),
                    padding: const EdgeInsets.symmetric(
                      vertical: 14,
                      horizontal: 14,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: () {
                    HapticFeedback.heavyImpact();
                    Navigator.of(sheetCtx).pop();
                    Navigator.of(context).push(
                      StageSharedTransitionRoute(
                        page: const PaymentDashboardScreen(
                          highlightProductKey: 'tokens_100',
                          contextBannerText:
                              '15 TOKENS (\$1.99) · 50 TOKENS (\$4.99) · UNLIMITED VIP (\$6.99/mo)',
                          returnOnUnlock: true,
                        ),
                      ),
                    );
                  },
                  icon: const Icon(Icons.workspace_premium_rounded, size: 18),
                  label: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      'CONTINUE NOW — 15 TOKENS (\$1.99) · 50 (\$4.99) · VIP (\$6.99/mo)',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 10.5,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
