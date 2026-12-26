import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../dashboard_marquee.dart';
import '../lobby.dart';
import '../platform/pending_room_invite_controller.dart';
import '../ui/intro_cinematic.dart';
import '../ui/studio_permissions_gate_sheet.dart';
import '../ui/transitions.dart';
import 'auth_service.dart';
import 'nda_tester_gate.dart';
import 'onboarding_questionnaire.dart';

typedef AuthScreen = LivingMarqueeLoginScreen;

/// "The Living Marquee" Login & Persistent Onboarding Entry Screen (`AuthScreen`).
/// Features a dark obsidian canvas (`#07090E`) with slow-moving Cyan, Purple,
/// and Amber neon spotlights, the signature `ActLikeItBrandLogo` (`Hero(tag: 'act_like_it_ulogo')`),
/// and Dual-Track Auth:
/// - Track A ("Claim Your Star"): Full Cloud Auth + Casting Questionnaire
/// - Track B ("Sneak Backstage"): Instant Express Pass with Avatar Selector
class LivingMarqueeLoginScreen extends StatefulWidget {
  const LivingMarqueeLoginScreen({super.key});

  @override
  State<LivingMarqueeLoginScreen> createState() =>
      _LivingMarqueeLoginScreenState();
}

class _LivingMarqueeLoginScreenState extends State<LivingMarqueeLoginScreen>
    with TickerProviderStateMixin {
  late final AnimationController _spotlightController;
  late final AnimationController _cardEntranceController;
  late final Animation<double> _cardFadeAnimation;
  late final Animation<Offset> _cardSlideAnimation;
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _usernameController = TextEditingController();

  bool _isSignUpMode = false;
  bool _isTrackBSneakBackstage = false;
  String _selectedArchetypeId = 'the_method_actor';
  int _birthYear = 1998;
  bool _isSubmitting = false;
  String? _statusMessage;

  @override
  void initState() {
    super.initState();
    _spotlightController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 14),
    )..repeat(reverse: true);

    // Staggered Sign In / Sign Up Card Rise (350ms–900ms) underneath Hero Logo
    _cardEntranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..forward();

    final cardCurve = CurvedAnimation(
      parent: _cardEntranceController,
      curve: const Interval(0.32, 1.0, curve: Curves.easeOutCubic),
    );
    _cardFadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(cardCurve);
    _cardSlideAnimation = Tween<Offset>(
      begin: const Offset(0.0, 0.12),
      end: Offset.zero,
    ).animate(cardCurve);

    _restoreExistingSessionIfAvailable();
    final forcedNotice = AuthService.instance.consumeForcedSignOutNotice();
    if (forcedNotice != null && forcedNotice.isNotEmpty) {
      _statusMessage = forcedNotice;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFF991B1B),
            duration: const Duration(seconds: 5),
            content: Text(
              forcedNotice,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        );
      });
    }
    unawaited(
      SoundstageAudioController.instance.enterZone(
        SoundstageZone.castingSignUpSet,
      ),
    );
  }

  Future<void> _restoreExistingSessionIfAvailable() async {
    await AuthService.instance.initialize();
    if (!mounted) return;
    final profile = AuthService.instance.currentProfile;
    if (profile != null) {
      _emailController.text = profile.email;
      _usernameController.text = profile.username;
      _birthYear = profile.birthYear;
      _selectedArchetypeId = profile.avatarArchetypeId;
      setState(() {});
    }
  }

  @override
  void dispose() {
    _spotlightController.dispose();
    _cardEntranceController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _usernameController.dispose();
    super.dispose();
  }

  Future<void> _ensureUpfrontPermissionsBeforeStage() async {
    if (!mounted) return;
    await StudioPermissionsGateSheet.showIfNeeded(
      context,
      isStartupTrigger: false,
      contextHeadline: 'STUDIO CLEARANCE · READY TO ROLL',
    );
  }

  /// Fast-tracks authenticated users or Track B Guests straight into a pending
  /// invited 6-digit Green Room without showing a Day-0 paywall.
  Future<void> _navigateToPostAuthDestination() async {
    if (!mounted) return;
    final String? inviteCode =
        PendingRoomInviteController.instance.consumePendingRoomCode();
    if (inviteCode != null && inviteCode.length == 6) {
      await BespokeTransitionEngine.navigateReplacement<void>(
        context: context,
        type: BespokeTransitionType.soundstageDoorSlam,
        destination: LobbyMatchmakingScreen(
          startInJoinMode: true,
          autoJoinRoomCode: inviteCode,
        ),
      );
      return;
    }
    await BespokeTransitionEngine.navigateReplacement<void>(
      context: context,
      type: BespokeTransitionType.crimsonVelvetCurtain,
      destination: const EscaladeVipDashboardScreen(),
    );
  }

  Future<void> _handleAuthSubmit() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text;

    // 1. Founder Tech-Staff login (founder88 / admin88 verified via salted digests)
    if (!_isSignUpMode &&
        OfficialClosedAlphaNdaGateWrapper.verifyFounderAdminCredentials(
          email,
          password,
        )) {
      HapticFeedback.heavyImpact();
      unawaited(
        SoundstageAudioController.instance.playSfx(
          SoundstageSfx.clapperSnap,
        ),
      );
      setState(() {
        _isSubmitting = true;
        _statusMessage = null;
      });
      try {
        await AuthService.instance.authenticateFounderAccount(
          username: email,
          password: password,
          avatarArchetypeId: _selectedArchetypeId,
        );
        if (!mounted) return;
        await _ensureUpfrontPermissionsBeforeStage();
        if (!mounted) return;
        await _navigateToPostAuthDestination();
      } finally {
        if (mounted) {
          setState(() => _isSubmitting = false);
        }
      }
      return;
    }

    // 2. 12 Hidden VIP Tester username/password login (no '@' -> server-side bcrypt RPC)
    if (!_isSignUpMode && email.isNotEmpty && !email.contains('@')) {
      if (password.length < 4) {
        setState(() {
          _statusMessage = 'Please enter your backstage password.';
        });
        return;
      }
      HapticFeedback.heavyImpact();
      unawaited(
        SoundstageAudioController.instance.playSfx(
          SoundstageSfx.clapperSnap,
        ),
      );
      setState(() {
        _isSubmitting = true;
        _statusMessage = null;
      });
      try {
        final vipProfile =
            await AuthService.instance.authenticateVipTesterAccount(
          username: email,
          password: password,
          avatarArchetypeId: _selectedArchetypeId,
        );
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFF065F46),
            content: Text(
              'VIP ALL-ACCESS ACTIVE · Welcome, ${vipProfile.username}! ∞ Tokens & All Vaults Unlocked.',
              style: const TextStyle(
                fontFamily: 'monospace',
                fontWeight: FontWeight.w900,
                color: Colors.white,
              ),
            ),
          ),
        );
        await _ensureUpfrontPermissionsBeforeStage();
        if (!mounted) return;
        if (!vipProfile.onboardingCompleted &&
            !PendingRoomInviteController.instance.hasPendingInvite) {
          await Navigator.of(context).pushReplacement(
            MaterialPageRoute(
              builder: (_) => OnboardingQuestionnaireScreen(
                initialUsername: vipProfile.username,
                initialBirthYear: vipProfile.birthYear,
                initialArchetypeId: vipProfile.avatarArchetypeId,
              ),
            ),
          );
        } else {
          await _navigateToPostAuthDestination();
        }
      } catch (e) {
        if (!mounted) return;
        setState(() {
          _statusMessage = _formatFriendlyAuthError(e);
        });
      } finally {
        if (mounted) {
          setState(() => _isSubmitting = false);
        }
      }
      return;
    }

    if (email.isEmpty || !email.contains('@')) {
      setState(() {
        _statusMessage =
            'Please enter a valid stage email address (or tester username when signing in).';
      });
      return;
    }
    if (password.length < 6) {
      setState(() {
        _statusMessage = 'Password must be at least 6 characters.';
      });
      return;
    }

    HapticFeedback.mediumImpact();
    unawaited(
      SoundstageAudioController.instance.playSfx(
        SoundstageSfx.clapperSnap,
      ),
    );
    setState(() {
      _isSubmitting = true;
      _statusMessage = null;
    });

    try {
      if (_isSignUpMode) {
        final createdProfile =
            await AuthService.instance.signUpWithEmailAndPassword(
          email: email,
          password: password,
          username: _usernameController.text.trim(),
          birthYear: _birthYear,
        );

        if (!mounted) return;
        await _ensureUpfrontPermissionsBeforeStage();
        if (!mounted) return;
        await Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (_) => OnboardingQuestionnaireScreen(
              initialUsername: createdProfile.username,
              initialBirthYear: createdProfile.birthYear,
              initialArchetypeId: _selectedArchetypeId,
            ),
          ),
        );
      } else {
        final hydratedProfile =
            await AuthService.instance.signInWithEmailAndPassword(
          email: email,
          password: password,
        );

        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFF0B0E17),
            content: Text(
              'Welcome back, ${hydratedProfile.username}! Restored ${hydratedProfile.aiTokenBalance} AI Tokens · Eras: ${hydratedProfile.favoriteEras.join(", ")}',
              style: const TextStyle(color: Colors.white),
            ),
          ),
        );

        await _ensureUpfrontPermissionsBeforeStage();
        if (!mounted) return;
        if (!hydratedProfile.onboardingCompleted &&
            !PendingRoomInviteController.instance.hasPendingInvite) {
          await Navigator.of(context).pushReplacement(
            MaterialPageRoute(
              builder: (_) => OnboardingQuestionnaireScreen(
                initialUsername: hydratedProfile.username,
                initialBirthYear: hydratedProfile.birthYear,
                initialArchetypeId: hydratedProfile.avatarArchetypeId,
              ),
            ),
          );
        } else {
          await _navigateToPostAuthDestination();
        }
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _statusMessage = _formatFriendlyAuthError(e);
      });
    } finally {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
      }
    }
  }

  String _formatFriendlyAuthError(Object error) {
    final raw = error.toString();
    final lower = raw.toLowerCase();
    if (lower.contains('invalid_credentials') ||
        lower.contains('invalid login credentials')) {
      return 'Invalid stage email or password. Try again, switch to "NEW ACTOR PASS", or tap "TRACK B · SNEAK BACKSTAGE".';
    }
    if (lower.contains('user_already_exists') ||
        lower.contains('already registered')) {
      return 'That stage email is already registered. Switch to "SIGN IN" to claim your pass.';
    }
    if (lower.contains('rate_limit') || lower.contains('too many requests')) {
      return 'Too many backstage attempts. Wait a moment or use "TRACK B · SNEAK BACKSTAGE".';
    }
    return raw
        .replaceFirst('Exception: ', '')
        .replaceAll(RegExp(r'AuthApiException\(message:\s*'), '')
        .replaceAll(RegExp(r',\s*statusCode:.*\)'), '');
  }

  @override
  Widget build(BuildContext context) {
    if (!OfficialClosedAlphaNdaGateWrapper.isSessionUnlockedSync()) {
      return const OfficialClosedAlphaNdaGateWrapper(
        child: LivingMarqueeLoginScreen(),
      );
    }

    final existingProfile = AuthService.instance.currentProfile;

    return Scaffold(
      backgroundColor: const Color(0xFF07090E),
      body: Stack(
        children: [
          // Slow-moving animated neon spotlights (Cyan, Purple, Amber)
          Positioned.fill(
            child: AnimatedBuilder(
              animation: _spotlightController,
              builder: (context, _) {
                return CustomPaint(
                  painter: _LivingMarqueeLoginSpotlightPainter(
                    progress: _spotlightController.value,
                  ),
                );
              },
            ),
          ),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 22,
                  vertical: 20,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildMarqueeCrest(),
                      const SizedBox(height: 12),
                      const SoundstageAudioConsoleBar(
                        zone: SoundstageZone.castingSignUpSet,
                        compact: true,
                      ),
                      const SizedBox(height: 14),
                      FadeTransition(
                        opacity: _cardFadeAnimation,
                        child: SlideTransition(
                          position: _cardSlideAnimation,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (PendingRoomInviteController
                                  .instance.hasPendingInvite) ...[
                                Container(
                                  margin: const EdgeInsets.only(bottom: 14),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 11,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF0B0E17),
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: const Color(0xFFFFD700),
                                      width: 1.8,
                                    ),
                                  ),
                                  child: Row(
                                    children: <Widget>[
                                      const Icon(
                                        Icons.confirmation_num_rounded,
                                        color: Color(0xFFFFD700),
                                        size: 20,
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          'VIP ROOM INVITE #${PendingRoomInviteController.instance.pendingRoomCode} · Sign in or tap Track B Guest to auto-join Green Room!',
                                          style: const TextStyle(
                                            fontFamily: 'monospace',
                                            fontSize: 11,
                                            fontWeight: FontWeight.w900,
                                            color: Color(0xFFFFD700),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                              if (existingProfile != null) ...[
                                _buildInstantResumeBanner(existingProfile),
                                const SizedBox(height: 16),
                              ],
                              _buildAuthCard(),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _handleTrackBSneakBackstage() async {
    if (_isSubmitting) return;
    HapticFeedback.heavyImpact();
    unawaited(
      SoundstageAudioController.instance.playSfx(
        SoundstageSfx.dressingRoomVanity,
      ),
    );
    setState(() {
      _isSubmitting = true;
      _statusMessage = null;
    });

    try {
      final archetype = resolveAvatarArchetype(_selectedArchetypeId);
      final customHandle = _usernameController.text.trim();
      final stageHandle = customHandle.isNotEmpty
          ? customHandle
          : archetype.name.replaceAll(' ', '_');

      await AuthService.instance.saveOnboardingQuestionnaire(
        username: stageHandle,
        birthYear: _birthYear,
        favoriteEras: const <String>['1970s', '2000s'],
        actingStrengths: const <String>['Drama', 'Comedy'],
        avatarArchetypeId: _selectedArchetypeId,
        castingTrack: 'track_b_backstage',
      );

      if (!mounted) return;
      await _ensureUpfrontPermissionsBeforeStage();
      if (!mounted) return;
      await _navigateToPostAuthDestination();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _statusMessage = _formatFriendlyAuthError(e);
      });
    } finally {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
      }
    }
  }

  Widget _buildMarqueeCrest() {
    return const Column(
      children: [
        ActLikeItBrandLogo(
          height: 142,
          compact: false,
          enableHero: true,
          heroTag: kActLikeItBrandLogoHeroTag,
          subtitle: 'PREMIERE CASTING · DUAL-TRACK AUTH',
        ),
        SizedBox(height: 8),
        Text(
          'Choose Track A to Claim Your Star with full cloud sync, or Track B to Sneak Backstage with an instant Archetype Pass.',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 12.0,
            color: Color(0xFFF5DEB3),
            height: 1.35,
          ),
        ),
      ],
    );
  }

  Widget _buildInstantResumeBanner(ActorProfileState profile) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF0B0E17),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF10B981), width: 1.2),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.verified_user_rounded,
            color: Color(0xFF10B981),
            size: 24,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'SAVED PASS: ${profile.username.toUpperCase()}',
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11.5,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${profile.aiTokenBalance} AI Tokens · Eras: ${profile.favoriteEras.join("/")} · Strengths: ${profile.actingStrengths.join("/")}',
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 10.5,
                    color: Color(0xFF94A3B8),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            style: TextButton.styleFrom(
              backgroundColor: const Color(0xFF10B981),
              foregroundColor: const Color(0xFF07090E),
            ),
            onPressed: () async {
              await _ensureUpfrontPermissionsBeforeStage();
              if (!mounted) return;
              unawaited(_navigateToPostAuthDestination());
            },
            child: const Text(
              'STAGE',
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 11,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _handleOneTapSocialSignIn(String provider) async {
    if (_isSubmitting) return;
    HapticFeedback.mediumImpact();
    unawaited(
      SoundstageAudioController.instance.playSfx(
        SoundstageSfx.clapperSnap,
      ),
    );
    setState(() {
      _isSubmitting = true;
      _statusMessage = null;
    });

    try {
      final profile = await AuthService.instance.signInWithSocialOAuthProvider(
        provider: provider,
        preferredUsername: _usernameController.text.trim(),
        avatarArchetypeId: _selectedArchetypeId,
        birthYear: _birthYear,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFF0B0E17),
          content: Text(
            'Signed in via ${provider.toUpperCase()} as ${profile.username} · ${profile.aiTokenBalance} AI Tokens ready!',
            style: const TextStyle(color: Colors.white),
          ),
        ),
      );
      await _ensureUpfrontPermissionsBeforeStage();
      if (!mounted) return;
      await BespokeTransitionEngine.navigateReplacement<void>(
        context: context,
        type: BespokeTransitionType.crimsonVelvetCurtain,
        destination: const EscaladeVipDashboardScreen(),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _statusMessage = _formatFriendlyAuthError(e);
      });
    } finally {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
      }
    }
  }

  Widget _buildOneTapSocialAuthRow() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          '1-TAP PREMIERE SOCIAL SIGN-IN',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: 'monospace',
            fontSize: 10.5,
            fontWeight: FontWeight.w900,
            letterSpacing: 1.0,
            color: Color(0xFFFDE68A),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  backgroundColor: const Color(0xFF0B0E17),
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: Color(0xFF06B6D4), width: 1.6),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(11),
                  ),
                ),
                onPressed: _isSubmitting
                    ? null
                    : () => _handleOneTapSocialSignIn('google'),
                icon: const Icon(
                  Icons.g_mobiledata_rounded,
                  size: 22,
                  color: Color(0xFF38BDF8),
                ),
                label: const Text(
                  'GOOGLE 1-TAP',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  backgroundColor: const Color(0xFF0B0E17),
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: Color(0xFFE2E8F0), width: 1.6),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(11),
                  ),
                ),
                onPressed: _isSubmitting
                    ? null
                    : () => _handleOneTapSocialSignIn('apple'),
                icon: const Icon(
                  Icons.apple_rounded,
                  size: 19,
                  color: Colors.white,
                ),
                label: const Text(
                  'APPLE 1-TAP',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildAuthCard() {
    final currentYear = DateTime.now().year;

    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: const Color(0xF207090E),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: _isSignUpMode
              ? const Color(0xFFE11342)
              : const Color(0xFF0CB6D4),
          width: 2.5,
        ),
        boxShadow: <BoxShadow>[
          const BoxShadow(
            color: Color(0xFF05070B),
            offset: Offset(6, 6),
            blurRadius: 0,
          ),
          BoxShadow(
            color: (_isSignUpMode
                    ? const Color(0xFFE11342)
                    : const Color(0xFF0CB6D4))
                .withValues(alpha: 0.22),
            blurRadius: 28,
            spreadRadius: 1,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildOneTapSocialAuthRow(),
          const SizedBox(height: 14),
          // Dual-Track Selector: Track A (Claim Your Star) vs Track B (Sneak Backstage)
          Row(
            children: [
              Expanded(
                child: _buildModeTab(
                  label: 'TRACK A · CLAIM YOUR STAR',
                  selected: !_isTrackBSneakBackstage,
                  accent: const Color(0xFFF59E0B),
                  onTap: () => setState(() {
                    _isTrackBSneakBackstage = false;
                    _statusMessage = null;
                  }),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildModeTab(
                  label: 'TRACK B · SNEAK BACKSTAGE',
                  selected: _isTrackBSneakBackstage,
                  accent: const Color(0xFF10B981),
                  onTap: () => setState(() {
                    _isTrackBSneakBackstage = true;
                    _statusMessage = null;
                  }),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          // 2.5D Cell-Shaded 14-Archetype Selector Strip
          _buildCellShadedArchetypePicker(),
          const SizedBox(height: 14),
          if (_isTrackBSneakBackstage) ...[
            TextField(
              controller: _usernameController,
              style: const TextStyle(color: Colors.white),
              decoration: _inputDecoration(
                label: 'EXPRESS STAGE HANDLE (OPTIONAL)',
                hint: 'Leave blank to use Archetype Title',
                icon: Icons.badge_outlined,
                accent: const Color(0xFF10B981),
              ),
            ),
            const SizedBox(height: 14),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF10B981),
                foregroundColor: const Color(0xFF07090E),
                padding: const EdgeInsets.symmetric(vertical: 15),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: const BorderSide(color: Color(0xFF05070B), width: 2.5),
                ),
              ),
              onPressed: _isSubmitting ? null : _handleTrackBSneakBackstage,
              icon: const Icon(Icons.bolt_rounded),
              label: const Text(
                '1-TAP EXPRESS GUEST PASS (50 FREE AI TOKENS)',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 11.5,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            const SizedBox(height: 10),
          ] else ...[
          Row(
            children: [
              Expanded(
                child: _buildModeTab(
                  label: 'SIGN IN',
                  selected: !_isSignUpMode,
                  accent: const Color(0xFF06B6D4),
                  onTap: () => setState(() {
                    _isSignUpMode = false;
                    _statusMessage = null;
                  }),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildModeTab(
                  label: 'NEW ACTOR PASS',
                  selected: _isSignUpMode,
                  accent: const Color(0xFFA855F7),
                  onTap: () => setState(() {
                    _isSignUpMode = true;
                    _statusMessage = null;
                  }),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          TextField(
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            style: const TextStyle(color: Colors.white),
            decoration: _inputDecoration(
              label: _isSignUpMode
                  ? 'STAGE EMAIL'
                  : 'STAGE EMAIL OR BACKSTAGE USERNAME',
              hint: _isSignUpMode
                  ? 'actor@studio.com'
                  : 'actor@studio.com or username',
              icon: Icons.alternate_email_rounded,
              accent: const Color(0xFF06B6D4),
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _passwordController,
            obscureText: true,
            style: const TextStyle(color: Colors.white),
            decoration: _inputDecoration(
              label: 'BACKSTAGE PASSWORD',
              hint: '••••••••',
              icon: Icons.lock_outline_rounded,
              accent: const Color(0xFF06B6D4),
            ),
          ),
          if (_isSignUpMode) ...[
            const SizedBox(height: 14),
            TextField(
              controller: _usernameController,
              style: const TextStyle(color: Colors.white),
              decoration: _inputDecoration(
                label: 'STAGE HANDLE (USERNAME)',
                hint: 'e.g., NeonMethodActor',
                icon: Icons.person_outline_rounded,
                accent: const Color(0xFFA855F7),
              ),
            ),
            const SizedBox(height: 14),
            _buildBirthYearStepperRow(currentYear),
          ],
          if (_statusMessage != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFF7F1D1D).withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFEF4444)),
              ),
              child: Text(
                _statusMessage!,
                style: const TextStyle(
                  fontSize: 12,
                  color: Color(0xFFFECACA),
                ),
              ),
            ),
          ],
          const SizedBox(height: 18),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: _isSignUpMode
                  ? const Color(0xFFA855F7)
                  : const Color(0xFF06B6D4),
              foregroundColor: const Color(0xFF090C14),
              padding: const EdgeInsets.symmetric(vertical: 15),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: _isSubmitting ? null : _handleAuthSubmit,
            icon: _isSubmitting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: Color(0xFF090C14),
                    ),
                  )
                : Icon(
                    _isSignUpMode
                        ? Icons.confirmation_number_rounded
                        : Icons.login_rounded,
                    color: const Color(0xFF090C14),
                  ),
            label: Text(
              _isSignUpMode
                  ? 'CREATE PASS & LAUNCH RED CARPET'
                  : 'SIGN IN & SYNC SUPABASE PROFILE',
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 12,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.6,
                color: Color(0xFF090C14),
              ),
            ),
          ),
          const SizedBox(height: 10),
          TextButton.icon(
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => OnboardingQuestionnaireScreen(
                    initialUsername: _usernameController.text.trim(),
                    initialBirthYear: _birthYear,
                    initialArchetypeId: _selectedArchetypeId,
                  ),
                ),
              );
            },
            icon: const Icon(
              Icons.style_rounded,
              size: 16,
              color: Color(0xFFF59E0B),
            ),
            label: const Text(
              'OPEN "THE RED CARPET" CASTING QUESTIONNAIRE',
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: Color(0xFFF59E0B),
              ),
            ),
          ),
          ],
        ],
      ),
    );
  }

  Widget _buildCellShadedArchetypePicker() {
    final chosen = resolveAvatarArchetype(_selectedArchetypeId);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF07090E),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: chosen.primaryInkColor, width: 2.0),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                chosen.signatureIcon,
                color: chosen.primaryInkColor,
                size: 15,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'AVATAR ARCHETYPE: ${chosen.name} (${chosen.roleBadge})',
                      maxLines: 1,
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 10.5,
                        fontWeight: FontWeight.w900,
                        color: chosen.primaryInkColor,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 66,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              itemCount: kFourteenAvatarArchetypes.length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (context, index) {
                final arch = kFourteenAvatarArchetypes[index];
                final selected = arch.id == _selectedArchetypeId;
                return GestureDetector(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() {
                      _selectedArchetypeId = arch.id;
                    });
                    AuthService.instance.updateAvatarArchetype(arch.id);
                  },
                  child: BoondocksAvatarPortrait(
                    archetype: arch,
                    size: selected ? 60 : 52,
                    isSelected: selected,
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBirthYearStepperRow(int currentYear) {
    final minYear = 1945;
    final maxYear = currentYear - 13;
    final is18Plus = (currentYear - _birthYear) >= 18;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF07090E),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF1E293B)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'BIRTH YEAR (18+ GATE)',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 10.5,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFFF59E0B),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  is18Plus ? '18+ After-Hours Verified' : 'Standard Access',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 10,
                    color: is18Plus
                        ? const Color(0xFF10B981)
                        : const Color(0xFF94A3B8),
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: _birthYear > minYear
                ? () {
                    HapticFeedback.selectionClick();
                    setState(() => _birthYear -= 1);
                  }
                : null,
            icon: const Icon(
              Icons.remove_circle_outline_rounded,
              color: Color(0xFFF59E0B),
            ),
          ),
          GestureDetector(
            onTap: () => _openBirthYearPickerModal(minYear, maxYear),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
              decoration: BoxDecoration(
                color: const Color(0xFF0B0E17),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFF59E0B), width: 1.4),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '$_birthYear',
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 14,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Icon(
                    Icons.unfold_more_rounded,
                    size: 15,
                    color: Color(0xFFF59E0B),
                  ),
                ],
              ),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: _birthYear < maxYear
                ? () {
                    HapticFeedback.selectionClick();
                    setState(() => _birthYear += 1);
                  }
                : null,
            icon: const Icon(
              Icons.add_circle_outline_rounded,
              color: Color(0xFFF59E0B),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openBirthYearPickerModal(int minYear, int maxYear) async {
    final years = List<int>.generate(
      maxYear - minYear + 1,
      (i) => maxYear - i,
    );
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF0B0E17),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: SizedBox(
            height: 320,
            child: Column(
              children: [
                const Padding(
                  padding: EdgeInsets.all(14),
                  child: Text(
                    'SELECT BIRTH YEAR (18+ VAULT GATE)',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFFF59E0B),
                    ),
                  ),
                ),
                const Divider(color: Color(0xFF1E293B), height: 1),
                Expanded(
                  child: ListView.builder(
                    itemCount: years.length,
                    itemBuilder: (context, index) {
                      final yr = years[index];
                      final selected = yr == _birthYear;
                      return ListTile(
                        dense: true,
                        selected: selected,
                        selectedTileColor:
                            const Color(0xFFF59E0B).withValues(alpha: 0.15),
                        title: Text(
                          '$yr',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 15,
                            fontWeight:
                                selected ? FontWeight.w900 : FontWeight.w600,
                            color: selected
                                ? const Color(0xFFF59E0B)
                                : Colors.white,
                          ),
                        ),
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setState(() => _birthYear = yr);
                          Navigator.of(ctx).pop();
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildModeTab({
    required String label,
    required bool selected,
    required Color accent,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 11),
        decoration: BoxDecoration(
          color: selected ? accent.withValues(alpha: 0.18) : const Color(0xFF07090E),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? accent : const Color(0xFF1E293B),
            width: selected ? 1.5 : 1.0,
          ),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: 'monospace',
            fontSize: 11,
            fontWeight: FontWeight.w900,
            color: selected ? accent : const Color(0xFF64748B),
          ),
        ),
      ),
    );
  }

  InputDecoration _inputDecoration({
    required String label,
    required String hint,
    required IconData icon,
    required Color accent,
  }) {
    return InputDecoration(
      labelText: label,
      labelStyle: TextStyle(
        fontFamily: 'monospace',
        fontSize: 11,
        fontWeight: FontWeight.w800,
        color: accent,
      ),
      hintText: hint,
      hintStyle: const TextStyle(color: Color(0xFF475569)),
      prefixIcon: Icon(icon, color: accent, size: 19),
      filled: true,
      fillColor: const Color(0xFF07090E),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFF1E293B)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: accent, width: 1.5),
      ),
    );
  }
}

