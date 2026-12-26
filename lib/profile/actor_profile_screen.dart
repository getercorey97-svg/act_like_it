import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import '../auth/auth_screen.dart';
import '../auth/auth_service.dart';
import '../auth/nda_tester_gate.dart';
import '../auth/onboarding_flow.dart';
import '../auth/onboarding_questionnaire.dart';
import '../legal/legal_documents_screen.dart';
import '../match_history_screen.dart';
import '../monetization/payment_dashboard_screen.dart';
import '../offline_manager.dart';
import '../audio/voice_baseline.dart';
import '../audio/voice_calibration_sheet.dart';
import '../camera/neutral_face_baseline.dart';
import '../camera/neutral_face_calibration_sheet.dart';
import '../biometrics/biometric_calibration_studio_sheet.dart';
import '../biometrics/calibration_persistence_service.dart';
import '../story/story_state_manager.dart';
import '../ui/boondocks_character_rig.dart';
import '../ui/game_app_bar.dart';
import '../ui/living_25d_animation_engine.dart';
import '../ui/soundstage_audio_controller.dart';
import '../ui/studio_quick_jump_bar.dart';
import '../ui/studio_settings_screen.dart';
import 'actor_skill_radar_widget.dart';

/// PART 2: Actor Profile Page & Multi-Profile Account Switcher
/// (`lib/profile/actor_profile_screen.dart`).
class ActorProfileScreen extends StatefulWidget {
  const ActorProfileScreen({super.key});

  @override
  State<ActorProfileScreen> createState() => _ActorProfileScreenState();
}

class _ActorProfileScreenState extends State<ActorProfileScreen> {
  final GlobalKey _skillRadarSectionKey = GlobalKey();

  static const List<String> _kAvailableEras = <String>[
    '1970–1999',
    '2000–2026',
    'Cult Classics',
    'Best Actor',
    'Best Villain',
    'Emmy Vault',
  ];

  static const List<String> _kAvailableStrengths = <String>[
    'Method Drama',
    'Improv Comedy',
    'Villain',
    'Cold Monologue',
    'High-Energy Lead',
    'Scene Stealer',
  ];

  static const List<String> _kAvailableDialects = <String>[
    'Hollywood Standard',
    'New York Grit',
    'Southern Gothic',
    'RP British',
    'Mid-Atlantic Classic',
  ];

  static const List<String> _kAvailablePhysicalStyles = <String>[
    'High-Contrast Method',
    'Deadpan Minimalist',
    'Explosive Physical',
    'Velvet Noir',
  ];

  late TextEditingController _handleCtrl;
  late TextEditingController _birthYearCtrl;
  bool _isEditingIdentity = false;
  String _selectedStageEntranceFx = 'LEFT FLANK · PAPARAZZI DUO';
  double _fxFrenzyPulse = 0.0;
  bool _velvetVignetteActive = true;
  NeutralFaceBaseline? _neutralFaceBaseline;
  VoiceBaseline? _voiceBaseline;

  @override
  void initState() {
    super.initState();
    final profile = AuthService.instance.currentProfile;
    _handleCtrl = TextEditingController(text: profile?.username ?? 'kkl');
    _birthYearCtrl =
        TextEditingController(text: '${profile?.birthYear ?? 1998}');
    AuthService.instance.addListener(_onProfileChanged);
    unawaited(_loadNeutralBaseline(profile));
    unawaited(_loadVoiceBaseline(profile));
    unawaited(
      SoundstageAudioController.instance.enterZone(
        SoundstageZone.starDressingRoom,
      ),
    );
    unawaited(
      SoundstageAudioController.instance.playSfx(
        SoundstageSfx.dressingRoomVanity,
      ),
    );
  }

  Future<void> _loadNeutralBaseline(ActorProfileState? profile) async {
    final key = NeutralFaceBaselineStore.resolveProfileKey(profile);
    final loaded = await NeutralFaceBaselineStore.loadForProfile(key);
    unawaited(
      CalibrationPersistenceService.instance.refreshActiveActorProfiles(
        profileId: key,
        isGuest: AuthService.instance.isGuest || key.startsWith('guest_'),
      ),
    );
    if (!mounted) return;
    setState(() {
      _neutralFaceBaseline = loaded;
    });
  }

  Future<void> _openBiometricStudio(ActorProfileState profile) async {
    HapticFeedback.mediumImpact();
    final key = NeutralFaceBaselineStore.resolveProfileKey(profile);
    await BiometricCalibrationStudioSheet.show(
      context,
      profileId: key,
      isGuest: AuthService.instance.isGuest || key.startsWith('guest_'),
    );
    if (!mounted) return;
    await _loadNeutralBaseline(profile);
    await _loadVoiceBaseline(profile);
  }

  Future<void> _loadVoiceBaseline(ActorProfileState? profile) async {
    final key = VoiceBaselineStore.resolveProfileKey(profile);
    final loaded = await VoiceBaselineStore.loadForProfile(key);
    if (!mounted) return;
    setState(() {
      _voiceBaseline = loaded;
    });
  }

  Future<void> _openNeutralFaceCalibration(ActorProfileState profile) async {
    HapticFeedback.mediumImpact();
    final key = NeutralFaceBaselineStore.resolveProfileKey(profile);
    final result = await NeutralFaceCalibrationSheet.show(
      context,
      profileKey: key,
      existingBaseline: _neutralFaceBaseline,
    );
    if (!mounted) return;
    if (result != null) {
      setState(() {
        _neutralFaceBaseline = result;
      });
    } else {
      await _loadNeutralBaseline(profile);
    }
  }

  Future<void> _openVoiceCalibration(ActorProfileState profile) async {
    HapticFeedback.mediumImpact();
    final key = VoiceBaselineStore.resolveProfileKey(profile);
    final result = await VoiceCalibrationSheet.show(
      context,
      profileKey: key,
      existingBaseline: _voiceBaseline,
    );
    if (!mounted) return;
    if (result != null) {
      setState(() {
        _voiceBaseline = result;
      });
    } else {
      await _loadVoiceBaseline(profile);
    }
  }

