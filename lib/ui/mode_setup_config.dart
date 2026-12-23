import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'game_settings_modal.dart';

/// Mode scope separating Single-Player defaults (Wrap-When-Done) from
/// Multiplayer defaults (Fixed 30s / 45s / 60s Round Timer).
enum ModeSetupScope {
  singlePlayer,
  multiplayer;

  String get prefsKey => this == ModeSetupScope.singlePlayer
      ? 'mode_setup_single_v1'
      : 'mode_setup_multi_v1';

  String get title => this == ModeSetupScope.singlePlayer
      ? 'SINGLE PLAYER SETUP'
      : 'MULTIPLAYER SETUP';

  String get enterCtaLabel => this == ModeSetupScope.singlePlayer
      ? '🎬 ENTER SINGLE PLAYER'
      : '🎬 ENTER MULTIPLAYER';
}

/// Pacing / timer cadence selected on the Pre-Game Mode Setup Deck.
enum TakePacingMode {
  wrapWhenDone,
  standardTimed,
  relaxedPlus15,
  fixed30s,
  fixed45s,
  fixed60s;

  bool get isFixedTimer =>
      this == TakePacingMode.fixed30s ||
      this == TakePacingMode.fixed45s ||
      this == TakePacingMode.fixed60s ||
      this == TakePacingMode.standardTimed ||
      this == TakePacingMode.relaxedPlus15;

  bool get isWrapWhenDone => this == TakePacingMode.wrapWhenDone;

  int get fixedDurationSeconds {
    switch (this) {
      case TakePacingMode.wrapWhenDone:
        return 45;
      case TakePacingMode.standardTimed:
      case TakePacingMode.fixed30s:
        return 30;
      case TakePacingMode.relaxedPlus15:
      case TakePacingMode.fixed45s:
        return 45;
      case TakePacingMode.fixed60s:
        return 60;
    }
  }

  int? get fixedSeconds {
    switch (this) {
      case TakePacingMode.wrapWhenDone:
        return null;
      case TakePacingMode.standardTimed:
      case TakePacingMode.fixed30s:
        return 30;
      case TakePacingMode.relaxedPlus15:
      case TakePacingMode.fixed45s:
        return 45;
      case TakePacingMode.fixed60s:
        return 60;
    }
  }

  String get shortChip {
    switch (this) {
      case TakePacingMode.wrapWhenDone:
        return 'WRAP WHEN DONE';
      case TakePacingMode.standardTimed:
        return 'STANDARD';
      case TakePacingMode.relaxedPlus15:
        return 'RELAXED +15s';
      case TakePacingMode.fixed30s:
        return 'FIXED 30s';
      case TakePacingMode.fixed45s:
        return 'FIXED 45s';
      case TakePacingMode.fixed60s:
        return 'FIXED 60s';
    }
  }

  String get shortChipLabel {
    switch (this) {
      case TakePacingMode.wrapWhenDone:
        return 'WRAP WHEN DONE';
      case TakePacingMode.standardTimed:
        return 'STANDARD 30s';
      case TakePacingMode.relaxedPlus15:
        return 'RELAXED +15s';
      case TakePacingMode.fixed30s:
        return 'FIXED 30s TIMER';
      case TakePacingMode.fixed45s:
        return 'FIXED 45s TIMER';
      case TakePacingMode.fixed60s:
        return 'FIXED 60s TIMER';
    }
  }

  String get pillLabel {
    switch (this) {
      case TakePacingMode.wrapWhenDone:
        return 'Wrap-When-Done';
      case TakePacingMode.standardTimed:
        return 'Standard 30s';
      case TakePacingMode.relaxedPlus15:
        return 'Relaxed +15s';
      case TakePacingMode.fixed30s:
        return '30s';
      case TakePacingMode.fixed45s:
        return '45s';
      case TakePacingMode.fixed60s:
        return '60s';
    }
  }

  static TakePacingMode fromName(String? raw, TakePacingMode fallback) {
    final normalized = (raw ?? '').trim();
    for (final value in TakePacingMode.values) {
      if (value.name == normalized) return value;
    }
    return fallback;
  }
}

