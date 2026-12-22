import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'feature_tutorial_theater.dart';
import 'mode_setup_config.dart';
import 'soundstage_audio_controller.dart';

/// Full-screen Pre-Game Mode Setup Deck with pinned 16:9 Live Animated Feature
/// Tutorial Theater.
///
/// Shown BEFORE entering Single Player or Multiplayer so every toggleable rule
/// lives cleanly in one tactile Soundboard Deck (keeping the live Soundstage
/// HUD uncluttered). Flipping any toggle, tapping any pill, or tapping `? DEMO`
/// immediately swaps the top Theater to that feature's looping animation.
class ModeSetupDeckScreen extends StatefulWidget {
  final ModeSetupScope scope;
  final VoidCallback onEnterMode;
  final String? confirmLabel;

  const ModeSetupDeckScreen({
    super.key,
    required this.scope,
    required this.onEnterMode,
    this.confirmLabel,
  });

  @override
  State<ModeSetupDeckScreen> createState() => _ModeSetupDeckScreenState();
}

class _ModeSetupDeckScreenState extends State<ModeSetupDeckScreen> {
  final ModeSetupController _controller = ModeSetupController.instance;
  late FeatureTutorialKey _selectedTutorial;
  String _highlightedCardId = 'pacing';

  @override
  void initState() {
    super.initState();
    _selectedTutorial = widget.scope == ModeSetupScope.singlePlayer
        ? FeatureTutorialKey.guidedFlowWrap
        : FeatureTutorialKey.multiplayerFixedTimer;
    _controller.addListener(_onConfigChanged);
    unawaited(_controller.ensureLoaded());
  }

  void _onConfigChanged() {
    if (!mounted) return;
    setState(() {});
  }

  @override
  void dispose() {
    _controller.removeListener(_onConfigChanged);
    super.dispose();
  }

  ModeSetupConfig get _cfg => _controller.activeConfigFor(widget.scope);

  void _focusTutorial(FeatureTutorialKey key, String cardId) {
    HapticFeedback.selectionClick();
    unawaited(SoundstageAudioController.instance.playClickSfx());
    if (!mounted) return;
    setState(() {
      _selectedTutorial = key;
      _highlightedCardId = cardId;
    });
  }

  Future<void> _updateConfig(
    ModeSetupConfig next, {
    required FeatureTutorialKey tutorialKey,
    required String cardId,
  }) async {
    _focusTutorial(tutorialKey, cardId);
    await _controller.updateConfig(widget.scope, next);
  }

  ({String label, bool active}) _statusForSelectedTutorial() {
    final c = _cfg;
    switch (_selectedTutorial) {
      case FeatureTutorialKey.guidedFlowWrap:
        return (label: c.pacingMode.shortChipLabel, active: true);
      case FeatureTutorialKey.underLensBeats:
        return (
          label: '${c.teleprompterPlacement.label} · ${c.guidanceLevel.label}',
          active: true,
        );
      case FeatureTutorialKey.curveballForeshadow:
        return (
          label: c.improvCurveballEnabled ? 'ON · 2.5s FORESHADOW' : 'OFF',
          active: c.improvCurveballEnabled,
        );
      case FeatureTutorialKey.stoneFacedHazard:
        return (
          label: c.stoneFacedHazardEnabled ? 'ON · HAZARD ACTIVE' : 'OFF',
          active: c.stoneFacedHazardEnabled,
        );
      case FeatureTutorialKey.duetCoStarBeacon:
        if (widget.scope == ModeSetupScope.multiplayer) {
          return (
            label: c.multiplayerFormat.label,
            active: true,
          );
        }
        return (
          label: c.aiCoStarReaderEnabled ? 'ON · AI CO-STAR' : 'OFF',
          active: c.aiCoStarReaderEnabled,
        );
      case FeatureTutorialKey.voiceRadioDrama:
        return (
          label: c.voiceOnlyRadioMode ? 'ON · RADIO DRAMA' : 'OFF · VIDEO ON',
          active: c.voiceOnlyRadioMode,
        );
      case FeatureTutorialKey.multiplayerFixedTimer:
        return (label: c.pacingMode.shortChipLabel, active: true);
      case FeatureTutorialKey.calibrationJudging:
        return (label: c.judgingSummaryLabel, active: true);
    }
  }

