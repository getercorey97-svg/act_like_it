import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../auth/auth_service.dart';
import '../monetization/paywall_placeholder_service.dart';
import '../ui/game_settings_modal.dart';
import '../ui/soundstage_audio_controller.dart';
import 'living_media_card.dart';
import 'story_asset_registry.dart';
import 'story_catalog_35.dart';
import 'story_models.dart';
import 'story_state_manager.dart';
import '../multiplayer/universal_step_ack_engine.dart';

class _VaultRewardOption {
  final String packKey;
  final String title;
  final String subtitle;
  final IconData icon;
  final bool requires18Plus;

  const _VaultRewardOption({
    required this.packKey,
    required this.title,
    required this.subtitle,
    required this.icon,
    this.requires18Plus = false,
  });
}

/// Season 1 Grand Finale Reward & Celebration Stage.
///
/// Sequence:
/// 1. Opens with `16_reward_golden_envelope` (`.mp4` / `.webp` fallback).
/// 2. Reveals `15_reward_oscar_titan` Tier 5 Avatar (`\$4.99 VALUE · FREE`).
/// 3. Interactive picker for 1 FREE Paid 60-Scene Vault (`\$2.99 VALUE · FREE`).
/// 4. Unlocks `New Game+: Director's Cut` while preserving discovered branches (`X / 35`).
/// 5. Optional non-intrusive 48-hour celebration offer (`\$4.99 · SAVE 60%`) wired to
///    `PaymentDashboardScreen` (automatically bypassed when Founder God Mode is active).
class StoryFinaleRewardScreen extends StatefulWidget {
  final StoryEndingId earnedEnding;
  final double finaleScore;

  const StoryFinaleRewardScreen({
    super.key,
    required this.earnedEnding,
    required this.finaleScore,
  });

  @override
  State<StoryFinaleRewardScreen> createState() =>
      _StoryFinaleRewardScreenState();
}

class _StoryFinaleRewardScreenState extends State<StoryFinaleRewardScreen> {
  bool _envelopeOpened = false;
  bool _claiming = false;
  String _selectedVaultKey = 'era_scifi_villain_vault';

  static const List<_VaultRewardOption> _vaultOptions = <_VaultRewardOption>[
    _VaultRewardOption(
      packKey: 'era_scifi_villain_vault',
      title: 'Sci-Fi & Villain Mega-Vault',
      subtitle: '60 iconic cosmic anti-heroes, monologues & laser-bridge twists',
      icon: Icons.rocket_launch_rounded,
    ),
    _VaultRewardOption(
      packKey: 'era_emmy_drama_vault',
      title: 'Emmy Comedy & Drama Vault',
      subtitle: '60 prestige courtroom showdowns & razor-sharp sitcom riffs',
      icon: Icons.theater_comedy_rounded,
    ),
    _VaultRewardOption(
      packKey: 'era_late_night_18plus',
      title: '18+ Midnight Speakeasy Vault',
      subtitle: '60 after-hours high-stakes scenes & Life Is Improv dares',
      icon: Icons.local_bar_rounded,
      requires18Plus: true,
    ),
  ];

  void _syncFinaleAudio() {
    if (_envelopeOpened) {
      unawaited(
        SoundstageAudioController.instance.enterZone(
          SoundstageZone.premiereEntrance,
        ),
      );
    } else {
      unawaited(
        SoundstageAudioController.instance.silenceMusicForSetupOrGameRoom(
          isLiveSoundstage: false,
        ),
      );
    }
  }

  void _openGoldenEnvelope() {
    if (_envelopeOpened) return;
    HapticFeedback.heavyImpact();
    setState(() => _envelopeOpened = true);
    _syncFinaleAudio();
  }

  @override
  void initState() {
    super.initState();
    final alreadyClaimed = StoryStateManager.instance.state.rewardClaimed;
    if (alreadyClaimed) {
      _envelopeOpened = true;
      _selectedVaultKey =
          StoryStateManager.instance.state.freeRewardVaultKey ??
              'era_scifi_villain_vault';
    }
    _syncFinaleAudio();
    UniversalStepAckBus.instance.emit(
      mode: GameModeAckContext.storyMode,
      phase: MatchAckPhase.matchComplete,
      playerNumber: 1,
      playerHandle:
          AuthService.instance.currentProfile?.displayName ?? 'STAGESTAR',
      headline: '🏆 SEASON 1 COMPLETE — 24K STUDIO DEAL UNLOCKED!',
      subtitle: 'Finale score ${widget.finaleScore.toStringAsFixed(1)}/100',
      isEndingAck: true,
      score: widget.finaleScore,
    );
  }

  String _formatBoxOffice(int dollars) {
    if (dollars >= 1000000) {
      return '\$${(dollars / 1000000).toStringAsFixed(1)}M';
    }
    if (dollars >= 1000) {
      return '\$${(dollars / 1000).toStringAsFixed(0)}K';
    }
    return '\$$dollars';
  }