/// Live HUD guidance density during active camera takes.
enum StageGuidanceLevel {
  full,
  minimal,
  pro;

  String get label {
    switch (this) {
      case StageGuidanceLevel.full:
        return 'FULL';
      case StageGuidanceLevel.minimal:
        return 'MINIMAL';
      case StageGuidanceLevel.pro:
        return 'PRO';
    }
  }

  static StageGuidanceLevel fromName(String? raw, StageGuidanceLevel fallback) {
    final normalized = (raw ?? '').trim();
    for (final value in StageGuidanceLevel.values) {
      if (value.name == normalized) return value;
    }
    return fallback;
  }
}

/// Teleprompter eye-line placement during rolling takes.
enum TeleprompterPlacement {
  underLensStrip,
  lowerThirdClassic;

  String get label => this == TeleprompterPlacement.underLensStrip
      ? 'Under-Lens Eye-Line'
      : 'Lower-Third';

  static TeleprompterPlacement fromName(
    String? raw,
    TeleprompterPlacement fallback,
  ) {
    final normalized = (raw ?? '').trim();
    for (final value in TeleprompterPlacement.values) {
      if (value.name == normalized) return value;
    }
    return fallback;
  }
}

/// Multiplayer match structure chosen on the Pre-Game Setup Deck.
enum MultiplayerFormatOption {
  ensembleSoundstage,
  screenTestDuet,
  threeActTournament;

  String get label {
    switch (this) {
      case MultiplayerFormatOption.ensembleSoundstage:
        return 'Ensemble';
      case MultiplayerFormatOption.screenTestDuet:
        return 'Screen Test Duet';
      case MultiplayerFormatOption.threeActTournament:
        return '3-Act Tournament';
    }
  }

  static MultiplayerFormatOption fromName(
    String? raw,
    MultiplayerFormatOption fallback,
  ) {
    final normalized = (raw ?? '').trim();
    for (final value in MultiplayerFormatOption.values) {
      if (value.name == normalized) return value;
    }
    return fallback;
  }
}

/// 1:1 key mapping to the 8 committed animated tutorials inside `assets/tutorials/`.
enum FeatureTutorialKey {
  guidedFlowWrap,
  underLensBeats,
  curveballForeshadow,
  stoneFacedHazard,
  duetCoStarBeacon,
  voiceRadioDrama,
  multiplayerFixedTimer,
  calibrationJudging,
}

/// Immutable per-scope pre-game setup configuration persisted in `shared_preferences`.
class ModeSetupConfig {
  final ModeSetupScope scope;
  final TakePacingMode pacingMode;
  final StageGuidanceLevel guidanceLevel;
  final TeleprompterPlacement teleprompterPlacement;
  final MultiplayerFormatOption multiplayerFormat;
  final bool improvCurveballEnabled;
  final bool directorTwistCardsEnabled;
  final bool stoneFacedHazardEnabled;
  final bool voiceOnlyRadioMode;
  final bool aiCoStarReaderEnabled;
  final bool practicePassShortcutEnabled;
  final bool audienceHypeDeckEnabled;
  final bool aiJudgingEnabled;
  final bool peerJudgingEnabled;
  final bool socialJudgingEnabled;

  const ModeSetupConfig({
    required this.scope,
    required this.pacingMode,
    required this.guidanceLevel,
    required this.teleprompterPlacement,
    required this.multiplayerFormat,
    required this.improvCurveballEnabled,
    required this.directorTwistCardsEnabled,
    required this.stoneFacedHazardEnabled,
    required this.voiceOnlyRadioMode,
    required this.aiCoStarReaderEnabled,
    required this.practicePassShortcutEnabled,
    required this.audienceHypeDeckEnabled,
    required this.aiJudgingEnabled,
    required this.peerJudgingEnabled,
    required this.socialJudgingEnabled,
  });