  void _onProfileChanged() {
    if (!mounted) return;
    final profile = AuthService.instance.currentProfile;
    if (!_isEditingIdentity && profile != null) {
      _handleCtrl.text = profile.username;
      _birthYearCtrl.text = '${profile.birthYear}';
    }
    unawaited(_loadNeutralBaseline(profile));
    unawaited(_loadVoiceBaseline(profile));
    setState(() {});
  }

  @override
  void dispose() {
    AuthService.instance.removeListener(_onProfileChanged);
    _handleCtrl.dispose();
    _birthYearCtrl.dispose();
    unawaited(
      SoundstageAudioController.instance.enterZone(
        SoundstageZone.redCarpetDashboard,
      ),
    );
    super.dispose();
  }

  Future<void> _openAvatarArchetypePicker(ActorProfileState profile) async {
    HapticFeedback.mediumImpact();
    unawaited(
      SoundstageAudioController.instance.playSfx(
        SoundstageSfx.dressingRoomVanity,
      ),
    );
    await StoryStateManager.instance.ensureLoaded();
    if (!mounted) return;
    final bool oscarTitanUnlocked = AuthService.instance
            .hasUnlockedScenePack('avatar_oscar_titan_tier5') ||
        StoryStateManager.instance.state.unlockedOscarTitanAvatar ||
        profile.avatarArchetypeId == 'oscar_titan';
    final List<BoondocksAvatarArchetype> availableArchetypes =
        <BoondocksAvatarArchetype>[
      ...kFourteenAvatarArchetypes,
      if (oscarTitanUnlocked) kOscarTitanRewardArchetype,
    ];
    final selectedId = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF0B0E17),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.76,
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'SELECT YOUR CASTING ARCHETYPE (${availableArchetypes.length} CHARACTERS)',
                    style: GoogleFonts.bebasNeue(
                      fontSize: 24,
                      letterSpacing: 1.5,
                      color: const Color(0xFFFFD700),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: GridView.builder(
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        mainAxisSpacing: 10,
                        crossAxisSpacing: 10,
                        childAspectRatio: 1.05,
                      ),
                      itemCount: availableArchetypes.length,
                      itemBuilder: (context, index) {
                        final arch = availableArchetypes[index];
                        final isCurrent =
                            arch.id == profile.avatarArchetypeId;
                        return GestureDetector(
                          onTap: () => Navigator.of(ctx).pop(arch.id),
                          child: Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: isCurrent
                                  ? const Color(0xFF1A1428)
                                  : const Color(0xFF07090E),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: isCurrent
                                    ? const Color(0xFFFFD700)
                                    : arch.primaryInkColor,
                                width: isCurrent ? 2.8 : 1.6,
                              ),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                BoondocksCharacterRig(
                                  archetype: arch,
                                  size: 68,
                                  isSelected: isCurrent,
                                ),
                                const SizedBox(height: 6),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    arch.name,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w900,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                                Text(
                                  arch.roleBadge,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 9.5,
                                    color: arch.rimAccentColor,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );

    if (selectedId != null && mounted) {
      HapticFeedback.heavyImpact();
      unawaited(
        SoundstageAudioController.instance.playSfx(
          SoundstageSfx.dressingRoomVanity,
        ),
      );
      await AuthService.instance.updateAvatarArchetype(selectedId);
    }
  }

  Future<void> _saveIdentityChanges() async {
    final cleanHandle = _handleCtrl.text.trim().replaceAll('@', '');
    final parsedYear =
        int.tryParse(_birthYearCtrl.text.trim()) ??
            (AuthService.instance.currentProfile?.birthYear ?? 1998);
    HapticFeedback.heavyImpact();
    await AuthService.instance.upsertAdditiveProfileFields(
      username: cleanHandle.isEmpty ? 'kkl' : cleanHandle,
      birthYear: parsedYear.clamp(1920, DateTime.now().year),
    );
    if (mounted) {
      setState(() => _isEditingIdentity = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: Color(0xFF10B981),
          content: Text(
            'Updated Actor Handle & 18+ Verification in Studio Profile!',
            style: TextStyle(
              fontFamily: 'monospace',
              fontWeight: FontWeight.w900,
              color: Color(0xFF05070B),
            ),
          ),
        ),
      );
    }
  }