  Future<void> _claimRewards() async {
    if (_claiming) return;
    setState(() => _claiming = true);
    HapticFeedback.heavyImpact();
    try {
      await StoryStateManager.instance.claimSeason1FinaleRewards(
        chosenFreeVaultPackKey: _selectedVaultKey,
        equipOscarTitanNow: true,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: Color(0xFF065F46),
          content: Text(
            '🏆 Claimed 24K Oscar Titan Avatar + Free 60-Scene Vault + New Game+: Director\'s Cut!',
            style: TextStyle(
              fontFamily: 'monospace',
              fontWeight: FontWeight.w900,
              color: Colors.white,
            ),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _claiming = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = AuthService.instance;
    final is18Plus = auth.currentProfile?.is18PlusVerified == true;

    return Scaffold(
      backgroundColor: const Color(0xFF07090E),
      appBar: AppBar(
        backgroundColor: const Color(0xFF07090E),
        elevation: 0,
        iconTheme: const IconThemeData(color: Color(0xFFFFD700)),
        title: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            'HOLLYWOOD RISE · SEASON 1 FINALE',
            style: GoogleFonts.cinzel(
              fontSize: 15,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.1,
              color: const Color(0xFFFFD700),
            ),
          ),
        ),
      ),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: StoryStateManager.instance,
          builder: (context, _) {
            final state = StoryStateManager.instance.state;
            final mediaSlot = _envelopeOpened
                ? StoryAssetRegistry.rewardOscarTitan
                : StoryAssetRegistry.rewardGoldenEnvelope;

            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 96),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // HERO ENVELOPE -> 24K OSCAR TITAN REVEAL
                  GestureDetector(
                    onTap: _envelopeOpened ? null : _openGoldenEnvelope,
                    child: SizedBox(
                      height: 250,
                      child: LivingMediaCard(
                        slot: mediaSlot,
                        loop: _envelopeOpened,
                        muted: _envelopeOpened ||
                            !SoundstageAudioController.instance.masterEnabled ||
                            GameSettingsModal.masterAudioVolume <= 0.0,
                        accentColor: const Color(0xFFFFD700),
                        fallbackIcon: _envelopeOpened
                            ? Icons.emoji_events_rounded
                            : Icons.mail_lock_rounded,
                        fallbackTitle: _envelopeOpened
                            ? 'TIER 5 · 24K OSCAR TITAN UNLOCKED'
                            : 'THE GOLDEN ENVELOPE IS READY',
                        onVideoCompleted: () {
                          if (!_envelopeOpened && mounted) {
                            _openGoldenEnvelope();
                          }
                        },
                        overlayChild: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.end,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xCC07090E),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: const Color(0xFFFFD700),
                                  ),
                                ),
                                child: Text(
                                  'ENDING UNLOCKED · ${widget.finaleScore.toStringAsFixed(1)} / 100',
                                  style: const TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w900,
                                    color: Color(0xFFFFD700),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                widget.earnedEnding.title,
                                style: GoogleFonts.cinzel(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w900,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                widget.earnedEnding.subtitle,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFFE2E8F0),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),

                  if (!_envelopeOpened)
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFFFD700),
                        foregroundColor: const Color(0xFF05070B),
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      onPressed: _openGoldenEnvelope,
                      icon: const Icon(Icons.auto_awesome_rounded),
                      label: const Text(
                        'OPEN THE GOLDEN ENVELOPE',
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 13.5,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.9,
                        ),
                      ),
                    ),