  /// Single-Player defaults: Wrap-When-Done pacing, 100% AI Director Judging,
  /// Under-Lens Eye-Line Strip, AI Co-Star Reader ON, Practice Pass Shortcut ON.
  factory ModeSetupConfig.singlePlayerDefaults() {
    return const ModeSetupConfig(
      scope: ModeSetupScope.singlePlayer,
      pacingMode: TakePacingMode.wrapWhenDone,
      guidanceLevel: StageGuidanceLevel.full,
      teleprompterPlacement: TeleprompterPlacement.underLensStrip,
      multiplayerFormat: MultiplayerFormatOption.ensembleSoundstage,
      improvCurveballEnabled: true,
      directorTwistCardsEnabled: false,
      stoneFacedHazardEnabled: false,
      voiceOnlyRadioMode: false,
      aiCoStarReaderEnabled: true,
      practicePassShortcutEnabled: true,
      audienceHypeDeckEnabled: false,
      aiJudgingEnabled: true,
      peerJudgingEnabled: false,
      socialJudgingEnabled: false,
    );
  }

  /// Multiplayer defaults: Fixed 30s Round Timer, Ensemble Soundstage,
  /// Director's Twist Cards ON, Audience Hype Deck ON, AI Judging ON (host can
  /// toggle Peer 35% / Social 15% with dynamic 100% normalization).
  factory ModeSetupConfig.multiplayerDefaults() {
    return const ModeSetupConfig(
      scope: ModeSetupScope.multiplayer,
      pacingMode: TakePacingMode.fixed30s,
      guidanceLevel: StageGuidanceLevel.full,
      teleprompterPlacement: TeleprompterPlacement.underLensStrip,
      multiplayerFormat: MultiplayerFormatOption.ensembleSoundstage,
      improvCurveballEnabled: true,
      directorTwistCardsEnabled: true,
      stoneFacedHazardEnabled: false,
      voiceOnlyRadioMode: false,
      aiCoStarReaderEnabled: true,
      practicePassShortcutEnabled: false,
      audienceHypeDeckEnabled: true,
      aiJudgingEnabled: true,
      peerJudgingEnabled: false,
      socialJudgingEnabled: false,
    );
  }

  /// Base raw weights: AI 50, Peer 35, Social 15 — dynamically normalized to 100%.
  int get normalizedAiPct {
    final int rawAi = aiJudgingEnabled ? 50 : 0;
    final int rawPeer =
        (scope == ModeSetupScope.multiplayer && peerJudgingEnabled) ? 35 : 0;
    final int rawSocial = socialJudgingEnabled ? 15 : 0;
    final int total = rawAi + rawPeer + rawSocial;
    if (total <= 0) return 100;
    return ((rawAi / total) * 100.0).round().clamp(0, 100).toInt();
  }

  int get normalizedPeerPct {
    final int rawAi = aiJudgingEnabled ? 50 : 0;
    final int rawPeer =
        (scope == ModeSetupScope.multiplayer && peerJudgingEnabled) ? 35 : 0;
    final int rawSocial = socialJudgingEnabled ? 15 : 0;
    final int total = rawAi + rawPeer + rawSocial;
    if (total <= 0) return 0;
    return ((rawPeer / total) * 100.0).round().clamp(0, 100).toInt();
  }

  int get normalizedSocialPct {
    final int rawAi = aiJudgingEnabled ? 50 : 0;
    final int rawPeer =
        (scope == ModeSetupScope.multiplayer && peerJudgingEnabled) ? 35 : 0;
    final int rawSocial = socialJudgingEnabled ? 15 : 0;
    final int total = rawAi + rawPeer + rawSocial;
    if (total <= 0) return 0;
    if (!socialJudgingEnabled) return 0;
    return (100 - normalizedAiPct - normalizedPeerPct).clamp(0, 100).toInt();
  }

  String get judgingSummaryLabel {
    final parts = <String>[];
    if (normalizedAiPct > 0) parts.add('AI $normalizedAiPct%');
    if (normalizedPeerPct > 0) parts.add('PEER $normalizedPeerPct%');
    if (normalizedSocialPct > 0) parts.add('SOCIAL $normalizedSocialPct%');
    return parts.isEmpty ? 'AI 100%' : parts.join(' · ');
  }

  bool get duetSplitScreenEnabled =>
      scope == ModeSetupScope.multiplayer &&
      multiplayerFormat == MultiplayerFormatOption.screenTestDuet;