  Future<void> _openCreateNewActorModal() async {
    HapticFeedback.mediumImpact();
    final handleController = TextEditingController();
    final yearController = TextEditingController(text: '1999');
    String chosenArchetypeId = kFourteenAvatarArchetypes.first.id;

    final bool oscarTitanUnlocked = AuthService.instance
            .hasUnlockedScenePack('avatar_oscar_titan_tier5') ||
        StoryStateManager.instance.state.unlockedOscarTitanAvatar;
    final List<BoondocksAvatarArchetype> createArchetypes =
        <BoondocksAvatarArchetype>[
      ...kFourteenAvatarArchetypes,
      if (oscarTitanUnlocked) kOscarTitanRewardArchetype,
    ];
    final created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF0B0E17),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return SafeArea(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  20,
                  18,
                  20,
                  MediaQuery.of(ctx).viewInsets.bottom + 24,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'CREATE NEW ACTOR PROFILE ON THIS DEVICE',
                      style: GoogleFonts.bebasNeue(
                        fontSize: 24,
                        letterSpacing: 1.4,
                        color: const Color(0xFFFFD700),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: handleController,
                      style: const TextStyle(color: Colors.white),
                      decoration: const InputDecoration(
                        labelText: 'Stage Handle (e.g. @nova_star)',
                        filled: true,
                        fillColor: Color(0xFF07090E),
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: yearController,
                      keyboardType: TextInputType.number,
                      style: const TextStyle(color: Colors.white),
                      decoration: const InputDecoration(
                        labelText: 'Birth Year (18+ Verification)',
                        filled: true,
                        fillColor: Color(0xFF07090E),
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 76,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: createArchetypes.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 8),
                        itemBuilder: (_, idx) {
                          final arch = createArchetypes[idx];
                          final selected = arch.id == chosenArchetypeId;
                          return GestureDetector(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setSheetState(() => chosenArchetypeId = arch.id);
                            },
                            child: BoondocksCharacterRig(
                              archetype: arch,
                              size: selected ? 68 : 58,
                              isSelected: selected,
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () {
                              Navigator.of(ctx).pop(false);
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) =>
                                      const OnboardingQuestionnaireScreen(),
                                ),
                              );
                            },
                            child: const FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text('FULL ONBOARDING PASS'),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFFFFD700),
                              foregroundColor: const Color(0xFF05070B),
                            ),
                            onPressed: () async {
                              await AuthService.instance
                                  .createAndSwitchToNewProfile(
                                username: handleController.text.isEmpty
                                    ? 'CoStar_${DateTime.now().second}'
                                    : handleController.text,
                                birthYear:
                                    int.tryParse(yearController.text) ?? 1999,
                                avatarArchetypeId: chosenArchetypeId,
                              );
                              if (ctx.mounted) Navigator.of(ctx).pop(true);
                            },
                            child: const FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                'CREATE & SWITCH NOW',
                                style: TextStyle(fontWeight: FontWeight.w900),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    if (created == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFF10B981),
          content: Text(
            'Switched active profile to @${AuthService.instance.currentProfile?.username}!',
            style: const TextStyle(
              fontFamily: 'monospace',
              fontWeight: FontWeight.w900,
              color: Color(0xFF05070B),
            ),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = AuthService.instance;
    final profile = auth.currentProfile ??
        ActorProfileState(
          userId: 'local-s26-actor',
          email: 'actor@actlikeit.stage',
          username: 'kkl',
          birthYear: 1998,
          favoriteEras: const <String>['1970–1999', '2000–2026'],
          actingStrengths: const <String>['Method Drama', 'Improv Comedy'],
          aiTokenBalance: 25,
          unlockedScenePacks: const <String>[],
          onboardingCompleted: true,
          updatedAt: DateTime.now().toUtc(),
        );
    final archetype = resolveAvatarArchetype(profile.avatarArchetypeId);
    final offline = OfflineManager.instance;
    final totalMatches = offline.matchHistoryLog.length;
    final totalWins = offline.totalCareerWins;
    final winPct =
        totalMatches == 0 ? 0 : ((totalWins / totalMatches) * 100).round();
    final xpProgress = ((profile.careerXp % 2500) / 2500.0).clamp(0.08, 1.0);

    return Scaffold(
      backgroundColor: const Color(0xFF07090E),
      appBar: GameAppBar(
        title: 'My Dressing Room',
        subtitle: '@${profile.username.toUpperCase()} · ${profile.careerRankBadge}',
        extraActions: [
          if (auth.isFounderAdmin)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: GestureDetector(
                onTap: () => FounderCommandTelemetryDrawer.show(context),
                child: Container(
                  constraints: const BoxConstraints(maxWidth: 112),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0x33FFD700),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: const Color(0xFFFFD700),
                      width: 1.5,
                    ),
                  ),
                  child: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '👑 FOUNDER',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 9.5,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFFFFD700),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          IconButton(
            tooltip: 'Studio Settings',
            icon: const Icon(
              Icons.tune_rounded,
              color: Color(0xFFFFD700),
              size: 21,
            ),
            onPressed: () {
              HapticFeedback.selectionClick();
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const StudioSettingsScreen(),
                ),
              );
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
        children: [
          StudioQuickJumpBar(
            compact: true,
            items: <StudioQuickJumpItem>[
              StudioQuickJumpItem(
                id: 'avatars',
                label: 'Avatars',
                icon: Icons.face_retouching_natural_rounded,
                accentColor: const Color(0xFFFFD700),
                badgeText: '15',
                onTap: () => _openAvatarArchetypePicker(profile),
              ),
              StudioQuickJumpItem(
                id: 'skill_radar',
                label: 'Skill Radar',
                icon: Icons.radar_rounded,
                accentColor: const Color(0xFF0CB6D4),
                onTap: () {
                  final radarCtx = _skillRadarSectionKey.currentContext;
                  if (radarCtx != null) {
                    Scrollable.ensureVisible(
                      radarCtx,
                      duration: const Duration(milliseconds: 380),
                      curve: Curves.easeOutCubic,
                    );
                  }
                },
              ),
              StudioQuickJumpItem(
                id: 'calibrate',
                label: 'Calibrate',
                icon: Icons.biotech_rounded,
                accentColor: const Color(0xFF10B981),
                onTap: () => _openBiometricStudio(profile),
              ),
              StudioQuickJumpItem(
                id: 'trophies',
                label: 'Trophies',
                icon: Icons.emoji_events_rounded,
                accentColor: const Color(0xFFF5DEB3),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const MatchHistoryScreen(),
                    ),
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: 12),
          // 1. Hero Avatar & Identity Showcase
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF1F0A14), Color(0xFF0B0E17)],
              ),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: archetype.primaryInkColor,
                width: 2.6,
              ),
              boxShadow: const [
                BoxShadow(
                  color: Color(0xFF05070B),
                  offset: Offset(5, 5),
                  blurRadius: 0,
                ),
              ],
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    GestureDetector(
                      onTap: () => _openAvatarArchetypePicker(profile),
                      child: Stack(
                        alignment: Alignment.bottomRight,
                        children: [
                          BoondocksCharacterRig(
                            archetype: archetype,
                            size: 102,
                            isSelected: true,
                          ),
                          Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFD700),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: const Color(0xFF05070B),
                                width: 2,
                              ),
                            ),
                            child: const Icon(
                              Icons.edit_rounded,
                              size: 14,
                              color: Color(0xFF05070B),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0x26FFD700),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: const Color(0xFFFFD700)),
                            ),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                '${profile.careerRankBadge} · ${profile.careerXp} XP',
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 10,
                                  fontWeight: FontWeight.w900,
                                  color: Color(0xFFFFD700),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              '@${profile.username.toUpperCase()}',
                              style: GoogleFonts.bebasNeue(
                                fontSize: 30,
                                letterSpacing: 1.5,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          Text(
                            '${archetype.name} · ${archetype.roleBadge}',
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: archetype.rimAccentColor,
                            ),
                          ),
                          const SizedBox(height: 6),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(99),
                            child: LinearProgressIndicator(
                              value: xpProgress,
                              minHeight: 7,
                              backgroundColor: const Color(0xFF1E293B),
                              color: const Color(0xFFFFD700),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              _buildMiniStatusChip(
                                profile.is18PlusVerified
                                    ? '18+ AFTER-HOURS VERIFIED (${profile.birthYear})'
                                    : 'STANDARD PASS (${profile.birthYear})',
                                profile.is18PlusVerified
                                    ? const Color(0xFF10B981)
                                    : const Color(0xFFF59E0B),
                              ),
                              _buildMiniStatusChip(
                                profile.regionalDialect,
                                const Color(0xFF06B6D4),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _openAvatarArchetypePicker(profile),
                        icon: const Icon(Icons.face_retouching_natural, size: 17),
                        label: const FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text('CHANGE AVATAR'),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          HapticFeedback.selectionClick();
                          setState(() => _isEditingIdentity = !_isEditingIdentity);
                        },
                        icon: const Icon(Icons.badge_outlined, size: 17),
                        label: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            _isEditingIdentity ? 'CANCEL EDIT' : 'EDIT HANDLE / AGE',
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                if (_isEditingIdentity) ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: TextField(
                          controller: _handleCtrl,
                          style: const TextStyle(color: Colors.white),
                          decoration: const InputDecoration(
                            labelText: 'Stage Handle',
                            filled: true,
                            fillColor: Color(0xFF07090E),
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _birthYearCtrl,
                          keyboardType: TextInputType.number,
                          style: const TextStyle(color: Colors.white),
                          decoration: const InputDecoration(
                            labelText: 'Birth Year',
                            filled: true,
                            fillColor: Color(0xFF07090E),
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF10B981),
                        foregroundColor: const Color(0xFF05070B),
                      ),
                      onPressed: _saveIdentityChanges,
                      icon: const Icon(Icons.save_rounded),
                      label: const Text(
                        'SAVE STAGE IDENTITY',
                        style: TextStyle(fontWeight: FontWeight.w900),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),

          const SizedBox(height: 14),

          // Quick Action Bar: VIP Box Office + Trophy Room
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFFFD700),
                    foregroundColor: const Color(0xFF05070B),
                    disabledBackgroundColor: const Color(0xFFD4AF37),
                    disabledForegroundColor: const Color(0xFF05070B),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 14,
                    ),
                  ),
                  onPressed: () {
                    HapticFeedback.mediumImpact();
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const PaymentDashboardScreen(),
                      ),
                    );
                  },
                  icon: const Icon(
                    Icons.credit_card_rounded,
                    size: 18,
                    color: Color(0xFF05070B),
                  ),
                  label: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      'VIP BOX OFFICE',
                      maxLines: 1,
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.w900,
                        color: Color(0xFF05070B),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF06B6D4),
                    foregroundColor: const Color(0xFF05070B),
                    disabledBackgroundColor: const Color(0xFF0891B2),
                    disabledForegroundColor: const Color(0xFF05070B),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 14,
                    ),
                  ),
                  onPressed: () {
                    HapticFeedback.mediumImpact();
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const MatchHistoryScreen(),
                      ),
                    );
                  },
                  icon: const Icon(
                    Icons.emoji_events_rounded,
                    size: 18,
                    color: Color(0xFF05070B),
                  ),
                  label: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      'TROPHY ROOM',
                      maxLines: 1,
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.w900,
                        color: Color(0xFF05070B),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),

          // Phase 3 Feature 2: 5-Pillar 24K Gold & Cyan Skill Radar + Career Rank Ladder + Local Unlockables
          KeyedSubtree(
            key: _skillRadarSectionKey,
            child: ActorSkillRadarWidget(profileId: profile.profileId),
          ),

          const SizedBox(height: 16),

          // Dressing Room 5-Second Neutral Face Baseline Calibration Card
          Builder(
            builder: (context) {
              final baseline = _neutralFaceBaseline;
              final isCalibrated =
                  baseline?.isVerifiedHardwareCalibrated == true;
              final accentColor = isCalibrated
                  ? const Color(0xFF10B981)
                  : const Color(0xFFFFD700);
              return Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFF0B0E17),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: accentColor, width: 1.8),
                  boxShadow: <BoxShadow>[
                    BoxShadow(
                      color: accentColor.withValues(alpha: 0.16),
                      blurRadius: 16,
                      spreadRadius: 1,
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ListenableBuilder(
                      listenable: CalibrationPersistenceService.instance,
                      builder: (context, _) {
                        final cal = CalibrationPersistenceService.instance;
                        final int fSlots =
                            cal.activeFacialProfile?.slotCount ?? 0;
                        final int vSlots =
                            cal.activeVocalProfile?.slotCount ?? 0;
                        final double fConf = cal.activeFacialProfile
                                ?.fusedTemplate?.confidenceScorePct ??
                            0.0;
                        final double vConf = cal.activeVocalProfile
                                ?.fusedTemplate?.confidenceScorePct ??
                            0.0;
                        final double lockPct = (fSlots > 0 && vSlots > 0)
                            ? ((fConf + vConf) * 0.5)
                            : (fSlots > 0 ? fConf * 0.5 : vConf * 0.5);
                        return Container(
                          margin: const EdgeInsets.only(bottom: 14),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: <Color>[
                                const Color(0xFFFFD700).withValues(alpha: 0.14),
                                const Color(0xFF0CB6D4).withValues(alpha: 0.10),
                              ],
                            ),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: const Color(0xFFFFD700),
                              width: 1.4,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  const Icon(
                                    Icons.biotech_rounded,
                                    color: Color(0xFFFFD700),
                                    size: 20,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      alignment: Alignment.centerLeft,
                                      child: Text(
                                        '3-MIN 3D FACIAL & VOCAL STUDIO · FACE $fSlots/3 · VOICE $vSlots/3',
                                        style: const TextStyle(
                                          fontFamily: 'monospace',
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w900,
                                          color: Color(0xFFFFD700),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Master Biometric Lock: ${lockPct.toStringAsFixed(0)}% · Fuse up to 3 Facial + 3 Vocal slots for forensic AI acting accuracy.',
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: Color(0xFFCBD5E1),
                                  height: 1.3,
                                ),
                              ),
                              const SizedBox(height: 10),
                              SizedBox(
                                width: double.infinity,
                                child: ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFFFFD700),
                                    foregroundColor: const Color(0xFF07090E),
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 11,
                                    ),
                                  ),
                                  onPressed: () =>
                                      _openBiometricStudio(profile),
                                  icon: const Icon(
                                    Icons.auto_awesome_rounded,
                                    size: 17,
                                  ),
                                  label: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      (fSlots > 0 || vSlots > 0)
                                          ? 'OPEN 3-MINUTE BIOMETRIC STUDIO ($fSlots/3 · $vSlots/3)'
                                          : 'RUN FULL 3-MINUTE STUDIO CALIBRATION',
                                      style: const TextStyle(
                                        fontFamily: 'monospace',
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: accentColor.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: accentColor),
                          ),
                          child: Icon(
                            isCalibrated
                                ? Icons.verified_user_rounded
                                : Icons.face_retouching_natural_rounded,
                            color: accentColor,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  '🎭 NEUTRAL FACE BASELINE (5s AI CALIBRATION)',
                                  style: TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w900,
                                    color: Color(0xFFF5DEB3),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 4),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  isCalibrated
                                      ? 'CALIBRATED ✓ · ${baseline!.formattedCalibratedDate} (${baseline.sampleCount} samples)'
                                      : 'NOT CALIBRATED · Tap for 5s Setup',
                                  style: TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w900,
                                    color: accentColor,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'Locks in your natural resting smile, eye aperture, brow line, and head angle so the AI Casting Director grades true acting shifts instead of your resting expression.',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: Color(0xFF94A3B8),
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: accentColor,
                          foregroundColor: const Color(0xFF05070B),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                        onPressed: () => _openNeutralFaceCalibration(profile),
                        icon: Icon(
                          isCalibrated
                              ? Icons.refresh_rounded
                              : Icons.center_focus_strong_rounded,
                          size: 18,
                        ),
                        label: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            isCalibrated
                                ? 'RECALIBRATE 5-SECOND BASELINE'
                                : 'START 5-SECOND NEUTRAL BASELINE SCAN',
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),

          const SizedBox(height: 14),

          // 1B-2. Permanent Per-Profile 5-Second Voice & Microphone Baseline
          Builder(
            builder: (context) {
              final vBaseline = _voiceBaseline;
              final isVoiceCalibrated =
                  vBaseline?.isVerifiedHardwareCalibrated == true;
              final voiceAccent = isVoiceCalibrated
                  ? const Color(0xFF0CB6D4)
                  : const Color(0xFFFFD700);
              return Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFF0B0E17),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: voiceAccent, width: 1.8),
                  boxShadow: <BoxShadow>[
                    BoxShadow(
                      color: voiceAccent.withValues(alpha: 0.16),
                      blurRadius: 16,
                      spreadRadius: 1,
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: voiceAccent.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: voiceAccent),
                          ),
                          child: Icon(
                            isVoiceCalibrated
                                ? Icons.graphic_eq_rounded
                                : Icons.mic_rounded,
                            color: voiceAccent,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  '🎙️ VOICE & MIC BASELINE (5s AI CALIBRATION)',
                                  style: TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w900,
                                    color: Color(0xFFF5DEB3),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 4),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  isVoiceCalibrated
                                      ? 'CALIBRATED ✓ · ${vBaseline!.formattedCalibratedDate} (Floor ${vBaseline.ambientNoiseDb.toStringAsFixed(0)} dB · Gain ${vBaseline.recommendedMicGain.toStringAsFixed(2)}x)'
                                      : 'NOT CALIBRATED · Tap for 5s Mic Setup',
                                  style: TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w900,
                                    color: voiceAccent,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'Measures your room noise floor, natural speaking level, and projection peak so vocal prosody scoring adapts cleanly to your unique voice.',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: Color(0xFF94A3B8),
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: voiceAccent,
                          foregroundColor: const Color(0xFF05070B),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                        onPressed: () => _openVoiceCalibration(profile),
                        icon: Icon(
                          isVoiceCalibrated
                              ? Icons.refresh_rounded
                              : Icons.mic_external_on_rounded,
                          size: 18,
                        ),
                        label: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            isVoiceCalibrated
                                ? 'RECALIBRATE 5-SECOND VOICE BASELINE'
                                : 'START 5-SECOND VOICE CALIBRATION',
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),

          const SizedBox(height: 16),

          // 1C. Live Character Look Upgrades (Auto-Saved Per Unique Profile ID)
          Builder(
            builder: (context) {
              const List<String> wardrobeOptions = <String>[
                'Midnight Tux',
                '24K Gold Trim',
                'Velvet Noir',
                'Neon Director',
              ];
              const List<String> auraOptions = <String>[
                'Klieg Gold',
                'Red Carpet',
                'Soundstage Cyan',
                'After-Hours Violet',
              ];
              final currentWardrobe =
                  (profile.characterUpgrades['wardrobe'] ?? 'Midnight Tux')
                      .toString();
              final currentAura =
                  (profile.characterUpgrades['spotlightAura'] ?? 'Klieg Gold')
                      .toString();

              return Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFF0E131F),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: const Color(0x66FFD700),
                    width: 1.4,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.auto_fix_high_rounded,
                          color: Color(0xFFFFD700),
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              'CHARACTER LOOK UPGRADES · AUTO-SAVED',
                              style: TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 11.5,
                                fontWeight: FontWeight.w900,
                                color: Color(0xFFFFD700),
                              ),
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0x2234D399),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: const Color(0xFF34D399)),
                          ),
                          child: const Text(
                            'ID LOCKED ✓',
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 9,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFF34D399),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'WARDROBE TRIM',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF94A3B8),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: wardrobeOptions.map((item) {
                        final selected = currentWardrobe == item;
                        return ChoiceChip(
                          label: Text(
                            item,
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              color: selected
                                  ? const Color(0xFF05070B)
                                  : Colors.white,
                            ),
                          ),
                          selected: selected,
                          selectedColor: const Color(0xFFFFD700),
                          backgroundColor: const Color(0xFF07090E),
                          side: BorderSide(
                            color: selected
                                ? const Color(0xFFFFD700)
                                : const Color(0xFF334155),
                          ),
                          onSelected: (_) {
                            HapticFeedback.selectionClick();
                            unawaited(
                              AuthService.instance.updateCharacterUpgrades(
                                <String, dynamic>{'wardrobe': item},
                              ),
                            );
                          },
                        );
                      }).toList(growable: false),
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'SPOTLIGHT AURA',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF94A3B8),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: auraOptions.map((item) {
                        final selected = currentAura == item;
                        return ChoiceChip(
                          label: Text(
                            item,
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              color: selected
                                  ? const Color(0xFF05070B)
                                  : Colors.white,
                            ),
                          ),
                          selected: selected,
                          selectedColor: const Color(0xFF0CB6D4),
                          backgroundColor: const Color(0xFF07090E),
                          side: BorderSide(
                            color: selected
                                ? const Color(0xFF0CB6D4)
                                : const Color(0xFF334155),
                          ),
                          onSelected: (_) {
                            HapticFeedback.selectionClick();
                            unawaited(
                              AuthService.instance.updateCharacterUpgrades(
                                <String, dynamic>{'spotlightAura': item},
                              ),
                            );
                          },
                        );
                      }).toList(growable: false),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: <Color>[Color(0xFF1A1025), Color(0xFF0B101D)],
                        ),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: const Color(0x88A55577),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.brush_rounded,
                            color: Color(0xFFF5DEB3),
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'CUSTOM CHARACTER STUDIO · COMING SOON',
                                  style: TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w900,
                                    color: Color(0xFFF5DEB3),
                                  ),
                                ),
                                SizedBox(height: 3),
                                Text(
                                  'Bespoke wardrobe layering, custom stage props & signature entrance FX will sync straight to your saved actor ID.',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: Color(0xFFCBD5E1),
                                    height: 1.3,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),

          const SizedBox(height: 16),

          // 2. Multi-Profile Account Switcher ("ACTIVE PROFILES ON THIS DEVICE")
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF0B0E17),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0xFF06B6D4), width: 1.8),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'ACTIVE PROFILES ON THIS DEVICE · INSTANT SWITCHER',
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 11.5,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFF06B6D4),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${auth.savedProfiles.length} SAVED',
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 10.5,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFFFFD700),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ...auth.savedProfiles.map((saved) {
                  final isCurrent = saved.userId == profile.userId;
                  final savedArch =
                      resolveAvatarArchetype(saved.avatarArchetypeId);
                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: isCurrent
                          ? const Color(0xFF151E30)
                          : const Color(0xFF07090E),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isCurrent
                            ? const Color(0xFFFFD700)
                            : const Color(0xFF1E293B),
                        width: isCurrent ? 2.2 : 1.2,
                      ),
                    ),
                    child: InkWell(
                      onTap: isCurrent
                          ? null
                          : () async {
                              HapticFeedback.heavyImpact();
                              await AuthService.instance
                                  .switchToProfile(saved.userId);
                            },
                      child: Row(
                        children: [
                          BoondocksCharacterRig(
                            archetype: savedArch,
                            size: 46,
                            isSelected: isCurrent,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '@${saved.username.toUpperCase()}',
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w900,
                                    color: Colors.white,
                                  ),
                                ),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    '${saved.careerRankBadge} · ${saved.aiTokenBalance.toString().replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+(?!\d))'), (Match m) => '${m[1]},')} AI Tokens',
                                    maxLines: 1,
                                    style: const TextStyle(
                                      fontFamily: 'monospace',
                                      fontSize: 10.5,
                                      color: Color(0xFF94A3B8),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: isCurrent
                                  ? const Color(0x2610B981)
                                  : const Color(0x2606B6D4),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              isCurrent ? 'ACTIVE ★' : 'SWITCH',
                              style: TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 10,
                                fontWeight: FontWeight.w900,
                                color: isCurrent
                                    ? const Color(0xFF10B981)
                                    : const Color(0xFF06B6D4),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }),
                const SizedBox(height: 6),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFFFD700),
                    side: const BorderSide(color: Color(0xFFFFD700), width: 1.6),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  onPressed: _openCreateNewActorModal,
                  icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                  label: const Text(
                    '+ Create New Actor Profile',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF00E5FF),
                    side: const BorderSide(color: Color(0xFF00E5FF), width: 1.5),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  onPressed: () async {
                    HapticFeedback.mediumImpact();
                    await LocalCastRosterBottomSheet.show(
                      context,
                      slotLabel: 'Player 2',
                      switchActiveProfile: true,
                    );
                    if (mounted) setState(() {});
                  },
                  icon: const Icon(Icons.groups_rounded, size: 18),
                  label: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '🛋️ OPEN COUCH PASS & PLAY CAST ROSTER',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // 3. Career Stats & Trophy Showcase
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF0B0E17),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0xFFFFD700), width: 1.6),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'CAREER STATS & TROPHY SHOWCASE',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11.5,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFFFFD700),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    _buildStatTile('MATCHES', '$totalMatches', Colors.white),
                    const SizedBox(width: 8),
                    _buildStatTile(
                      'WINS',
                      '$totalWins ($winPct%)',
                      const Color(0xFF10B981),
                    ),
                    const SizedBox(width: 8),
                    _buildStatTile(
                      'AVG SCORE',
                      offline.averageFinalScore.toStringAsFixed(1),
                      const Color(0xFFFFD700),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    _buildStatTile(
                      'AI HIGH',
                      offline.highestAiScore.toStringAsFixed(1),
                      const Color(0xFFE11D48),
                    ),
                    const SizedBox(width: 8),
                    _buildStatTile(
                      'PEER HIGH',
                      offline.highestPeerScore.toStringAsFixed(1),
                      const Color(0xFF06B6D4),
                    ),
                    const SizedBox(width: 8),
                    _buildStatTile(
                      'SOCIAL HIGH',
                      offline.highestSocialScore.toStringAsFixed(1),
                      const Color(0xFFF59E0B),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),
          _buildStageEntranceAndCrowdFxSelector(
            resolveAvatarArchetype(profile.avatarArchetypeId),
          ),
          const SizedBox(height: 16),

          // Fixture #9 & #15: 5-Tier Character Mastery Track & Undercover Legend Frame
          Builder(
            builder: (context) {
              final activeArchetype =
                  resolveAvatarArchetype(profile.avatarArchetypeId);
              final totalTakes = offline.matchHistoryLog.length;
              final masteryTier = ((totalTakes ~/ 2) + 1).clamp(1, 5);
              const tierNames = <String>[
                'Tier 1: Understudy',
                'Tier 2: Featured Extra',
                'Tier 3: Method Specialist (Golden Aura Unlocked)',
                'Tier 4: Box Office Draw',
                'Tier 5: Studio Legend (Layer 5 Animated Prop FX Unlocked)',
              ];
              return Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFF0B0E17),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: const Color(0xFFFFD700),
                    width: 1.8,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            '🎖️ 5-TIER CHARACTER MASTERY · ${activeArchetype.name.toUpperCase()}',
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 11,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFFFFD700),
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0x33A55577),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: const Color(0xFFA55577)),
                          ),
                          child: const Text(
                            '🕵️ UNDERCOVER LEGEND FRAME',
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 8.5,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFFF5DEB3),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      tierNames[masteryTier - 1],
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: LinearProgressIndicator(
                        value: (masteryTier / 5.0).clamp(0.2, 1.0),
                        minHeight: 7,
                        backgroundColor: const Color(0xFF1E293B),
                        valueColor: const AlwaysStoppedAnimation<Color>(
                          Color(0xFFFFD700),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Layer 5 Animated Prop FX: Method Actor (24K Gold Skull) · Mob Boss (Ember Cigar Smoke) · Diva (Diamond Flashbulb Halo) · Sci-Fi Pilot (Cyan Visor HUD)',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 10,
                        height: 1.35,
                        color: Color(0xFF94A3B8),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),

          const SizedBox(height: 16),

          // 4. Onboarding & Acting DNA Summary (Editable)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF0B0E17),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0xFFA855F7), width: 1.6),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'ONBOARDING & ACTING DNA SUMMARY (TAP CHIPS TO CUSTOMIZE)',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFFA855F7),
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  'Favorite Soundstage Eras:',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFFCBD5E1),
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: _kAvailableEras.map((era) {
                    final selected = profile.favoriteEras.contains(era);
                    return FilterChip(
                      label: Text(era),
                      selected: selected,
                      selectedColor: const Color(0x33F59E0B),
                      checkmarkColor: const Color(0xFFFFD700),
                      onSelected: (val) async {
                        HapticFeedback.selectionClick();
                        final next = List<String>.from(profile.favoriteEras);
                        if (val) {
                          next.add(era);
                        } else if (next.length > 1) {
                          next.remove(era);
                        }
                        await AuthService.instance.upsertAdditiveProfileFields(
                          favoriteEras: next,
                        );
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Acting Strengths & Archetype DNA:',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFFCBD5E1),
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: _kAvailableStrengths.map((str) {
                    final selected = profile.actingStrengths.contains(str);
                    return FilterChip(
                      label: Text(str),
                      selected: selected,
                      selectedColor: const Color(0x3306B6D4),
                      checkmarkColor: const Color(0xFF06B6D4),
                      onSelected: (val) async {
                        HapticFeedback.selectionClick();
                        final next = List<String>.from(profile.actingStrengths);
                        if (val) {
                          next.add(str);
                        } else if (next.length > 1) {
                          next.remove(str);
                        }
                        await AuthService.instance.upsertAdditiveProfileFields(
                          actingStrengths: next,
                        );
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12),
                Text(
                  'Vocal Projection Baseline: ${profile.vocalProjectionDb.toStringAsFixed(1)} dBFS · Physical Style: ${profile.physicalStyle}',
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11,
                    color: Color(0xFFF5DEB3),
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: _kAvailableDialects.map((dialect) {
                    final active = profile.regionalDialect == dialect;
                    return ChoiceChip(
                      label: Text(dialect),
                      selected: active,
                      onSelected: (_) {
                        HapticFeedback.selectionClick();
                        AuthService.instance.upsertAdditiveProfileFields(
                          regionalDialect: dialect,
                        );
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: _kAvailablePhysicalStyles.map((style) {
                    final active = profile.physicalStyle == style;
                    return ChoiceChip(
                      label: Text(style),
                      selected: active,
                      onSelected: (_) {
                        HapticFeedback.selectionClick();
                        AuthService.instance.upsertAdditiveProfileFields(
                          physicalStyle: style,
                        );
                      },
                    );
                  }).toList(),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // 5. Google Play Store Privacy, Terms & Account Deletion Compliance
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF140B12),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0xFFE11D48), width: 1.6),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'PRIVACY, TERMS & ACCOUNT MANAGEMENT',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11.5,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFFE11D48),
                  ),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () async {
                    HapticFeedback.mediumImpact();
                    final msg = await AuthService.instance
                        .refreshEntitlementsFromCloud();
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(msg)),
                    );
                  },
                  icon: const Icon(Icons.sync_rounded, size: 18),
                  label: const Text('Refresh Entitlements'),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => LegalDocumentsScreen.open(
                          context,
                          type: LegalDocumentType.privacyPolicy,
                        ),
                        icon: const Icon(Icons.privacy_tip_outlined, size: 16),
                        label: const FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text('Privacy Policy'),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => LegalDocumentsScreen.open(
                          context,
                          type: LegalDocumentType.termsOfService,
                        ),
                        icon: const Icon(Icons.gavel_rounded, size: 16),
                        label: const FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text('Terms of Service'),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () async {
                    HapticFeedback.mediumImpact();
                    await OfflineManager.instance
                        .clearLocalCacheAndOfflineQueue();
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Cleared Local Scene Cache & Offline Queue!',
                        ),
                      ),
                    );
                  },
                  icon: const Icon(Icons.cleaning_services_rounded, size: 18),
                  label: const Text('Clear Local Cache & Offline Queue'),
                ),
                const SizedBox(height: 8),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFE11D48),
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () async {
                    final confirm = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        backgroundColor: const Color(0xFF0B0E17),
                        title: const Text(
                          'Delete Actor Profile & Account Data?',
                          style: TextStyle(color: Colors.white),
                        ),
                        content: const Text(
                          'This permanently deletes your Actor Profile and personal data from local storage and Supabase.',
                          style: TextStyle(color: Color(0xFFCBD5E1)),
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.of(ctx).pop(false),
                            child: const Text('CANCEL'),
                          ),
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFFE11D48),
                            ),
                            onPressed: () => Navigator.of(ctx).pop(true),
                            child: const Text('DELETE ACCOUNT'),
                          ),
                        ],
                      ),
                    );
                    if (confirm == true && context.mounted) {
                      await AuthService.instance
                          .deleteCurrentActorProfileAndData();
                      if (!context.mounted) return;
                      Navigator.of(context).pushAndRemoveUntil(
                        MaterialPageRoute<void>(
                          builder: (_) => const AuthScreen(),
                        ),
                        (_) => false,
                      );
                    }
                  },
                  icon: const Icon(Icons.delete_forever_rounded, size: 18),
                  label: const Text('Delete Actor Profile & Account Data'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMiniStatusChip(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontFamily: 'monospace',
          fontSize: 9.5,
          fontWeight: FontWeight.w900,
          color: color,
        ),
      ),
    );
  }

  Widget _buildStatTile(String label, String value, Color accent) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: const Color(0xFF07090E),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFF1E293B)),
        ),
        child: Column(
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 9.5,
                  color: Color(0xFF94A3B8),
                ),
              ),
            ),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                  color: accent,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStageEntranceAndCrowdFxSelector(AvatarArchetype archetype) {
    final cards = <({
      String id,
      String badge,
      String title,
      String subtitle,
      Color accent,
      Widget rig,
      VoidCallback onActivate,
    })>[
      (
        id: 'paparazzi_frenzy',
        badge: 'LEFT FLANK · PAPARAZZI DUO',
        title: 'Paparazzi Flash Frenzy Entrance',
        subtitle:
            'Tap to trigger an immediate blinding Paparazzi Flash Frenzy + shutter burst & equip as your Stage Entrance.',
        accent: const Color(0xFFFFD700),
        rig: const LeftFlankPaparazziDuoRig(
          phase: 0.35,
          height: 112,
        ),
        onActivate: () {
          HapticFeedback.heavyImpact();
          SoundstageAudioController.instance.playPaparazziFlashBurst();
          setState(() {
            _selectedStageEntranceFx = 'paparazzi_frenzy';
            _fxFrenzyPulse = 1.0;
          });
          Future<void>.delayed(const Duration(milliseconds: 520), () {
            if (mounted) {
              setState(() => _fxFrenzyPulse = 0.0);
            }
          });
        },
      ),
      (
        id: 'velvet_carpet_pov',
        badge: 'POV · RED CARPET RUNNER',
        title: '3D Velvet Carpet Vignette & Spotlight Sweep',
        subtitle:
            'Tap to toggle the 3D Velvet Carpet stage vignette and Hollywood searchlight sweep around your dressing room mirror.',
        accent: const Color(0xFFE11D48),
        rig: const FirstPersonRedCarpetPovCardRig(
          phase: 0.5,
          height: 112,
        ),
        onActivate: () {
          HapticFeedback.mediumImpact();
          SoundstageAudioController.instance.playCurtainSwish();
          setState(() {
            _selectedStageEntranceFx = 'velvet_carpet_pov';
            _velvetVignetteActive = !_velvetVignetteActive;
          });
        },
      ),
      (
        id: 'vip_hype_entourage',
        badge: 'RIGHT FLANK · VIP HYPE',
        title: 'VIP Entourage Cheering & Golden Rose Shower',
        subtitle:
            'Tap to fire a live VIP Entourage cheering burst + Golden Rose shower on stage.',
        accent: const Color(0xFF0CB6D4),
        rig: const RightFlankVipEntourageRig(
          phase: 0.65,
          height: 112,
        ),
        onActivate: () {
          HapticFeedback.heavyImpact();
          SoundstageAudioController.instance.playCrowdOvation();
          setState(() {
            _selectedStageEntranceFx = 'vip_hype_entourage';
          });
        },
      ),
    ];

    return AnimatedContainer(
      duration: const Duration(milliseconds: 240),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _fxFrenzyPulse > 0.5
            ? const Color(0xFF282112)
            : (_velvetVignetteActive
                ? const Color(0xFF1A0710)
                : const Color(0xEB0B0E17)),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: _fxFrenzyPulse > 0.5
              ? const Color(0xFFFFD700)
              : (_velvetVignetteActive
                  ? const Color(0xFFE11D48)
                  : archetype.rimAccentColor),
          width: 2.2,
        ),
        boxShadow: [
          if (_fxFrenzyPulse > 0.5)
            const BoxShadow(
              color: Color(0xAAFFD700),
              blurRadius: 24,
              spreadRadius: 3,
            ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.auto_awesome_motion_rounded,
                color: Color(0xFFFFD700),
                size: 18,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'STAGE ENTRANCE & CROWD FX SELECTOR · CINEMATIC PARALLAX RIGS',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 10.5,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.8,
                    color: Color(0xFFFFD700),
                  ),
                ),
              ),
              if (_velvetVignetteActive)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0x33E11D48),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: const Color(0xFFE11D48)),
                  ),
                  child: const Text(
                    'VELVET VIGNETTE ON',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 8.5,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFFF5DEB3),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Tap any Red Carpet Flank Card below to preview its live audio/visual stage burst and equip your signature soundstage entrance:',
            style: TextStyle(
              fontSize: 11.5,
              color: Color(0xFFCBD5E1),
              height: 1.35,
            ),
          ),
          const SizedBox(height: 12),
          for (final item in cards) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: GestureDetector(
                onTap: item.onActivate,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: _selectedStageEntranceFx == item.id
                        ? item.accent.withValues(alpha: 0.14)
                        : const Color(0xFF07090E),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: _selectedStageEntranceFx == item.id
                          ? item.accent
                          : const Color(0xFF1E293B),
                      width: _selectedStageEntranceFx == item.id ? 2.2 : 1.3,
                    ),
                  ),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 112,
                        height: 88,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: item.rig,
                        ),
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
                                    item.badge,
                                    style: TextStyle(
                                      fontFamily: 'monospace',
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w900,
                                      color: item.accent,
                                    ),
                                  ),
                                ),
                                if (_selectedStageEntranceFx == item.id)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: item.accent,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: const Text(
                                      'EQUIPPED',
                                      style: TextStyle(
                                        fontFamily: 'monospace',
                                        fontSize: 8.5,
                                        fontWeight: FontWeight.w900,
                                        color: Color(0xFF05070B),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              item.title,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w900,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              item.subtitle,
                              style: const TextStyle(
                                fontSize: 11,
                                color: Color(0xFF94A3B8),
                                height: 1.3,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