                  if (_envelopeOpened) ...[
                    // CAREER SUMMARY STRIP
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFF101522),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0x55FFD700)),
                      ),
                      child: Row(
                        children: [
                          const LivingCharacterPortrait(
                            characterId: 'oscar_titan',
                            size: 74,
                            rimColor: Color(0xFFFFD700),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    'FREE TIER 5 AVATAR · 24K OSCAR TITAN (\$4.99 VALUE · FREE)',
                                    style: const TextStyle(
                                      fontFamily: 'monospace',
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w900,
                                      color: Color(0xFFFFD700),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  '${state.discoveredCount} / ${StoryCatalog.totalEpisodesCount} EPISODES DISCOVERED · ${state.unlockedEndings.length} / 4 ENDINGS',
                                  style: const TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: Color(0xFF0CB6D4),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'CAREER BOX OFFICE: ${_formatBoxOffice(state.careerBoxOfficeDollars)} · PRESTIGE: ${state.prestigeScore}',
                                  style: const TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 10.5,
                                    color: Color(0xFFF5DEB3),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // INTERACTIVE FREE 60-SCENE VAULT PICKER
                    Text(
                      'CHOOSE 1 FREE PAID 60-SCENE VAULT (\$2.99 VALUE · FREE)',
                      style: GoogleFonts.cinzel(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w900,
                        color: const Color(0xFFF5DEB3),
                      ),
                    ),
                    const SizedBox(height: 10),
                    for (final opt in _vaultOptions) ...[
                      Builder(
                        builder: (context) {
                          final lockedByAge = opt.requires18Plus && !is18Plus;
                          final isSelected = _selectedVaultKey == opt.packKey;
                          return GestureDetector(
                            onTap: lockedByAge || state.rewardClaimed
                                ? null
                                : () {
                                    HapticFeedback.selectionClick();
                                    setState(
                                      () => _selectedVaultKey = opt.packKey,
                                    );
                                  },
                            child: Container(
                              margin: const EdgeInsets.only(bottom: 10),
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? const Color(0xFF1A1609)
                                    : const Color(0xFF0E131F),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: lockedByAge
                                      ? const Color(0xFF334155)
                                      : (isSelected
                                          ? const Color(0xFFFFD700)
                                          : const Color(0xFF1E293B)),
                                  width: isSelected ? 1.8 : 1.1,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    opt.icon,
                                    color: lockedByAge
                                        ? const Color(0xFF64748B)
                                        : (isSelected
                                            ? const Color(0xFFFFD700)
                                            : const Color(0xFF0CB6D4)),
                                    size: 22,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          opt.title,
                                          style: TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w800,
                                            color: lockedByAge
                                                ? const Color(0xFF64748B)
                                                : Colors.white,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          lockedByAge
                                              ? '18+ AGE-VERIFIED PROFILES ONLY (SET IN DRESSING ROOM)'
                                              : opt.subtitle,
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            color: lockedByAge
                                                ? const Color(0xFFE11342)
                                                : const Color(0xFF94A3B8),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Icon(
                                    isSelected
                                        ? Icons.check_circle_rounded
                                        : Icons.radio_button_unchecked_rounded,
                                    color: isSelected
                                        ? const Color(0xFFFFD700)
                                        : const Color(0xFF475569),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                    const SizedBox(height: 8),

                    if (!state.rewardClaimed)
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFFFD700),
                          foregroundColor: const Color(0xFF05070B),
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        onPressed: _claiming ? null : _claimRewards,
                        icon: const Icon(Icons.emoji_events_rounded),
                        label: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            _claiming
                                ? 'CLAIMING PERMANENT REWARDS...'
                                : 'CLAIM 24K OSCAR TITAN + FREE 60-SCENE VAULT',
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 12.5,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      )
                    else
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0x1A10B981),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0xFF10B981)),
                        ),
                        child: const Row(
                          children: [
                            Icon(
                              Icons.verified_rounded,
                              color: Color(0xFF10B981),
                            ),
                            SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'PERMANENTLY CLAIMED! 24K Oscar Titan equipped & Free Vault unlocked across all modes.',
                                style: TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF6EE7B7),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                    const SizedBox(height: 14),

                    // NEW GAME+: DIRECTOR'S CUT CTA
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFF0CB6D4),
                        side: const BorderSide(
                          color: Color(0xFF0CB6D4),
                          width: 1.5,
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: () async {
                        HapticFeedback.mediumImpact();
                        await StoryStateManager.instance
                            .startNewGamePlusDirectorsCut();
                        if (!context.mounted) return;
                        Navigator.of(context).pop();
                      },
                      icon: const Icon(Icons.replay_circle_filled_rounded),
                      label: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          'UNLOCKED: START NEW GAME+ DIRECTOR\'S CUT (HUNT ALL 35 BRANCHES)',
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 11,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ),

                    // NON-INTRUSIVE 48H CELEBRATION OFFER (BYPASSED FOR FOUNDER & VIP TESTERS)
                    if (!auth.hasFullPaywallBypass) ...[
                      const SizedBox(height: 18),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: <Color>[
                              Color(0xFF230A14),
                              Color(0xFF121524),
                            ],
                          ),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: const Color(0xFFE11342),
                            width: 1.5,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              '48-HOUR OPTIONAL ACADEMY CELEBRATION OFFER',
                              style: TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 10,
                                fontWeight: FontWeight.w900,
                                color: Color(0xFFFFD700),
                                letterSpacing: 1.0,
                              ),
                            ),
                            const SizedBox(height: 6),
                            const Text(
                              'OSCAR WINNER\'S STUDIO CONTRACT — 50 AI TOKENS + WATERMARK-FREE REELS · \$4.99 (SAVE 60%)',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 10),
                            SizedBox(
                              width: double.infinity,
                              child: ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFFE11342),
                                  foregroundColor: Colors.white,
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 12),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                onPressed: () {
                                  HapticFeedback.mediumImpact();
                                  PaywallPlaceholderService.instance
                                      .requestPlaceholderPurchase(
                                    context,
                                    productId: 'actlikeit_winner_contract',
                                    surface: 'story_finale_reward',
                                  );
                                },
                                child: const Text(
                                  'VIEW OPTIONAL STUDIO CONTRACT (\$4.99)',
                                  style: TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