  /// Computes the invisible script-aware safety ceiling for Wrap-When-Done
  /// takes so abandoned takes still cut cleanly without pressuring the actor.
  int computeWrapSafetyCeilingSeconds({
    required int playerWordCount,
    double coStarAudioSeconds = 0.0,
  }) {
    if (!pacingMode.isWrapWhenDone) {
      return pacingMode.fixedDurationSeconds;
    }
    final double rawCeiling =
        (playerWordCount / 2.2) + coStarAudioSeconds + 10.0;
    return rawCeiling.round().clamp(24, 90).toInt();
  }

  ModeSetupConfig copyWith({
    TakePacingMode? pacingMode,
    StageGuidanceLevel? guidanceLevel,
    TeleprompterPlacement? teleprompterPlacement,
    MultiplayerFormatOption? multiplayerFormat,
    bool? improvCurveballEnabled,
    bool? directorTwistCardsEnabled,
    bool? stoneFacedHazardEnabled,
    bool? voiceOnlyRadioMode,
    bool? aiCoStarReaderEnabled,
    bool? practicePassShortcutEnabled,
    bool? audienceHypeDeckEnabled,
    bool? aiJudgingEnabled,
    bool? peerJudgingEnabled,
    bool? socialJudgingEnabled,
  }) {
    final bool nextAi = aiJudgingEnabled ?? this.aiJudgingEnabled;
    final bool nextPeer = scope == ModeSetupScope.multiplayer
        ? (peerJudgingEnabled ?? this.peerJudgingEnabled)
        : false;
    final bool nextSocial = socialJudgingEnabled ?? this.socialJudgingEnabled;

    // Never allow all 3 judging pillars to be turned OFF simultaneously.
    final bool safeAi = (!nextAi && !nextPeer && !nextSocial) ? true : nextAi;

    return ModeSetupConfig(
      scope: scope,
      pacingMode: pacingMode ?? this.pacingMode,
      guidanceLevel: guidanceLevel ?? this.guidanceLevel,
      teleprompterPlacement:
          teleprompterPlacement ?? this.teleprompterPlacement,
      multiplayerFormat: multiplayerFormat ?? this.multiplayerFormat,
      improvCurveballEnabled:
          improvCurveballEnabled ?? this.improvCurveballEnabled,
      directorTwistCardsEnabled:
          directorTwistCardsEnabled ?? this.directorTwistCardsEnabled,
      stoneFacedHazardEnabled:
          stoneFacedHazardEnabled ?? this.stoneFacedHazardEnabled,
      voiceOnlyRadioMode: voiceOnlyRadioMode ?? this.voiceOnlyRadioMode,
      aiCoStarReaderEnabled:
          aiCoStarReaderEnabled ?? this.aiCoStarReaderEnabled,
      practicePassShortcutEnabled:
          practicePassShortcutEnabled ?? this.practicePassShortcutEnabled,
      audienceHypeDeckEnabled:
          audienceHypeDeckEnabled ?? this.audienceHypeDeckEnabled,
      aiJudgingEnabled: safeAi,
      peerJudgingEnabled: nextPeer,
      socialJudgingEnabled: nextSocial,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'scope': scope.name,
      'pacingMode': pacingMode.name,
      'guidanceLevel': guidanceLevel.name,
      'teleprompterPlacement': teleprompterPlacement.name,
      'multiplayerFormat': multiplayerFormat.name,
      'improvCurveballEnabled': improvCurveballEnabled,
      'directorTwistCardsEnabled': directorTwistCardsEnabled,
      'stoneFacedHazardEnabled': stoneFacedHazardEnabled,
      'voiceOnlyRadioMode': voiceOnlyRadioMode,
      'aiCoStarReaderEnabled': aiCoStarReaderEnabled,
      'practicePassShortcutEnabled': practicePassShortcutEnabled,
      'audienceHypeDeckEnabled': audienceHypeDeckEnabled,
      'aiJudgingEnabled': aiJudgingEnabled,
      'peerJudgingEnabled': peerJudgingEnabled,
      'socialJudgingEnabled': socialJudgingEnabled,
    };
  }

