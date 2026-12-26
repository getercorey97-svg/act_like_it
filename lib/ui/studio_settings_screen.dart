import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import '../camera/voice_teleprompter_aligner.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../audio/voice_baseline.dart';
import '../audio/voice_calibration_sheet.dart';
import '../auth/auth_service.dart';
import '../auth/login_screen.dart';
import '../biometrics/biometric_calibration_studio_sheet.dart';
import '../biometrics/calibration_persistence_service.dart';
import '../camera/neutral_face_baseline.dart';
import '../camera/neutral_face_calibration_sheet.dart';
import '../legal/legal_documents_screen.dart';
import '../qa/qa_overlay.dart';
import '../services/hardware_profile_service.dart';
import '../services/studio_permissions_service.dart';
import '../story/living_media_card.dart';
import 'crisp_cinema_backdrop.dart';
import 'founder_command_dashboard.dart';
import 'game_settings_modal.dart';
import 'soundstage_audio_controller.dart';
import 'studio_permissions_gate_sheet.dart';
import 'studio_quick_jump_bar.dart';
import 'system_health_table.dart';
import 'transitions.dart';

/// Quick-jump anchor categories inside [StudioSettingsScreen].
enum StudioSettingsSection {
  audio,
  calib,
  gameplay,
  account,
}

/// 100% Centralized Executive Control Room Settings Command Dashboard.
///
/// Houses EVERY studio preference in a single unified destination:
/// 1. **Audio & Mix**: Master, Music, Paparazzi/Set SFX, Co-Star Voice, Click SFX,
///    and Bluetooth/AirPods audio route guard.
/// 2. **Cam, Mic & Calib**: 3-Minute 3D Facial & Forensic Vocal Studio, 5s Neutral
///    Face & 5s Voice Baselines, Auto-Hardware Profile (`AUTO|ULTRA|BALANCED|SAVER`),
///    and Studio Permissions clearance.
/// 3. **Gameplay & Privacy**: Default round timer (`15s|30s|60s`), AI Director
///    judging default, Teleprompter Auto-Pace Fallback, Clean Broadcast Mode,
///    18+ Speakeasy Age-Gate status, Beta Bug Overlay, and Anonymized AI Metrics.
/// 4. **Account & System**: Actor identity card, System Health diagnostics table,
///    Legal/Privacy/Data Deletion, Founder Command Dashboard (Founder-only),
///    and Sign Out.
class StudioSettingsScreen extends StatefulWidget {
  const StudioSettingsScreen({
    super.key,
    this.initialSection = StudioSettingsSection.audio,
  });

  final StudioSettingsSection initialSection;

  @override
  State<StudioSettingsScreen> createState() => _StudioSettingsScreenState();
}

class _StudioSettingsScreenState extends State<StudioSettingsScreen> {
  static const String _kDefaultTimerPrefsKey =
      'studio_settings_default_round_seconds_v1';
  static const String _kSpeakeasyUnlockedPrefsKey =
      'speakeasy_18_plus_verified_v1';

  final ScrollController _scrollController = ScrollController();
  final GlobalKey _audioSectionKey = GlobalKey();
  final GlobalKey _calibSectionKey = GlobalKey();
  final GlobalKey _gameplaySectionKey = GlobalKey();
  final GlobalKey _accountSectionKey = GlobalKey();

  late StudioSettingsSection _activeSection;
  bool _isProgrammaticScroll = false;
  Timer? _programmaticScrollTimer;
  NeutralFaceBaseline? _faceBaseline;
  VoiceBaseline? _voiceBaseline;

  bool _cleanBroadcast =
      GameSettingsModal.latestConfig.cleanBroadcastScreenShareMode;
  bool _autoPaceFallback =
      GameSettingsModal.latestConfig.teleprompterAutoPaceFallback;
  bool _betaBugOverlayOptIn =
      QaTelemetryRepository.betaOverlayOptInNotifier.value;
  int _defaultRoundSeconds = 30;
  bool _speakeasyAgeVerified = false;
  bool _signingOut = false;

