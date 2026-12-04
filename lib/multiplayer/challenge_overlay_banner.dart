import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import '../lobby.dart';
import '../ui/boondocks_character_rig.dart';
import '../ui/game_settings_modal.dart';
import '../ui/soundstage_audio_controller.dart';
import '../ui/transitions.dart';
import 'studio_lot_presence_service.dart';

/// Root-level Global Challenge Banner Overlay mounted in `lib/main.dart`.
///
/// - Slides down smoothly inside `SafeArea` whenever a direct challenge arrives
///   (automatically suppressed whenever `isActivelyRecordingLiveTake == true`).
/// - Allows taps outside the banner to pass straight through to the active screen.
/// - Routes BOTH the challenger (upon acceptance) and the target (upon tapping
///   `[ACCEPT & JOIN]`) directly into the exact same synchronized 6-digit Green Room.
class GlobalChallengeBannerOverlay extends StatefulWidget {
  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;

  const GlobalChallengeBannerOverlay({
    super.key,
    required this.navigatorKey,
    required this.child,
  });

  @override
  State<GlobalChallengeBannerOverlay> createState() =>
      _GlobalChallengeBannerOverlayState();
}

class _GlobalChallengeBannerOverlayState
    extends State<GlobalChallengeBannerOverlay> {
  String? _lastRoutedRoomCode;

  @override
  void initState() {
    super.initState();
    final svc = StudioLotPresenceService.instance;
    svc.onAcceptedChallengeRoomReady = _routeToChallengeGreenRoom;
    unawaited(svc.connectForCurrentUser());
  }

  void _routeToChallengeGreenRoom(
    String roomCode,
    String matchMode,
    bool isChallengerHost,
  ) {
    if (roomCode.length != 6 || _lastRoutedRoomCode == roomCode) return;
    final nav = widget.navigatorKey.currentState;
    if (nav == null) return;
    _lastRoutedRoomCode = roomCode;

    // Apply requested challenge match format cleanly to latest settings
    GameSettingsModal.latestConfig = GameSettingsModal.latestConfig.copyWith(
      screenTestDuetMode: matchMode == 'duet',
    );

    nav.push(
      BespokeTransitionEngine.buildRoute(
        type: BespokeTransitionType.spotlightSweep,
        destination: LobbyMatchmakingScreen(
          startInJoinMode: true,
          autoJoinRoomCode: roomCode,
          challengeMatchMode: matchMode,
        ),
      ),
    ).then((_) {
      _lastRoutedRoomCode = null;
    });
  }

  @override
  void dispose() {
    if (StudioLotPresenceService.instance.onAcceptedChallengeRoomReady ==
        _routeToChallengeGreenRoom) {
      StudioLotPresenceService.instance.onAcceptedChallengeRoomReady = null;
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        AnimatedBuilder(
          animation: StudioLotPresenceService.instance,
          builder: (context, _) {
            final challenge =
                StudioLotPresenceService.instance.activeBannerChallenge;
            if (challenge == null) return const SizedBox.shrink();

            return SafeArea(
              child: Align(
                alignment: Alignment.topCenter,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                  child: Material(
                    color: Colors.transparent,
                    child: Container(
                      constraints: const BoxConstraints(maxWidth: 520),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [Color(0xFF280814), Color(0xFF0A0D16)],
                        ),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: const Color(0xFFFFD700),
                          width: 2.0,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFFE11342).withValues(alpha: 0.45),
                            blurRadius: 20,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              BoondocksAvatarPortrait(
                                archetype: resolveAvatarArchetype(
                                  challenge.challengerAvatarId,
                                ),
                                size: 46,
                                isSelected: true,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    FittedBox(
                                      fit: BoxFit.scaleDown,
                                      alignment: Alignment.centerLeft,
                                      child: Text(
                                        '⚔️ @${challenge.challengerHandle.toUpperCase()} CHALLENGED YOU!',
                                        style: const TextStyle(
                                          fontFamily: 'monospace',
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w900,
                                          color: Color(0xFFFFD700),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    FittedBox(
                                      fit: BoxFit.scaleDown,
                                      alignment: Alignment.centerLeft,
                                      child: Text(
                                        challenge.summaryLine,
                                        style: const TextStyle(
                                          fontFamily: 'monospace',
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w700,
                                          color: Color(0xFFF5DEB3),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              SizedBox(
                                width: 36,
                                height: 36,
                                child: IconButton(
                                  padding: EdgeInsets.zero,
                                  onPressed: () => StudioLotPresenceService
                                      .instance
                                      .dismissBannerOnly(),
                                  icon: const Icon(
                                    Icons.close_rounded,
                                    size: 18,
                                    color: Color(0xFF94A3B8),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: SizedBox(
                                  height: 48,
                                  child: OutlinedButton(
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: const Color(0xFFFCA5A5),
                                      side: const BorderSide(
                                        color: Color(0xFFE11342),
                                        width: 1.5,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                    ),
                                    onPressed: () => StudioLotPresenceService
                                        .instance
                                        .declineChallenge(challenge),
                                    child: const FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        'DECLINE',
                                        style: TextStyle(
                                          fontFamily: 'monospace',
                                          fontSize: 12,
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                flex: 2,
                                child: SizedBox(
                                  height: 48,
                                  child: ElevatedButton.icon(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFFFFD700),
                                      foregroundColor: const Color(0xFF07090E),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                    ),
                                    onPressed: () => StudioLotPresenceService
                                        .instance
                                        .acceptChallenge(challenge),
                                    icon: const Icon(
                                      Icons.flash_on_rounded,
                                      size: 18,
                                    ),
                                    label: const FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        'ACCEPT & JOIN',
                                        style: TextStyle(
                                          fontFamily: 'monospace',
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

/// Compact Challenge Setup & Waiting Modal Sheet (`showModalBottomSheet` + `SingleChildScrollView`).
class ChallengeSetupModal extends StatefulWidget {
  final String targetProfileId;
  final String targetHandle;
  final String targetAvatarId;

  const ChallengeSetupModal({
    super.key,
    required this.targetProfileId,
    required this.targetHandle,
    required this.targetAvatarId,
  });

  static Future<void> show(
    BuildContext context, {
    required String targetProfileId,
    required String targetHandle,
    required String targetAvatarId,
  }) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ChallengeSetupModal(
        targetProfileId: targetProfileId,
        targetHandle: targetHandle,
        targetAvatarId: targetAvatarId,
      ),
    );
  }

  @override
  State<ChallengeSetupModal> createState() => _ChallengeSetupModalState();
}

class _ChallengeSetupModalState extends State<ChallengeSetupModal> {
  String _selectedMode = 'turn_duel';
  String _selectedCategory = 'random';
  bool _enableCurveball = true;
  bool _enableStoneFaced = false;
  bool _sending = false;
  PlayerChallengeRecord? _pendingSentChallenge;

  static const List<Map<String, String>> _formats = <Map<String, String>>[
    {
      'id': 'duet',
      'title': '1v1 Screen Test Duet',
      'subtitle': 'Split-screen co-star showdown',
    },
    {
      'id': 'turn_duel',
      'title': '1v1 Turn-Based Acting Duel',
      'subtitle': 'Automated Backstage Dressing Room flow',
    },
    {
      'id': 'ensemble',
      'title': 'Open Ensemble Room (2–8)',
      'subtitle': 'Full cast rotation & round finale',
    },
  ];

  static const List<Map<String, String>> _categories = <Map<String, String>>[
    {'id': 'random', 'label': 'Quick Shuffle'},
    {'id': 'era_1970_1999', 'label': 'Eras (1970–1999)'},
    {'id': 'era_2000_2026', 'label': 'Modern Prestige'},
    {'id': 'awards_best_actor', 'label': 'Awards Vault'},
    {'id': 'specialty_cult_classics', 'label': 'Cult Classics'},
  ];

  @override
  void initState() {
    super.initState();
    StudioLotPresenceService.instance.addListener(_onServiceUpdated);
  }

  void _onServiceUpdated() {
    if (!mounted) return;
    final sent = _pendingSentChallenge;
    if (sent != null) {
      final latest = StudioLotPresenceService.instance.sentChallenges
          .where((c) => c.id == sent.id)
          .toList();
      if (latest.isNotEmpty) {
        _pendingSentChallenge = latest.first;
        if (latest.first.status == 'accepted') {
          Navigator.of(context).maybePop();
          return;
        }
      }
    }
    setState(() {});
  }

  @override
  void dispose() {
    StudioLotPresenceService.instance.removeListener(_onServiceUpdated);
    super.dispose();
  }

  Future<void> _sendChallenge() async {
    if (_sending) return;
    setState(() => _sending = true);
    HapticFeedback.heavyImpact();
    unawaited(SoundstageAudioController.instance.playTransitionBrassHit());

    final sent = await StudioLotPresenceService.instance.sendChallenge(
      targetProfileId: widget.targetProfileId,
      targetHandle: widget.targetHandle,
      matchMode: _selectedMode,
      sceneCategory: _selectedCategory,
      enableCurveball: _enableCurveball,
      enableStoneFaced: _enableStoneFaced,
    );

    if (!mounted) return;
    setState(() {
      _sending = false;
      _pendingSentChallenge = sent;
    });
  }

  @override
  Widget build(BuildContext context) {
    final pending = _pendingSentChallenge;

    return Container(
      decoration: const BoxDecoration(
        color: Color(0xFF0A0D16),
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(
          top: BorderSide(color: Color(0xFFFFD700), width: 2.0),
        ),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            20,
            18,
            20,
            MediaQuery.of(context).viewInsets.bottom + 24,
          ),
          child: pending != null
              ? _buildWaitingForResponseView(pending)
              : _buildSetupFormView(),
        ),
      ),
    );
  }

  Widget _buildSetupFormView() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            BoondocksAvatarPortrait(
              archetype: resolveAvatarArchetype(widget.targetAvatarId),
              size: 50,
              isSelected: true,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'DIRECT STAGE CHALLENGE',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFF0CB6D4),
                      letterSpacing: 1.0,
                    ),
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '⚔️ CHALLENGE @${widget.targetHandle.toUpperCase()}',
                      style: GoogleFonts.cinzel(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: const Color(0xFFFFD700),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.close_rounded, color: Color(0xFF94A3B8)),
            ),
          ],
        ),
        const SizedBox(height: 16),
        const Text(
          'CHOOSE MATCH FORMAT',
          style: TextStyle(
            fontFamily: 'monospace',
            fontSize: 10.5,
            fontWeight: FontWeight.w900,
            color: Color(0xFFF5DEB3),
          ),
        ),
        const SizedBox(height: 8),
        ..._formats.map((f) {
          final isSelected = _selectedMode == f['id'];
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() => _selectedMode = f['id']!);
              },
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: isSelected
                      ? const Color(0xFF281907)
                      : const Color(0xFF101522),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isSelected
                        ? const Color(0xFFFFD700)
                        : const Color(0xFF1E293B),
                    width: isSelected ? 1.8 : 1.0,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      isSelected
                          ? Icons.radio_button_checked_rounded
                          : Icons.radio_button_off_rounded,
                      color: isSelected
                          ? const Color(0xFFFFD700)
                          : const Color(0xFF64748B),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            f['title']!,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                          Text(
                            f['subtitle']!,
                            style: const TextStyle(
                              fontSize: 11,
                              color: Color(0xFF94A3B8),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }),
        const SizedBox(height: 10),
        const Text(
          'SCENE CATEGORY',
          style: TextStyle(
            fontFamily: 'monospace',
            fontSize: 10.5,
            fontWeight: FontWeight.w900,
            color: Color(0xFFF5DEB3),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: _categories.map((cat) {
            final selected = _selectedCategory == cat['id'];
            return ChoiceChip(
              selected: selected,
              selectedColor: const Color(0xFFFFD700),
              backgroundColor: const Color(0xFF121826),
              label: Text(
                cat['label']!,
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: selected ? const Color(0xFF07090E) : Colors.white,
                ),
              ),
              onSelected: (_) {
                HapticFeedback.selectionClick();
                setState(() => _selectedCategory = cat['id']!);
              },
            );
          }).toList(growable: false),
        ),
        const SizedBox(height: 12),
        SwitchListTile.adaptive(
          contentPadding: EdgeInsets.zero,
          activeTrackColor: const Color(0xFF0CB6D4),
          title: const Text(
            '15s Surprise Curveball Twist',
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
          value: _enableCurveball,
          onChanged: (v) => setState(() => _enableCurveball = v),
        ),
        SwitchListTile.adaptive(
          contentPadding: EdgeInsets.zero,
          activeTrackColor: const Color(0xFFE11342),
          title: const Text(
            'Stone-Faced No-Laugh Hazard',
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
          value: _enableStoneFaced,
          onChanged: (v) => setState(() => _enableStoneFaced = v),
        ),
        const SizedBox(height: 14),
        SizedBox(
          height: 54,
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFFFD700),
              foregroundColor: const Color(0xFF07090E),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            onPressed: _sending ? null : _sendChallenge,
            icon: const Icon(Icons.send_rounded),
            label: Text(
              _sending ? 'CREATING ROOM...' : '🎬 SEND CHALLENGE',
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 14,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildWaitingForResponseView(PlayerChallengeRecord pending) {
    final bool isDeclined = pending.status == 'declined';
    final bool isExpired = pending.status == 'expired' || pending.isExpired;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 8),
        BoondocksAvatarPortrait(
          archetype: resolveAvatarArchetype(widget.targetAvatarId),
          size: 72,
          isSelected: true,
        ),
        const SizedBox(height: 14),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            isDeclined
                ? '@${widget.targetHandle.toUpperCase()} DECLINED'
                : isExpired
                    ? 'CHALLENGE EXPIRED'
                    : 'WAITING FOR @${widget.targetHandle.toUpperCase()} TO ACCEPT (${pending.secondsRemaining}s)...',
            style: GoogleFonts.cinzel(
              fontSize: 17,
              fontWeight: FontWeight.w900,
              color: isDeclined || isExpired
                  ? const Color(0xFFFCA5A5)
                  : const Color(0xFFFFD700),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Room #${pending.roomCode} reserved · ${pending.matchModeLabel}',
          style: const TextStyle(
            fontFamily: 'monospace',
            fontSize: 11.5,
            color: Color(0xFF94A3B8),
          ),
        ),
        const SizedBox(height: 18),
        if (!isDeclined && !isExpired)
          const LinearProgressIndicator(
            color: Color(0xFFFFD700),
            backgroundColor: Color(0xFF1E293B),
          ),
        const SizedBox(height: 18),
        SizedBox(
          width: double.infinity,
          height: 50,
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFFFCA5A5),
              side: const BorderSide(color: Color(0xFFE11342), width: 1.5),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            onPressed: () async {
              if (!isDeclined && !isExpired) {
                await StudioLotPresenceService.instance
                    .cancelSentChallenge(pending);
              }
              if (mounted) Navigator.of(context).pop();
            },
            child: Text(
              isDeclined || isExpired ? 'CLOSE' : 'CANCEL CHALLENGE',
              style: const TextStyle(
                fontFamily: 'monospace',
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