  factory ModeSetupConfig.fromJson(
    Map<String, dynamic> json, {
    required ModeSetupScope scope,
  }) {
    final defaults = scope == ModeSetupScope.singlePlayer
        ? ModeSetupConfig.singlePlayerDefaults()
        : ModeSetupConfig.multiplayerDefaults();
    final TakePacingMode parsedPacing = TakePacingMode.fromName(
      json['pacingMode']?.toString(),
      defaults.pacingMode,
    );
    // Guard scope-specific pacing values cleanly.
    final TakePacingMode safePacing = scope == ModeSetupScope.singlePlayer
        ? ((parsedPacing == TakePacingMode.wrapWhenDone ||
                parsedPacing == TakePacingMode.standardTimed ||
                parsedPacing == TakePacingMode.relaxedPlus15)
            ? parsedPacing
            : defaults.pacingMode)
        : ((parsedPacing == TakePacingMode.fixed30s ||
                parsedPacing == TakePacingMode.fixed45s ||
                parsedPacing == TakePacingMode.fixed60s)
            ? parsedPacing
            : defaults.pacingMode);

    return defaults.copyWith(
      pacingMode: safePacing,
      guidanceLevel: StageGuidanceLevel.fromName(
        json['guidanceLevel']?.toString(),
        defaults.guidanceLevel,
      ),
      teleprompterPlacement: TeleprompterPlacement.fromName(
        json['teleprompterPlacement']?.toString(),
        defaults.teleprompterPlacement,
      ),
      multiplayerFormat: MultiplayerFormatOption.fromName(
        json['multiplayerFormat']?.toString(),
        defaults.multiplayerFormat,
      ),
      improvCurveballEnabled: json['improvCurveballEnabled'] is bool
          ? json['improvCurveballEnabled'] as bool
          : defaults.improvCurveballEnabled,
      directorTwistCardsEnabled: json['directorTwistCardsEnabled'] is bool
          ? json['directorTwistCardsEnabled'] as bool
          : defaults.directorTwistCardsEnabled,
      stoneFacedHazardEnabled: json['stoneFacedHazardEnabled'] is bool
          ? json['stoneFacedHazardEnabled'] as bool
          : defaults.stoneFacedHazardEnabled,
      voiceOnlyRadioMode: json['voiceOnlyRadioMode'] is bool
          ? json['voiceOnlyRadioMode'] as bool
          : defaults.voiceOnlyRadioMode,
      aiCoStarReaderEnabled: json['aiCoStarReaderEnabled'] is bool
          ? json['aiCoStarReaderEnabled'] as bool
          : defaults.aiCoStarReaderEnabled,
      practicePassShortcutEnabled: json['practicePassShortcutEnabled'] is bool
          ? json['practicePassShortcutEnabled'] as bool
          : defaults.practicePassShortcutEnabled,
      audienceHypeDeckEnabled: json['audienceHypeDeckEnabled'] is bool
          ? json['audienceHypeDeckEnabled'] as bool
          : defaults.audienceHypeDeckEnabled,
      aiJudgingEnabled: json['aiJudgingEnabled'] is bool
          ? json['aiJudgingEnabled'] as bool
          : defaults.aiJudgingEnabled,
      peerJudgingEnabled: json['peerJudgingEnabled'] is bool
          ? json['peerJudgingEnabled'] as bool
          : defaults.peerJudgingEnabled,
      socialJudgingEnabled: json['socialJudgingEnabled'] is bool
          ? json['socialJudgingEnabled'] as bool
          : defaults.socialJudgingEnabled,
    );
  }
}

/// Singleton controller managing persistent per-scope Pre-Game Setup preferences
/// (`mode_setup_single_v1` and `mode_setup_multi_v1`) and synchronizing them
/// cleanly with `GameSettingsModal.latestConfig` before entering a Soundstage.
class ModeSetupController extends ChangeNotifier {
  ModeSetupController._();
  static final ModeSetupController instance = ModeSetupController._();

  ModeSetupConfig _singlePlayerConfig = ModeSetupConfig.singlePlayerDefaults();
  ModeSetupConfig _multiplayerConfig = ModeSetupConfig.multiplayerDefaults();
  ModeSetupScope _activeScope = ModeSetupScope.singlePlayer;
  bool _loaded = false;