  @override
  void initState() {
    super.initState();
    _activeSection = widget.initialSection;
    _scrollController.addListener(_handleSettingsScrollSpy);
    unawaited(
      SoundstageAudioController.instance.enterZone(SoundstageZone.vipLounge),
    );
    unawaited(HardwareProfileService.instance.ensureInitialized());
    unawaited(StudioPermissionsService.instance.checkAllPermissions());
    unawaited(_loadBaselines());
    unawaited(_loadStudioPrefs());
    unawaited(_loadBetaOverlayOptIn());

    if (widget.initialSection != StudioSettingsSection.audio) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _jumpToSection(widget.initialSection);
      });
    }
  }

  @override
  void dispose() {
    _programmaticScrollTimer?.cancel();
    _scrollController.removeListener(_handleSettingsScrollSpy);
    _scrollController.dispose();
    super.dispose();
  }

  void _handleSettingsScrollSpy() {
    if (_isProgrammaticScroll || !mounted || !_scrollController.hasClients) {
      return;
    }
    final pos = _scrollController.position;
    StudioSettingsSection detected = StudioSettingsSection.audio;
    if (pos.maxScrollExtent > 0 && pos.pixels >= pos.maxScrollExtent - 28.0) {
      detected = StudioSettingsSection.account;
    } else {
      const double headerCutoffY = 290.0;
      final List<(StudioSettingsSection, GlobalKey)> sections =
          <(StudioSettingsSection, GlobalKey)>[
        (StudioSettingsSection.audio, _audioSectionKey),
        (StudioSettingsSection.calib, _calibSectionKey),
        (StudioSettingsSection.gameplay, _gameplaySectionKey),
        (StudioSettingsSection.account, _accountSectionKey),
      ];
      for (final (StudioSettingsSection sec, GlobalKey key) in sections) {
        final ctx = key.currentContext;
        if (ctx == null) continue;
        final renderObj = ctx.findRenderObject();
        if (renderObj is! RenderBox || !renderObj.hasSize) continue;
        final double dy = renderObj.localToGlobal(Offset.zero).dy;
        if (dy <= headerCutoffY) {
          detected = sec;
        }
      }
    }
    if (detected != _activeSection && mounted) {
      setState(() => _activeSection = detected);
    }
  }

  Future<void> _loadStudioPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final int savedTimer = prefs.getInt(_kDefaultTimerPrefsKey) ?? 30;
      final bool speakeasyOk =
          prefs.getBool(_kSpeakeasyUnlockedPrefsKey) ?? false;
      if (!mounted) return;
      setState(() {
        _defaultRoundSeconds =
            <int>[15, 30, 60].contains(savedTimer) ? savedTimer : 30;
        _speakeasyAgeVerified = speakeasyOk;
      });
    } catch (_) {}
  }

  Future<void> _setDefaultRoundSeconds(int seconds) async {
    HapticFeedback.selectionClick();
    if (!mounted) return;
    setState(() => _defaultRoundSeconds = seconds);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_kDefaultTimerPrefsKey, seconds);
    } catch (_) {}
  }

  Future<void> _toggleSpeakeasyAgeGate(bool unlocked) async {
    HapticFeedback.selectionClick();
    if (!mounted) return;
    setState(() => _speakeasyAgeVerified = unlocked);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kSpeakeasyUnlockedPrefsKey, unlocked);
    } catch (_) {}
  }

  void _jumpToSection(StudioSettingsSection section) {
    if (!mounted) return;
    _isProgrammaticScroll = true;
    _programmaticScrollTimer?.cancel();
    _programmaticScrollTimer = Timer(const Duration(milliseconds: 420), () {
      _isProgrammaticScroll = false;
    });
    setState(() => _activeSection = section);
    final GlobalKey targetKey;
    switch (section) {
      case StudioSettingsSection.audio:
        targetKey = _audioSectionKey;
        break;
      case StudioSettingsSection.calib:
        targetKey = _calibSectionKey;
        break;
      case StudioSettingsSection.gameplay:
        targetKey = _gameplaySectionKey;
        break;
      case StudioSettingsSection.account:
        targetKey = _accountSectionKey;
        break;
    }

    final ctx = targetKey.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 360),
        curve: Curves.easeOutCubic,
        alignment: 0.04,
      );
    }
  }

  Future<void> _openStudioPermissionsSheet() async {
    HapticFeedback.mediumImpact();
    await StudioPermissionsGateSheet.showIfNeeded(
      context,
      forceShow: true,
      contextHeadline: 'STUDIO PERMISSIONS & ACCESS',
    );
    if (!mounted) return;
    setState(() {});
  }

  Future<void> _loadBetaOverlayOptIn() async {
    final optIn = await QaTelemetryRepository.isUserOptInEnabled();
    if (!mounted) return;
    setState(() => _betaBugOverlayOptIn = optIn);
  }

  Future<void> _loadBaselines() async {
    final profile = AuthService.instance.currentProfile;
    final faceKey = NeutralFaceBaselineStore.resolveProfileKey(profile);
    final voiceKey = VoiceBaselineStore.resolveProfileKey(profile);
    final face = await NeutralFaceBaselineStore.loadForProfile(faceKey);
    final voice = await VoiceBaselineStore.loadForProfile(voiceKey);
    unawaited(
      CalibrationPersistenceService.instance.refreshActiveActorProfiles(
        profileId: faceKey,
        isGuest: AuthService.instance.isGuest || faceKey.startsWith('guest_'),
      ),
    );
    if (!mounted) return;
    setState(() {
      _faceBaseline = face;
      _voiceBaseline = voice;
    });
  }

  Future<void> _openBiometricStudio() async {
    HapticFeedback.mediumImpact();
    final profile = AuthService.instance.currentProfile;
    final profileKey = NeutralFaceBaselineStore.resolveProfileKey(profile);
    await BiometricCalibrationStudioSheet.show(
      context,
      profileId: profileKey,
      isGuest: AuthService.instance.isGuest || profileKey.startsWith('guest_'),
    );
    if (!mounted) return;
    await _loadBaselines();
  }

  Future<void> _runFaceCalibration() async {
    HapticFeedback.mediumImpact();
    final key = NeutralFaceBaselineStore.resolveProfileKey(
      AuthService.instance.currentProfile,
    );
    final result = await NeutralFaceCalibrationSheet.show(
      context,
      profileKey: key,
      existingBaseline: _faceBaseline,
    );
    if (!mounted) return;
    if (result != null) {
      setState(() => _faceBaseline = result);
    } else {
      await _loadBaselines();
    }
  }

  Future<void> _runVoiceCalibration() async {
    HapticFeedback.mediumImpact();
    final key = VoiceBaselineStore.resolveProfileKey(
      AuthService.instance.currentProfile,
    );
    final result = await VoiceCalibrationSheet.show(
      context,
      profileKey: key,
      existingBaseline: _voiceBaseline,
    );
    if (!mounted) return;
    if (result != null) {
      setState(() => _voiceBaseline = result);
    } else {
      await _loadBaselines();
    }
  }

  Future<void> _confirmAndSignOut() async {
    if (_signingOut) return;
    HapticFeedback.mediumImpact();
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) {
        return AlertDialog(
          backgroundColor: const Color(0xFF0E1320),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: Color(0xFFE11342), width: 1.5),
          ),
          title: Text(
            'SIGN OUT OF SOUNDSTAGE?',
            style: GoogleFonts.bebasNeue(
              fontSize: 22,
              letterSpacing: 1.4,
              color: const Color(0xFFFFD700),
            ),
          ),
          content: const Text(
            'Your permanent face & voice calibrations, stage handle, and avatar remain safely saved to your actor profile for your next sign-in.',
            style: TextStyle(
              fontSize: 12.5,
              color: Color(0xFFCBD5E1),
              height: 1.4,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogCtx).pop(false),
              child: const Text(
                'STAY ON SET',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF94A3B8),
                ),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFE11342),
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.of(dialogCtx).pop(true),
              child: const Text(
                'SIGN OUT',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) return;
    setState(() => _signingOut = true);
    try {
      await AuthService.instance.signOut();
    } catch (_) {}
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      BespokeTransitionEngine.buildRoute(
        destination: const LivingMarqueeLoginScreen(),
        type: BespokeTransitionType.crimsonVelvetCurtain,
      ),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final audio = SoundstageAudioController.instance;
    final hw = HardwareProfileService.instance;
    final auth = AuthService.instance;
    final profile = auth.currentProfile;
    final String handle = (profile?.username ?? 'GUEST').toUpperCase();
    final String rankTitle =
        (profile?.careerRankBadge ?? 'STUDIO NEWCOMER').toUpperCase();

    return Scaffold(
      backgroundColor: const Color(0xFF07090E),
      body: Stack(
        fit: StackFit.expand,
        children: [
          const CrispCinemaBackdrop(
            palette: CrispCinemaPalette.obsidianStudio,
            intensity: 0.72,
          ),
          SafeArea(
            child: ListenableBuilder(
          listenable: Listenable.merge(<Listenable>[
            audio,
            hw,
            auth,
            CalibrationPersistenceService.instance,
            StudioPermissionsService.instance,
          ]),
          builder: (context, _) {
            final calSvc = CalibrationPersistenceService.instance;
            final int faceSlots = calSvc.activeFacialProfile?.slotCount ?? 0;
            final int voiceSlots = calSvc.activeVocalProfile?.slotCount ?? 0;
            final double faceConf =
                calSvc.activeFacialProfile?.fusedTemplate?.confidenceScorePct ??
                    0.0;
            final double voiceConf =
                calSvc.activeVocalProfile?.fusedTemplate?.confidenceScorePct ??
                    0.0;
            final double masterLockPct = (faceSlots > 0 && voiceSlots > 0)
                ? ((faceConf + voiceConf) * 0.5)
                : (faceSlots > 0 ? faceConf * 0.5 : voiceConf * 0.5);

            return Column(
              children: [
                _buildExecutiveHeroHeader(
                  handle: handle,
                  rankTitle: rankTitle,
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                  child: StudioQuickJumpBar(
                    compact: true,
                    activeId: _activeSection.name,
                    items: <StudioQuickJumpItem>[
                      StudioQuickJumpItem(
                        id: StudioSettingsSection.audio.name,
                        label: 'Audio',
                        icon: Icons.graphic_eq_rounded,
                        accentColor: const Color(0xFFFFD700),
                        onTap: () =>
                            _jumpToSection(StudioSettingsSection.audio),
                      ),
                      StudioQuickJumpItem(
                        id: StudioSettingsSection.calib.name,
                        label: 'Cam & Calib',
                        icon: Icons.biotech_rounded,
                        accentColor: const Color(0xFF0CB6D4),
                        onTap: () =>
                            _jumpToSection(StudioSettingsSection.calib),
                      ),
                      StudioQuickJumpItem(
                        id: StudioSettingsSection.gameplay.name,
                        label: 'Gameplay',
                        icon: Icons.tune_rounded,
                        accentColor: const Color(0xFF10B981),
                        onTap: () =>
                            _jumpToSection(StudioSettingsSection.gameplay),
                      ),
                      StudioQuickJumpItem(
                        id: StudioSettingsSection.account.name,
                        label: 'Account',
                        icon: Icons.shield_rounded,
                        accentColor: const Color(0xFFE11342),
                        onTap: () =>
                            _jumpToSection(StudioSettingsSection.account),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    controller: _scrollController,
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 104),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // ====================================================
                        // SECTION 1: AUDIO & MIX
                        // ====================================================
                        KeyedSubtree(
                          key: _audioSectionKey,
                          child: _buildSectionHeader(
                            icon: Icons.music_note_rounded,
                            title: 'AUDIO & STUDIO MIXING CONSOLE',
                            accent: const Color(0xFFFFD700),
                          ),
                        ),
                        const SizedBox(height: 10),
                        _buildAudioMixerCard(audio),
                        const SizedBox(height: 22),

                        // ====================================================
                        // SECTION 2: CAM, MIC & CALIBRATION
                        // ====================================================
                        KeyedSubtree(
                          key: _calibSectionKey,
                          child: _buildSectionHeader(
                            icon: Icons.biotech_rounded,
                            title: 'CAMERA, MIC & BIOMETRIC CALIBRATION',
                            accent: const Color(0xFF0CB6D4),
                          ),
                        ),
                        const SizedBox(height: 10),
                        _buildCalibrationStatusCard(
                          icon: Icons.biotech_rounded,
                          title: '3-MINUTE 3D FACIAL & FORENSIC VOCAL STUDIO',
                          calibrated: faceSlots > 0 && voiceSlots > 0,
                          statusLine:
                              'FACE $faceSlots/3 · VOICE $voiceSlots/3 · MASTER LOCK ${masterLockPct.toStringAsFixed(0)}% (Inverse-variance fusion)',
                          buttonLabel: (faceSlots > 0 || voiceSlots > 0)
                              ? 'OPEN 3-MINUTE BIOMETRIC STUDIO'
                              : 'RUN FULL 3-MINUTE STUDIO CALIBRATION',
                          accent: const Color(0xFFFFD700),
                          onTap: _openBiometricStudio,
                        ),
                        const SizedBox(height: 12),
                        _buildCalibrationStatusCard(
                          icon: Icons.face_retouching_natural_rounded,
                          title: '5-SECOND NEUTRAL FACE BASELINE',
                          calibrated:
                              _faceBaseline?.isCustomCalibrated == true &&
                                  (_faceBaseline?.sampleCount ?? 0) > 0,
                          statusLine:
                              (_faceBaseline?.isCustomCalibrated == true &&
                                      (_faceBaseline?.sampleCount ?? 0) > 0)
                                  ? 'CALIBRATED ✓ · ${_faceBaseline!.formattedCalibratedDate} (${_faceBaseline!.sampleCount} samples)'
                                  : 'NOT CALIBRATED · Tap to scan your resting expression',
                          buttonLabel:
                              (_faceBaseline?.isCustomCalibrated == true &&
                                      (_faceBaseline?.sampleCount ?? 0) > 0)
                                  ? 'RECALIBRATE FACE (5s)'
                                  : 'START FACE CALIBRATION (5s)',
                          accent: const Color(0xFF10B981),
                          onTap: _runFaceCalibration,
                        ),
                        const SizedBox(height: 12),
                        _buildCalibrationStatusCard(
                          icon: Icons.mic_rounded,
                          title: '5-SECOND VOICE & MIC BASELINE',
                          calibrated:
                              _voiceBaseline?.isCustomCalibrated == true &&
                                  (_voiceBaseline?.sampleCount ?? 0) > 0,
                          statusLine:
                              (_voiceBaseline?.isCustomCalibrated == true &&
                                      (_voiceBaseline?.sampleCount ?? 0) > 0)
                                  ? 'CALIBRATED ✓ · ${_voiceBaseline!.formattedCalibratedDate} (Floor ${_voiceBaseline!.ambientNoiseDb.toStringAsFixed(0)} dB · Gain ${_voiceBaseline!.recommendedMicGain.toStringAsFixed(2)}x)'
                                  : 'NOT CALIBRATED · Tap to calibrate mic floor & projection',
                          buttonLabel:
                              (_voiceBaseline?.isCustomCalibrated == true &&
                                      (_voiceBaseline?.sampleCount ?? 0) > 0)
                                  ? 'RECALIBRATE VOICE (5s)'
                                  : 'START VOICE CALIBRATION (5s)',
                          accent: const Color(0xFF0CB6D4),
                          onTap: _runVoiceCalibration,
                        ),
                        const SizedBox(height: 12),
                        _buildHardwareProfileCard(hw),
                        const SizedBox(height: 12),
                        _buildPermissionsCard(),
                        const SizedBox(height: 22),

                        // ====================================================
                        // SECTION 3: GAMEPLAY & PRIVACY
                        // ====================================================
                        KeyedSubtree(
                          key: _gameplaySectionKey,
                          child: _buildSectionHeader(
                            icon: Icons.cast_connected_rounded,
                            title: 'GAMEPLAY, TELEPROMPTER & PRIVACY',
                            accent: const Color(0xFF10B981),
                          ),
                        ),
                        const SizedBox(height: 10),
                        _buildGameplayAndPrivacyCard(calSvc),
                        const SizedBox(height: 22),

                        // ====================================================
                        // SECTION 4: ACCOUNT & SYSTEM HEALTH
                        // ====================================================
                        KeyedSubtree(
                          key: _accountSectionKey,
                          child: _buildSectionHeader(
                            icon: Icons.shield_rounded,
                            title: 'ACCOUNT, SYSTEM HEALTH & CLEARANCE',
                            accent: const Color(0xFFE11342),
                          ),
                        ),
                        const SizedBox(height: 10),
                        _buildAccountAndSystemCard(auth, handle, rankTitle),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
          ),
        ],
      ),
    );
  }

  Widget _buildExecutiveHeroHeader({
    required String handle,
    required String rankTitle,
  }) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 148),
      child: Stack(
        children: [
          const Positioned.fill(
            child: LivingMediaCard(
              slot: DashboardMediaRegistry.dash1SettingsSlot,
              accentColor: Color(0xFFFFD700),
              borderRadius: BorderRadius.zero,
              showBottomScrim: false,
            ),
          ),
          // Dimmed Obsidian studio scrim for crisp readability
          const Positioned.fill(
            child: IgnorePointer(
              ignoring: true,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: <Color>[
                      Color(0xB807090E),
                      Color(0x9A07090E),
                      Color(0xF507090E),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 14, 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Material(
                      color: const Color(0xC007090E),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: const BorderSide(
                          color: Color(0xFFFFD700),
                          width: 1.4,
                        ),
                      ),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () {
                          HapticFeedback.lightImpact();
                          unawaited(
                            SoundstageAudioController.instance.playClickSfx(),
                          );
                          Navigator.of(context).pop();
                        },
                        child: const SizedBox(
                          width: 48,
                          height: 48,
                          child: Icon(
                            Icons.arrow_back_ios_new_rounded,
                            color: Color(0xFFFFD700),
                            size: 20,
                          ),
                        ),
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
                              'EXECUTIVE STUDIO COMMAND',
                              maxLines: 1,
                              style: GoogleFonts.bebasNeue(
                                fontSize: 25,
                                letterSpacing: 1.8,
                                color: const Color(0xFFFFD700),
                                height: 1.0,
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                '@$handle · $rankTitle · ALL STUDIO CONTROLS',
                                maxLines: 1,
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.9,
                                  color: Color(0xFFF5DEB3),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xCC0E1320),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: const Color(0xFF0CB6D4),
                            width: 1.1,
                          ),
                        ),
                        child: const FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            'CENTRALIZED CONSOLE · ZERO DUPLICATE MENUS',
                            maxLines: 1,
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 9.2,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.7,
                              color: Color(0xFF0CB6D4),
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
        ],
      ),
    );
  }

  Widget _buildSectionHeader({
    required IconData icon,
    required String title,
    required Color accent,
  }) {
    return Row(
      children: [
        Icon(icon, color: accent, size: 18),
        const SizedBox(width: 8),
        Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              title,
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 11.5,
                fontWeight: FontWeight.w900,
                letterSpacing: 1.1,
                color: accent,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildAudioMixerCard(SoundstageAudioController audio) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF0E1320),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0x55FFD700), width: 1.4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            activeThumbColor: const Color(0xFFFFD700),
            title: const Text(
              'Master Studio Audio',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
            subtitle: Text(
              'Active Zone: ${SoundstageAudioController.zoneTitle(audio.activeZone)}',
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 10,
                color: Color(0xFF94A3B8),
              ),
            ),
            value: audio.masterAudioEnabled,
            onChanged: (v) => unawaited(audio.setMasterAudioEnabled(v)),
          ),
          Slider(
            value: audio.masterVolume,
            activeColor: const Color(0xFFFFD700),
            inactiveColor: const Color(0xFF1E293B),
            onChanged: audio.masterAudioEnabled
                ? (v) => unawaited(audio.setMasterVolume(v))
                : null,
          ),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            activeThumbColor: const Color(0xFF0CB6D4),
            title: const Text(
              'Background Music & Themes',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
            value: audio.musicEnabled,
            onChanged: audio.masterAudioEnabled
                ? (v) => unawaited(audio.setMusicEnabled(v))
                : null,
          ),
          Slider(
            value: audio.musicVolume,
            activeColor: const Color(0xFF0CB6D4),
            inactiveColor: const Color(0xFF1E293B),
            onChanged: (audio.masterAudioEnabled && audio.musicEnabled)
                ? (v) => unawaited(audio.setMusicVolume(v))
                : null,
          ),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            activeThumbColor: const Color(0xFFE11342),
            title: const Text(
              'Paparazzi, Stingers & Set SFX',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
            value: audio.sfxEnabled && audio.paparazziEnabled,
            onChanged: audio.masterAudioEnabled
                ? (v) => unawaited(audio.setSfxEnabled(v))
                : null,
          ),
          Slider(
            value: audio.sfxVolume,
            activeColor: const Color(0xFFE11342),
            inactiveColor: const Color(0xFF1E293B),
            onChanged: (audio.masterAudioEnabled &&
                    audio.sfxEnabled &&
                    audio.paparazziEnabled)
                ? (v) => unawaited(audio.setSfxVolume(v))
                : null,
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              const Icon(
                Icons.record_voice_over_rounded,
                size: 16,
                color: Color(0xFFF5DEB3),
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Co-Star & Director Voice Volume',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
              Text(
                '${(audio.coStarVoiceVolume * 100).round()}%',
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFFFFD700),
                ),
              ),
            ],
          ),
          Slider(
            value: audio.coStarVoiceVolume,
            activeColor: const Color(0xFFF5DEB3),
            inactiveColor: const Color(0xFF1E293B),
            onChanged: audio.masterAudioEnabled
                ? (v) => unawaited(audio.setCoStarVoiceVolume(v))
                : null,
          ),
          const Divider(color: Color(0xFF1E293B)),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            activeThumbColor: const Color(0xFFF5DEB3),
            title: const Text(
              'UI Button Click SFX',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
            value: audio.clickSfxEnabled,
            onChanged: audio.masterAudioEnabled
                ? (v) => unawaited(audio.setClickSfxEnabled(v))
                : null,
          ),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            activeThumbColor: const Color(0xFF0CB6D4),
            title: const Text(
              'Bluetooth / AirPods Audio Route Guard',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
            subtitle: const Text(
              'Prevents Android/iOS HFP mic starvation during live takes & auto-silences loops on Stage.',
              style: TextStyle(
                fontSize: 11,
                color: Color(0xFF94A3B8),
              ),
            ),
            value: audio.bluetoothRouteGuardEnabled,
            onChanged: (v) {
              HapticFeedback.selectionClick();
              unawaited(audio.setBluetoothRouteGuardEnabled(v));
            },
          ),
        ],
      ),
    );
  }

  Widget _buildPermissionsCard() {
    final permSnap = StudioPermissionsService.instance.latestSnapshot;
    final bool allGranted = permSnap?.allGranted ?? false;
    final int granted = permSnap?.grantedCount ?? 0;
    final int total = permSnap?.applicableCount ?? 0;
    return _buildCalibrationStatusCard(
      icon: Icons.security_rounded,
      title: 'STUDIO PERMISSIONS (CAMERA · MIC · MEDIA · ALERTS)',
      calibrated: allGranted,
      statusLine: total > 0
          ? (allGranted
              ? 'ALL CLEAR ✓ · $granted/$total studio permissions granted'
              : '$granted/$total granted · Tap to review or grant remaining device permissions')
          : 'Tap to inspect Camera, Microphone, Media & Notification clearances',
      buttonLabel: allGranted
          ? 'REVIEW STUDIO PERMISSIONS'
          : 'GRANT STUDIO PERMISSIONS',
      accent: allGranted ? const Color(0xFF10B981) : const Color(0xFFFFD700),
      onTap: _openStudioPermissionsSheet,
    );
  }

  Widget _buildGameplayAndPrivacyCard(CalibrationPersistenceService calSvc) {
    const List<int> timerOptions = <int>[15, 30, 60];
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF0E1320),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF334155)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'DEFAULT QUICK-TAKE TIMER',
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: 10.5,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.9,
              color: Color(0xFFF5DEB3),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              for (int i = 0; i < timerOptions.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: GestureDetector(
                    onTap: () => _setDefaultRoundSeconds(timerOptions[i]),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        color: _defaultRoundSeconds == timerOptions[i]
                            ? const Color(0x33FFD700)
                            : const Color(0xFF07090E),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: _defaultRoundSeconds == timerOptions[i]
                              ? const Color(0xFFFFD700)
                              : const Color(0xFF334155),
                          width: 1.4,
                        ),
                      ),
                      child: Center(
                        child: Text(
                          '${timerOptions[i]}s TAKE',
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 11,
                            fontWeight: FontWeight.w900,
                            color: _defaultRoundSeconds == timerOptions[i]
                                ? const Color(0xFFFFD700)
                                : Colors.white70,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(
              color: const Color(0xFF07090E),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0x440CB6D4)),
            ),
            child: const Row(
              children: [
                Icon(
                  Icons.auto_awesome_rounded,
                  size: 18,
                  color: Color(0xFF0CB6D4),
                ),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'DEFAULT JUDGING: 100% AI DIRECTOR PANEL (3-Judge Virtual Academy · Dynamic weight normalization when optional Peer/Social toggles are enabled per room).',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 9.8,
                      color: Color(0xFFCBD5E1),
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(color: Color(0xFF1E293B), height: 22),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            activeThumbColor: const Color(0xFF10B981),
            title: const Text(
              'Clean Broadcast / Screen-Share Mode',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
            subtitle: const Text(
              'Hides room join codes and private notices when streaming or casting on TV/DeX.',
              style: TextStyle(
                fontSize: 11.5,
                color: Color(0xFF94A3B8),
              ),
            ),
            value: _cleanBroadcast,
            onChanged: (val) {
              HapticFeedback.selectionClick();
              setState(() => _cleanBroadcast = val);
              GameSettingsModal.latestConfig =
                  GameSettingsModal.latestConfig.copyWith(
                cleanBroadcastScreenShareMode: val,
              );
            },
          ),
          const Divider(color: Color(0xFF1E293B)),
          ValueListenableBuilder<AdaptiveTeleprompterProfile>(
            valueListenable:
                AdaptiveTeleprompterProfileStore.instance.activeProfileNotifier,
            builder: (context, adaptiveProfile, _) {
              return SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                activeThumbColor: const Color(0xFF0CB6D4),
                title: const Text(
                  'Adaptive Voice-Sync Engine',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
                subtitle: Text(
                  'Room Floor ${adaptiveProfile.lastKnownRoomFloorDb.toStringAsFixed(0)} dB · User Pace ${adaptiveProfile.estimatedWpm} WPM (${adaptiveProfile.paceTrimMultiplier.toStringAsFixed(2)}x) · Auto-learns your speaking cadence.',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: Color(0xFF94A3B8),
                  ),
                ),
                value: _autoPaceFallback,
                onChanged: (val) {
                  HapticFeedback.selectionClick();
                  setState(() => _autoPaceFallback = val);
                  GameSettingsModal.latestConfig =
                      GameSettingsModal.latestConfig.copyWith(
                    teleprompterAutoPaceFallback: val,
                  );
                },
              );
            },
          ),
          const Divider(color: Color(0xFF1E293B)),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            activeThumbColor: const Color(0xFFE11342),
            title: const Text(
              '18+ Midnight Speakeasy Age-Gate Clearance',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
            subtitle: Text(
              _speakeasyAgeVerified
                  ? '18+ Mature After-Hours scripts unlocked on this device. Toggle off to re-lock.'
                  : 'Locked · Enable only if all performers on set are 18+.',
              style: const TextStyle(
                fontSize: 11.5,
                color: Color(0xFF94A3B8),
              ),
            ),
            value: _speakeasyAgeVerified,
            onChanged: (val) => unawaited(_toggleSpeakeasyAgeGate(val)),
          ),
          const Divider(color: Color(0xFF1E293B)),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            activeThumbColor: const Color(0xFFFFD700),
            title: const Text(
              'Beta Bug Reporter Overlay',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
            subtitle: Text(
              AuthService.instance.isFounderAdmin ||
                      AuthService.instance.isVipTesterBypass
                  ? 'Auto-enabled for Founder & VIP Tester accounts.'
                  : 'Show floating QA bug pill & shake-to-report tool to help test issues.',
              style: const TextStyle(
                fontSize: 11.5,
                color: Color(0xFF94A3B8),
              ),
            ),
            value: AuthService.instance.isFounderAdmin ||
                    AuthService.instance.isVipTesterBypass
                ? true
                : _betaBugOverlayOptIn,
            onChanged: AuthService.instance.isFounderAdmin ||
                    AuthService.instance.isVipTesterBypass
                ? null
                : (val) async {
                    HapticFeedback.selectionClick();
                    setState(() => _betaBugOverlayOptIn = val);
                    await QaTelemetryRepository.setUserOptInEnabled(val);
                  },
          ),
          const Divider(color: Color(0xFF1E293B)),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            activeThumbColor: const Color(0xFF10B981),
            title: const Text(
              'Contribute Anonymous Calibration Metrics to Improve AI Acting Judge',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
            subtitle: const Text(
              'Shares strictly numeric statistical ranges (ZERO name, email, user ID, audio, or video) to calibrate population acting norms.',
              style: TextStyle(
                fontSize: 11.5,
                color: Color(0xFF94A3B8),
              ),
            ),
            value: calSvc.contributeAnonymizedBiometrics,
            onChanged: (val) async {
              HapticFeedback.selectionClick();
              await calSvc.setContributeAnonymizedBiometrics(val);
            },
          ),
        ],
      ),
    );
  }

  Widget _buildAccountAndSystemCard(
    AuthService auth,
    String handle,
    String rankTitle,
  ) {
    final String tokenLabel = auth.isFounderAdmin
        ? '∞ FOUNDER TECH'
        : (auth.isVipTesterBypass
            ? '∞ VIP TESTER'
            : '${auth.currentProfile?.aiTokenBalance ?? 0} AI TOKENS');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFF0E1320),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0x55E11342), width: 1.4),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.badge_rounded,
                    color: Color(0xFFFFD700),
                    size: 22,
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
                            '@$handle · $rankTitle',
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 12,
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
                            ),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '$tokenLabel · ${auth.isGuest ? "GUEST TRACK" : "VERIFIED CLOUD PROFILE"}',
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF0CB6D4),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const Divider(color: Color(0xFF1E293B), height: 22),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(
                  Icons.gavel_rounded,
                  color: Color(0xFFF5DEB3),
                ),
                title: const Text(
                  'Privacy Policy, Terms & Data Deletion',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
                subtitle: const Text(
                  'Review biometric data disclosures or permanently delete your account data.',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: Color(0xFF94A3B8),
                  ),
                ),
                trailing: const Icon(
                  Icons.chevron_right_rounded,
                  color: Color(0xFFFFD700),
                ),
                onTap: () {
                  HapticFeedback.selectionClick();
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const LegalDocumentsScreen(),
                    ),
                  );
                },
              ),
              if (auth.isFounderAdmin) ...[
                const Divider(color: Color(0xFF1E293B)),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFFFD700),
                    foregroundColor: const Color(0xFF07090E),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  onPressed: () {
                    HapticFeedback.heavyImpact();
                    FounderCommandDashboard.show(context);
                  },
                  icon: const Icon(Icons.admin_panel_settings_rounded),
                  label: const Text(
                    'OPEN FOUNDER COMMAND DASHBOARD',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 10),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFFE11342),
                  side: const BorderSide(color: Color(0xFFE11342), width: 1.4),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                onPressed: _signingOut ? null : _confirmAndSignOut,
                icon: const Icon(Icons.logout_rounded, size: 18),
                label: Text(
                  _signingOut ? 'SIGNING OUT...' : 'SIGN OUT OF SOUNDSTAGE',
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        const SystemHealthTable(compact: false),
      ],
    );
  }

  Widget _buildCalibrationStatusCard({
    required IconData icon,
    required String title,
    required bool calibrated,
    required String statusLine,
    required String buttonLabel,
    required Color accent,
    required VoidCallback onTap,
  }) {
    final borderColor = calibrated ? accent : const Color(0xFFFFD700);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      decoration: BoxDecoration(
        color: const Color(0xFF0E1320),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor, width: 1.5),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(icon, color: borderColor, size: 22),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      softWrap: true,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11.5,
                        height: 1.3,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFFF5DEB3),
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      statusLine,
                      softWrap: true,
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 10.2,
                        height: 1.38,
                        fontWeight: FontWeight.w800,
                        color: borderColor,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: borderColor,
              foregroundColor: const Color(0xFF07090E),
              disabledBackgroundColor: borderColor.withValues(alpha: 0.72),
              disabledForegroundColor: const Color(0xFF07090E),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            ),
            onPressed: onTap,
            icon: Icon(
              calibrated ? Icons.refresh_rounded : Icons.play_arrow_rounded,
              size: 18,
              color: const Color(0xFF07090E),
            ),
            label: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                buttonLabel,
                maxLines: 1,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.w900,
                  color: Color(0xFF07090E),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHardwareProfileCard(HardwareProfileService hw) {
    final options = <({String label, HardwareCapabilityTier? tier})>[
      (label: 'AUTO', tier: null),
      (label: 'ULTRA', tier: HardwareCapabilityTier.ultra),
      (label: 'BALANCED', tier: HardwareCapabilityTier.balanced),
      (label: 'SAVER', tier: HardwareCapabilityTier.saver),
    ];

    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: const Color(0xFF0E1320),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFA55577), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'DETECTED DEVICE: ${hw.deviceModelLabel}',
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 11,
              fontWeight: FontWeight.w900,
              color: Color(0xFFF5DEB3),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'ACTIVE TIER: ${hw.activeTier.label} · CAMERA: ${hw.cameraPresetLabel} · VIDEO LOOPS: ${hw.maxSimultaneousVideoLoops} · TELEMETRY: ${hw.telemetryThrottleMs}ms',
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 9.8,
              fontWeight: FontWeight.w800,
              color: Color(0xFF0CB6D4),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              for (int i = 0; i < options.length; i++) ...[
                if (i > 0) const SizedBox(width: 6),
                Expanded(
                  child: GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      unawaited(hw.setUserOverride(options[i].tier));
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: hw.userOverride == options[i].tier
                            ? const Color(0x33FFD700)
                            : const Color(0xFF07090E),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: hw.userOverride == options[i].tier
                              ? const Color(0xFFFFD700)
                              : const Color(0xFF334155),
                          width: 1.4,
                        ),
                      ),
                      child: Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            options[i].label,
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 10,
                              fontWeight: FontWeight.w900,
                              color: hw.userOverride == options[i].tier
                                  ? const Color(0xFFFFD700)
                                  : Colors.white70,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