  Widget _buildHeaderBar() {
    final Color scopeAccent = widget.scope == ModeSetupScope.singlePlayer
        ? const Color(0xFFFFD700)
        : const Color(0xFFE11342);
    return Row(
      children: [
        SizedBox(
          width: 48,
          height: 48,
          child: IconButton(
            style: IconButton.styleFrom(
              backgroundColor: const Color(0xCC111625),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: const BorderSide(color: Color(0x55F5DEB3)),
              ),
            ),
            onPressed: () {
              HapticFeedback.selectionClick();
              Navigator.of(context).pop();
            },
            icon: const Icon(Icons.arrow_back_rounded),
          ),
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
                  widget.scope.title,
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.0,
                    color: scopeAccent,
                  ),
                ),
              ),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  'FLIP ANY SWITCH OR TAP ? DEMO TO PREVIEW',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                    color: Colors.white.withValues(alpha: 0.72),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          height: 48,
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFFF5DEB3),
              side: const BorderSide(color: Color(0x88F5DEB3), width: 1.2),
              backgroundColor: const Color(0xB30F1524),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () {
              HapticFeedback.mediumImpact();
              unawaited(SoundstageAudioController.instance.playClickSfx());
              unawaited(_controller.resetToDefaults(widget.scope));
              _focusTutorial(
                widget.scope == ModeSetupScope.singlePlayer
                    ? FeatureTutorialKey.guidedFlowWrap
                    : FeatureTutorialKey.multiplayerFixedTimer,
                'pacing',
              );
            },
            icon: const Icon(Icons.restart_alt_rounded, size: 16),
            label: const FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                'RESET',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 10.5,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSoundboardCard({
    required String cardId,
    required FeatureTutorialKey tutorialKey,
    required IconData icon,
    required Color accentColor,
    required String title,
    required String subtitle,
    Widget? trailingControl,
    Widget? bottomSegmentedControls,
  }) {
    final bool isSelected = _highlightedCardId == cardId;
    return GestureDetector(
      onTap: () => _focusTutorial(tutorialKey, cardId),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: isSelected
              ? const Color(0xFF131A2C)
              : const Color(0xFF0C101B),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected
                ? const Color(0xFFFFD700)
                : accentColor.withValues(alpha: 0.32),
            width: isSelected ? 1.8 : 1.1,
          ),
          boxShadow: isSelected
              ? <BoxShadow>[
                  BoxShadow(
                    color: const Color(0xFFFFD700).withValues(alpha: 0.18),
                    blurRadius: 16,
                    spreadRadius: 1,
                  ),
                ]
              : const <BoxShadow>[],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: accentColor.withValues(alpha: 0.55),
                    ),
                  ),
                  child: Icon(icon, size: 19, color: accentColor),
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
                          title,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.fade,
                        style: const TextStyle(
                          fontSize: 11.2,
                          height: 1.25,
                          color: Color(0xFF94A3B8),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                SizedBox(
                  height: 48,
                  child: TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      foregroundColor: const Color(0xFF0CB6D4),
                    ),
                    onPressed: () => _focusTutorial(tutorialKey, cardId),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0x220CB6D4),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: const Color(0x880CB6D4),
                        ),
                      ),
                      child: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          '? DEMO',
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 9.2,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFF0CB6D4),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (trailingControl != null) trailingControl,
              ],
            ),
            if (bottomSegmentedControls != null) ...[
              const SizedBox(height: 10),
              bottomSegmentedControls,
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildSegmentedPills<T>({
    required List<({T value, String label})> options,
    required T selectedValue,
    required Color accentColor,
    required ValueChanged<T> onSelected,
  }) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: options.map((opt) {
        final bool active = opt.value == selectedValue;
        return InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => onSelected(opt.value),
          child: Container(
            constraints: const BoxConstraints(minHeight: 48, minWidth: 74),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: active
                  ? accentColor.withValues(alpha: 0.22)
                  : const Color(0xFF080C15),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: active
                    ? accentColor
                    : Colors.white.withValues(alpha: 0.16),
                width: active ? 1.5 : 1.0,
              ),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                opt.label,
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 11.0,
                  fontWeight: FontWeight.w900,
                  color: active ? Colors.white : const Color(0xFF94A3B8),
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildToggleChip({
    required String label,
    required bool active,
    required Color accentColor,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: active
              ? accentColor.withValues(alpha: 0.22)
              : const Color(0xFF080C15),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color:
                active ? accentColor : Colors.white.withValues(alpha: 0.16),
            width: active ? 1.5 : 1.0,
          ),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: 10.8,
              fontWeight: FontWeight.w900,
              color: active ? Colors.white : const Color(0xFF94A3B8),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildSinglePlayerCards() {
    final c = _cfg;
    return <Widget>[
      _buildSoundboardCard(
        cardId: 'pacing',
        tutorialKey: FeatureTutorialKey.guidedFlowWrap,
        icon: Icons.speed_rounded,
        accentColor: const Color(0xFFFFD700),
        title: 'Take Pacing Mode',
        subtitle:
            'Wrap-When-Done (default) lets you finish lines at your own acting pace.',
        bottomSegmentedControls: _buildSegmentedPills<TakePacingMode>(
          accentColor: const Color(0xFFFFD700),
          selectedValue: c.pacingMode,
          options: const <({TakePacingMode value, String label})>[
            (value: TakePacingMode.wrapWhenDone, label: 'Wrap-When-Done [DEFAULT]'),
            (value: TakePacingMode.standardTimed, label: 'Standard 30s'),
            (value: TakePacingMode.relaxedPlus15, label: 'Relaxed +15s'),
          ],
          onSelected: (mode) => unawaited(
            _updateConfig(
              c.copyWith(pacingMode: mode),
              tutorialKey: FeatureTutorialKey.guidedFlowWrap,
              cardId: 'pacing',
            ),
          ),
        ),
      ),
      _buildSoundboardCard(
        cardId: 'guidance',
        tutorialKey: FeatureTutorialKey.underLensBeats,
        icon: Icons.layers_rounded,
        accentColor: const Color(0xFF0CB6D4),
        title: 'Stage Guidance Level',
        subtitle:
            'Choose Full coaching HUD, Minimal clean cues, or stripped Pro cinema monitor.',
        bottomSegmentedControls: _buildSegmentedPills<StageGuidanceLevel>(
          accentColor: const Color(0xFF0CB6D4),
          selectedValue: c.guidanceLevel,
          options: const <({StageGuidanceLevel value, String label})>[
            (value: StageGuidanceLevel.full, label: 'FULL'),
            (value: StageGuidanceLevel.minimal, label: 'MINIMAL'),
            (value: StageGuidanceLevel.pro, label: 'PRO'),
          ],
          onSelected: (level) => unawaited(
            _updateConfig(
              c.copyWith(guidanceLevel: level),
              tutorialKey: FeatureTutorialKey.underLensBeats,
              cardId: 'guidance',
            ),
          ),
        ),
      ),
      _buildSoundboardCard(
        cardId: 'teleprompter',
        tutorialKey: FeatureTutorialKey.underLensBeats,
        icon: Icons.visibility_rounded,
        accentColor: const Color(0xFF0CB6D4),
        title: 'Teleprompter Placement',
        subtitle:
            'Under-Lens Eye-Line keeps your gaze locked directly on the camera lens.',
        bottomSegmentedControls: _buildSegmentedPills<TeleprompterPlacement>(
          accentColor: const Color(0xFF0CB6D4),
          selectedValue: c.teleprompterPlacement,
          options: const <({TeleprompterPlacement value, String label})>[
            (
              value: TeleprompterPlacement.underLensStrip,
              label: 'Under-Lens Eye-Line'
            ),
            (
              value: TeleprompterPlacement.lowerThirdClassic,
              label: 'Lower-Third'
            ),
          ],
          onSelected: (pos) => unawaited(
            _updateConfig(
              c.copyWith(teleprompterPlacement: pos),
              tutorialKey: FeatureTutorialKey.underLensBeats,
              cardId: 'teleprompter',
            ),
          ),
        ),
      ),
      _buildSoundboardCard(
        cardId: 'curveball',
        tutorialKey: FeatureTutorialKey.curveballForeshadow,
        icon: Icons.bolt_rounded,
        accentColor: const Color(0xFFF59E0B),
        title: 'Midpoint Improv Curveball',
        subtitle:
            'Sentence-boundary wildcard twist preceded by a calm 2.5s silent foreshadow.',
        trailingControl: Switch.adaptive(
          value: c.improvCurveballEnabled,
          activeThumbColor: const Color(0xFFF59E0B),
          onChanged: (v) => unawaited(
            _updateConfig(
              c.copyWith(improvCurveballEnabled: v),
              tutorialKey: FeatureTutorialKey.curveballForeshadow,
              cardId: 'curveball',
            ),
          ),
        ),
      ),
      _buildSoundboardCard(
        cardId: 'stone_faced',
        tutorialKey: FeatureTutorialKey.stoneFacedHazard,
        icon: Icons.sentiment_neutral_rounded,
        accentColor: const Color(0xFFE11342),
        title: 'Stone-Faced No-Laugh Hazard',
        subtitle:
            'Hold deadpan composure without cracking a smile while distractions fire.',
        trailingControl: Switch.adaptive(
          value: c.stoneFacedHazardEnabled,
          activeThumbColor: const Color(0xFFE11342),
          onChanged: (v) => unawaited(
            _updateConfig(
              c.copyWith(stoneFacedHazardEnabled: v),
              tutorialKey: FeatureTutorialKey.stoneFacedHazard,
              cardId: 'stone_faced',
            ),
          ),
        ),
      ),
      _buildSoundboardCard(
        cardId: 'radio',
        tutorialKey: FeatureTutorialKey.voiceRadioDrama,
        icon: Icons.mic_rounded,
        accentColor: const Color(0xFFA855F7),
        title: 'Voice-Only Radio Drama',
        subtitle:
            'Disable camera video and compete strictly on vocal projection and cadence.',
        trailingControl: Switch.adaptive(
          value: c.voiceOnlyRadioMode,
          activeThumbColor: const Color(0xFFA855F7),
          onChanged: (v) => unawaited(
            _updateConfig(
              c.copyWith(voiceOnlyRadioMode: v),
              tutorialKey: FeatureTutorialKey.voiceRadioDrama,
              cardId: 'radio',
            ),
          ),
        ),
      ),
      _buildSoundboardCard(
        cardId: 'costar',
        tutorialKey: FeatureTutorialKey.duetCoStarBeacon,
        icon: Icons.record_voice_over_rounded,
        accentColor: const Color(0xFF0CB6D4),
        title: 'AI Co-Star Reader',
        subtitle:
            'Play pre-rendered Co-Star & Boss Rival voice lines with half-duplex echo guard.',
        trailingControl: Switch.adaptive(
          value: c.aiCoStarReaderEnabled,
          activeThumbColor: const Color(0xFF0CB6D4),
          onChanged: (v) => unawaited(
            _updateConfig(
              c.copyWith(aiCoStarReaderEnabled: v),
              tutorialKey: FeatureTutorialKey.duetCoStarBeacon,
              cardId: 'costar',
            ),
          ),
        ),
      ),
      _buildSoundboardCard(
        cardId: 'practice',
        tutorialKey: FeatureTutorialKey.guidedFlowWrap,
        icon: Icons.replay_circle_filled_rounded,
        accentColor: const Color(0xFF10B981),
        title: 'Pre-Take Practice Pass Shortcut',
        subtitle:
            'Show a 0-token, no-camera Practice Run button during Script Rehearsal.',
        trailingControl: Switch.adaptive(
          value: c.practicePassShortcutEnabled,
          activeThumbColor: const Color(0xFF10B981),
          onChanged: (v) => unawaited(
            _updateConfig(
              c.copyWith(practicePassShortcutEnabled: v),
              tutorialKey: FeatureTutorialKey.guidedFlowWrap,
              cardId: 'practice',
            ),
          ),
        ),
      ),
      _buildSoundboardCard(
        cardId: 'judging',
        tutorialKey: FeatureTutorialKey.calibrationJudging,
        icon: Icons.auto_awesome_rounded,
        accentColor: const Color(0xFF10B981),
        title: 'Judging Mix · ${c.judgingSummaryLabel}',
        subtitle:
            '100% AI Director default with optional Social Scorecard sharing weight.',
        bottomSegmentedControls: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _buildToggleChip(
              label: '🤖 AI DIRECTOR (${c.normalizedAiPct}%)',
              active: c.aiJudgingEnabled,
              accentColor: const Color(0xFF10B981),
              onTap: () => unawaited(
                _updateConfig(
                  c.copyWith(aiJudgingEnabled: !c.aiJudgingEnabled),
                  tutorialKey: FeatureTutorialKey.calibrationJudging,
                  cardId: 'judging',
                ),
              ),
            ),
            _buildToggleChip(
              label: '📣 SOCIAL SCORECARD (${c.normalizedSocialPct}%)',
              active: c.socialJudgingEnabled,
              accentColor: const Color(0xFF0CB6D4),
              onTap: () => unawaited(
                _updateConfig(
                  c.copyWith(socialJudgingEnabled: !c.socialJudgingEnabled),
                  tutorialKey: FeatureTutorialKey.calibrationJudging,
                  cardId: 'judging',
                ),
              ),
            ),
          ],
        ),
      ),
    ];
  }

  List<Widget> _buildMultiplayerCards() {
    final c = _cfg;
    return <Widget>[
      _buildSoundboardCard(
        cardId: 'pacing',
        tutorialKey: FeatureTutorialKey.multiplayerFixedTimer,
        icon: Icons.timer_rounded,
        accentColor: const Color(0xFFE11342),
        title: 'Fixed Round Timer',
        subtitle:
            'Synchronized round countdown keeping every cast member on an even clock.',
        bottomSegmentedControls: _buildSegmentedPills<TakePacingMode>(
          accentColor: const Color(0xFFE11342),
          selectedValue: c.pacingMode,
          options: const <({TakePacingMode value, String label})>[
            (value: TakePacingMode.fixed30s, label: '30s [DEFAULT]'),
            (value: TakePacingMode.fixed45s, label: '45s'),
            (value: TakePacingMode.fixed60s, label: '60s'),
          ],
          onSelected: (mode) => unawaited(
            _updateConfig(
              c.copyWith(pacingMode: mode),
              tutorialKey: FeatureTutorialKey.multiplayerFixedTimer,
              cardId: 'pacing',
            ),
          ),
        ),
      ),
      _buildSoundboardCard(
        cardId: 'format',
        tutorialKey: FeatureTutorialKey.duetCoStarBeacon,
        icon: Icons.groups_rounded,
        accentColor: const Color(0xFFFFD700),
        title: 'Match Format',
        subtitle:
            'Pick Ensemble Soundstage, 2-Player Screen Test Duet, or 3-Act Tournament.',
        bottomSegmentedControls: _buildSegmentedPills<MultiplayerFormatOption>(
          accentColor: const Color(0xFFFFD700),
          selectedValue: c.multiplayerFormat,
          options: const <({MultiplayerFormatOption value, String label})>[
            (
              value: MultiplayerFormatOption.ensembleSoundstage,
              label: 'Ensemble'
            ),
            (
              value: MultiplayerFormatOption.screenTestDuet,
              label: 'Screen Test Duet'
            ),
            (
              value: MultiplayerFormatOption.threeActTournament,
              label: '3-Act Tournament'
            ),
          ],
          onSelected: (fmt) => unawaited(
            _updateConfig(
              c.copyWith(multiplayerFormat: fmt),
              tutorialKey: FeatureTutorialKey.duetCoStarBeacon,
              cardId: 'format',
            ),
          ),
        ),
      ),
      _buildSoundboardCard(
        cardId: 'judging',
        tutorialKey: FeatureTutorialKey.calibrationJudging,
        icon: Icons.auto_awesome_rounded,
        accentColor: const Color(0xFF10B981),
        title: 'Tri-Modal Judging · ${c.judgingSummaryLabel}',
        subtitle:
            'Toggle AI, Peer, and Social judging with automatic 100% live normalization.',
        bottomSegmentedControls: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _buildToggleChip(
              label: '🤖 AI (${c.normalizedAiPct}%)',
              active: c.aiJudgingEnabled,
              accentColor: const Color(0xFF10B981),
              onTap: () => unawaited(
                _updateConfig(
                  c.copyWith(aiJudgingEnabled: !c.aiJudgingEnabled),
                  tutorialKey: FeatureTutorialKey.calibrationJudging,
                  cardId: 'judging',
                ),
              ),
            ),
            _buildToggleChip(
              label: '🎭 PEER (${c.normalizedPeerPct}%)',
              active: c.peerJudgingEnabled,
              accentColor: const Color(0xFFFFD700),
              onTap: () => unawaited(
                _updateConfig(
                  c.copyWith(peerJudgingEnabled: !c.peerJudgingEnabled),
                  tutorialKey: FeatureTutorialKey.calibrationJudging,
                  cardId: 'judging',
                ),
              ),
            ),
            _buildToggleChip(
              label: '📣 SOCIAL (${c.normalizedSocialPct}%)',
              active: c.socialJudgingEnabled,
              accentColor: const Color(0xFF0CB6D4),
              onTap: () => unawaited(
                _updateConfig(
                  c.copyWith(socialJudgingEnabled: !c.socialJudgingEnabled),
                  tutorialKey: FeatureTutorialKey.calibrationJudging,
                  cardId: 'judging',
                ),
              ),
            ),
          ],
        ),
      ),
      _buildSoundboardCard(
        cardId: 'curveball',
        tutorialKey: FeatureTutorialKey.curveballForeshadow,
        icon: Icons.bolt_rounded,
        accentColor: const Color(0xFFF59E0B),
        title: 'Midpoint Curveball & Twist Cards',
        subtitle:
            'Fire sentence-boundary twists with 2.5s foreshadow and Backstage Director cards.',
        trailingControl: Switch.adaptive(
          value: c.improvCurveballEnabled && c.directorTwistCardsEnabled,
          activeThumbColor: const Color(0xFFF59E0B),
          onChanged: (v) => unawaited(
            _updateConfig(
              c.copyWith(
                improvCurveballEnabled: v,
                directorTwistCardsEnabled: v,
              ),
              tutorialKey: FeatureTutorialKey.curveballForeshadow,
              cardId: 'curveball',
            ),
          ),
        ),
      ),
      _buildSoundboardCard(
        cardId: 'stone_faced',
        tutorialKey: FeatureTutorialKey.stoneFacedHazard,
        icon: Icons.sentiment_neutral_rounded,
        accentColor: const Color(0xFFE11342),
        title: 'Stone-Faced No-Laugh Hazard',
        subtitle:
            'Rivals try to break your poker face — any crack triggers a hazard deduction.',
        trailingControl: Switch.adaptive(
          value: c.stoneFacedHazardEnabled,
          activeThumbColor: const Color(0xFFE11342),
          onChanged: (v) => unawaited(
            _updateConfig(
              c.copyWith(stoneFacedHazardEnabled: v),
              tutorialKey: FeatureTutorialKey.stoneFacedHazard,
              cardId: 'stone_faced',
            ),
          ),
        ),
      ),
      _buildSoundboardCard(
        cardId: 'hype',
        tutorialKey: FeatureTutorialKey.multiplayerFixedTimer,
        icon: Icons.celebration_rounded,
        accentColor: const Color(0xFFE11342),
        title: 'Audience Hype Deck',
        subtitle:
            'Enable live Rose, Tomato, and Standing Ovation reactions from Backstage.',
        trailingControl: Switch.adaptive(
          value: c.audienceHypeDeckEnabled,
          activeThumbColor: const Color(0xFFE11342),
          onChanged: (v) => unawaited(
            _updateConfig(
              c.copyWith(audienceHypeDeckEnabled: v),
              tutorialKey: FeatureTutorialKey.multiplayerFixedTimer,
              cardId: 'hype',
            ),
          ),
        ),
      ),
      _buildSoundboardCard(
        cardId: 'radio',
        tutorialKey: FeatureTutorialKey.voiceRadioDrama,
        icon: Icons.mic_rounded,
        accentColor: const Color(0xFFA855F7),
        title: 'Voice-Only Radio Drama',
        subtitle:
            'Turn off live camera feeds for pure voice-acting theater battles.',
        trailingControl: Switch.adaptive(
          value: c.voiceOnlyRadioMode,
          activeThumbColor: const Color(0xFFA855F7),
          onChanged: (v) => unawaited(
            _updateConfig(
              c.copyWith(voiceOnlyRadioMode: v),
              tutorialKey: FeatureTutorialKey.voiceRadioDrama,
              cardId: 'radio',
            ),
          ),
        ),
      ),
      _buildSoundboardCard(
        cardId: 'guidance',
        tutorialKey: FeatureTutorialKey.underLensBeats,
        icon: Icons.layers_rounded,
        accentColor: const Color(0xFF0CB6D4),
        title: 'Stage Guidance Level',
        subtitle:
            'Choose Full coaching HUD, Minimal cues, or stripped Pro cinema monitor.',
        bottomSegmentedControls: _buildSegmentedPills<StageGuidanceLevel>(
          accentColor: const Color(0xFF0CB6D4),
          selectedValue: c.guidanceLevel,
          options: const <({StageGuidanceLevel value, String label})>[
            (value: StageGuidanceLevel.full, label: 'FULL'),
            (value: StageGuidanceLevel.minimal, label: 'MINIMAL'),
            (value: StageGuidanceLevel.pro, label: 'PRO'),
          ],
          onSelected: (level) => unawaited(
            _updateConfig(
              c.copyWith(guidanceLevel: level),
              tutorialKey: FeatureTutorialKey.underLensBeats,
              cardId: 'guidance',
            ),
          ),
        ),
      ),
      _buildSoundboardCard(
        cardId: 'teleprompter',
        tutorialKey: FeatureTutorialKey.underLensBeats,
        icon: Icons.visibility_rounded,
        accentColor: const Color(0xFF0CB6D4),
        title: 'Teleprompter Placement',
        subtitle:
            'Under-Lens Eye-Line docks lines right below your lens for natural gaze.',
        bottomSegmentedControls: _buildSegmentedPills<TeleprompterPlacement>(
          accentColor: const Color(0xFF0CB6D4),
          selectedValue: c.teleprompterPlacement,
          options: const <({TeleprompterPlacement value, String label})>[
            (
              value: TeleprompterPlacement.underLensStrip,
              label: 'Under-Lens Eye-Line'
            ),
            (
              value: TeleprompterPlacement.lowerThirdClassic,
              label: 'Lower-Third'
            ),
          ],
          onSelected: (pos) => unawaited(
            _updateConfig(
              c.copyWith(teleprompterPlacement: pos),
              tutorialKey: FeatureTutorialKey.underLensBeats,
              cardId: 'teleprompter',
            ),
          ),
        ),
      ),
    ];
  }

  Widget _buildStickyBottomBar() {
    final String label = widget.confirmLabel ?? widget.scope.enterCtaLabel;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
      decoration: BoxDecoration(
        color: const Color(0xF507090E),
        border: Border(
          top: BorderSide(
            color: const Color(0xFFFFD700).withValues(alpha: 0.35),
          ),
        ),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          width: double.infinity,
          height: 56,
          child: ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFFFD700),
              foregroundColor: const Color(0xFF07090E),
              elevation: 8,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(15),
              ),
            ),
            onPressed: () {
              HapticFeedback.heavyImpact();
              unawaited(SoundstageAudioController.instance.playClickSfx());
              _controller.applyToLegacyGameSettings(widget.scope);
              widget.onEnterMode();
            },
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.0,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final status = _statusForSelectedTutorial();
    final List<Widget> cards = widget.scope == ModeSetupScope.singlePlayer
        ? _buildSinglePlayerCards()
        : _buildMultiplayerCards();

    return Scaffold(
      backgroundColor: const Color(0xFF07090E),
      bottomNavigationBar: _buildStickyBottomBar(),
      body: SafeArea(
        bottom: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final bool wideDeck = constraints.maxWidth >= 840;
            if (wideDeck) {
              return Padding(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 0),
                child: Column(
                  children: [
                    _buildHeaderBar(),
                    const SizedBox(height: 14),
                    Expanded(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: (constraints.maxWidth * 0.44)
                                .clamp(340.0, 520.0)
                                .toDouble(),
                            child: SingleChildScrollView(
                              padding: const EdgeInsets.only(bottom: 96),
                              child: FeatureTutorialTheater(
                                tutorialKey: _selectedTutorial,
                                statusLabel: status.label,
                                statusActive: status.active,
                              ),
                            ),
                          ),
                          const SizedBox(width: 18),
                          Expanded(
                            child: SingleChildScrollView(
                              physics: const ClampingScrollPhysics(),
                              padding: const EdgeInsets.only(bottom: 100),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  for (int i = 0; i < cards.length; i++) ...[
                                    if (i > 0) const SizedBox(height: 14),
                                    cards[i],
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }

            // Compact mobile portrait layout: pinned top 16:9 Theater + smooth scrollable Soundboard cards
            final double theaterMediaHeight =
                (constraints.maxHeight * 0.24).clamp(138.0, 178.0).toDouble();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildHeaderBar(),
                      const SizedBox(height: 10),
                      FeatureTutorialTheater(
                        tutorialKey: _selectedTutorial,
                        statusLabel: status.label,
                        statusActive: status.active,
                        mediaHeight: theaterMediaHeight,
                        compactCopy: true,
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    physics: const ClampingScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(14, 6, 14, 100),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (int i = 0; i < cards.length; i++) ...[
                          if (i > 0) const SizedBox(height: 14),
                          cards[i],
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