  bool get isLoaded => _loaded;
  ModeSetupScope get activeScope => _activeScope;
  ModeSetupConfig get singlePlayerConfig => _singlePlayerConfig;
  ModeSetupConfig get multiplayerConfig => _multiplayerConfig;

  ModeSetupConfig activeConfigFor(ModeSetupScope scope) {
    return scope == ModeSetupScope.singlePlayer
        ? _singlePlayerConfig
        : _multiplayerConfig;
  }

  Future<void> ensureLoaded() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final String? rawSingle =
          prefs.getString(ModeSetupScope.singlePlayer.prefsKey);
      if (rawSingle != null && rawSingle.trim().isNotEmpty) {
        try {
          final decoded = jsonDecode(rawSingle);
          if (decoded is Map<String, dynamic>) {
            _singlePlayerConfig = ModeSetupConfig.fromJson(
              decoded,
              scope: ModeSetupScope.singlePlayer,
            );
          }
        } catch (e) {
          debugPrint('ModeSetupController singlePlayer decode fallback: $e');
        }
      }
      final String? rawMulti =
          prefs.getString(ModeSetupScope.multiplayer.prefsKey);
      if (rawMulti != null && rawMulti.trim().isNotEmpty) {
        try {
          final decoded = jsonDecode(rawMulti);
          if (decoded is Map<String, dynamic>) {
            _multiplayerConfig = ModeSetupConfig.fromJson(
              decoded,
              scope: ModeSetupScope.multiplayer,
            );
          }
        } catch (e) {
          debugPrint('ModeSetupController multiplayer decode fallback: $e');
        }
      }
    } catch (e) {
      debugPrint('ModeSetupController load notice: $e');
    }
    notifyListeners();
  }

  /// Persists an updated config for [scope] and immediately syncs compatible
  /// gameplay fields into `GameSettingsModal.latestConfig`.
  Future<void> updateConfig(
    ModeSetupScope scope,
    ModeSetupConfig config,
  ) async {
    _activeScope = scope;
    if (scope == ModeSetupScope.singlePlayer) {
      _singlePlayerConfig = config;
    } else {
      _multiplayerConfig = config;
    }
    applyToLegacyGameSettings(scope);
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(scope.prefsKey, jsonEncode(config.toJson()));
    } catch (e) {
      debugPrint('ModeSetupController save notice: $e');
    }
  }

  Future<void> resetToDefaults(ModeSetupScope scope) async {
    final defaults = scope == ModeSetupScope.singlePlayer
        ? ModeSetupConfig.singlePlayerDefaults()
        : ModeSetupConfig.multiplayerDefaults();
    await updateConfig(scope, defaults);
  }

  /// Synchronizes the active scope's Setup Deck flags into `GameSettingsModal`
  /// so downstream Soundstage, Lobby, and Judging engines honor every choice
  /// cleanly without mid-game HUD clutter.
  void applyToLegacyGameSettings(ModeSetupScope scope) {
    _activeScope = scope;
    final cfg = activeConfigFor(scope);
    final prev = GameSettingsModal.latestConfig;
    final bool isMulti = scope == ModeSetupScope.multiplayer;

    GameSettingsModal.latestConfig = prev.copyWith(
      aiTelemetricsEnabled: cfg.aiJudgingEnabled,
      peerJudgingEnabled: isMulti ? cfg.peerJudgingEnabled : false,
      socialJudgingEnabled: cfg.socialJudgingEnabled,
      improvRouletteWildcard: cfg.improvCurveballEnabled,
      stoneFacedNoLaughHazard: cfg.stoneFacedHazardEnabled,
      voiceOnlyRadioDrama: cfg.voiceOnlyRadioMode,
      screenTestDuetMode: isMulti &&
          cfg.multiplayerFormat == MultiplayerFormatOption.screenTestDuet,
      threeActBlockbusterTournament: isMulti &&
          cfg.multiplayerFormat == MultiplayerFormatOption.threeActTournament,
    );
  }
}