/// Slow-moving Cyan, Purple, and Amber neon spotlights for the Login screen.
class _LivingMarqueeLoginSpotlightPainter extends CustomPainter {
  final double progress;

  const _LivingMarqueeLoginSpotlightPainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final angle = progress * math.pi * 2;

    final cyanPos = Offset(
      size.width * (0.20 + 0.18 * math.cos(angle)),
      size.height * (0.22 + 0.12 * math.sin(angle)),
    );
    final purplePos = Offset(
      size.width * (0.80 - 0.16 * math.sin(angle * 0.85)),
      size.height * (0.48 + 0.14 * math.cos(angle * 0.85)),
    );
    final amberPos = Offset(
      size.width * (0.50 + 0.22 * math.sin(angle * 0.65)),
      size.height * (0.82 - 0.10 * math.cos(angle * 0.65)),
    );

    _paintBeam(
      canvas,
      center: cyanPos,
      radius: size.width * 0.72,
      color: const Color(0xFF0CB6D4).withValues(alpha: 0.18),
    );
    _paintBeam(
      canvas,
      center: purplePos,
      radius: size.width * 0.74,
      color: const Color(0xFFE11342).withValues(alpha: 0.18),
    );
    _paintBeam(
      canvas,
      center: amberPos,
      radius: size.width * 0.68,
      color: const Color(0xFFF5DEB3).withValues(alpha: 0.16),
    );
  }

  void _paintBeam(
    Canvas canvas, {
    required Offset center,
    required double radius,
    required Color color,
  }) {
    final paint = Paint()
      ..shader = RadialGradient(
        colors: <Color>[color, Colors.transparent],
      ).createShader(Rect.fromCircle(center: center, radius: radius));
    canvas.drawCircle(center, radius, paint);
  }

  @override
  bool shouldRepaint(
          covariant _LivingMarqueeLoginSpotlightPainter oldDelegate) =>
      oldDelegate.progress != progress;
}
