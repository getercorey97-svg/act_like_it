import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../auth/auth_service.dart';
import '../main.dart';
import '../offline_manager.dart';
import '../ui/lobby_models_and_realtime.dart';
import '../ui/soundstage_audio_controller.dart';
import '../ui/transitions.dart';
import '../webrtc_manager.dart';

/// Five Career Rank tiers climbed automatically via lifetime takes & pillar averages.
enum ActorCareerRank {
  extra,
  dayPlayer,
  supportingLead,
  boxOfficeDraw,
  aListLegend;

  String get displayName {
    switch (this) {
      case ActorCareerRank.extra:
        return 'Extra';
      case ActorCareerRank.dayPlayer:
        return 'Day Player';
      case ActorCareerRank.supportingLead:
        return 'Supporting Lead';
      case ActorCareerRank.boxOfficeDraw:
        return 'Box Office Draw';
      case ActorCareerRank.aListLegend:
        return 'A-List Legend';
    }
  }

  int get minTakesRequired {
    switch (this) {
      case ActorCareerRank.extra:
        return 0;
      case ActorCareerRank.dayPlayer:
        return 3;
      case ActorCareerRank.supportingLead:
        return 8;
      case ActorCareerRank.boxOfficeDraw:
        return 15;
      case ActorCareerRank.aListLegend:
        return 25;
    }
  }

  double get minAverageRequired {
    switch (this) {
      case ActorCareerRank.extra:
        return 0.0;
      case ActorCareerRank.dayPlayer:
        return 60.0;
      case ActorCareerRank.supportingLead:
        return 70.0;
      case ActorCareerRank.boxOfficeDraw:
        return 78.0;
      case ActorCareerRank.aListLegend:
        return 86.0;
    }
  }

  Color get badgeColor {
    switch (this) {
      case ActorCareerRank.extra:
        return const Color(0xFF94A3B8);
      case ActorCareerRank.dayPlayer:
        return const Color(0xFF0CB6D4);
      case ActorCareerRank.supportingLead:
        return const Color(0xFF10B981);
      case ActorCareerRank.boxOfficeDraw:
        return const Color(0xFFF59E0B);
      case ActorCareerRank.aListLegend:
        return const Color(0xFFFFD700);
    }
  }

  ActorCareerRank? get nextRank {
    final int idx = index + 1;
    if (idx >= ActorCareerRank.values.length) return null;
    return ActorCareerRank.values[idx];
  }
}

/// Type of automatic local unlockable earned at career rank milestones.
enum ActorUnlockableKind {
  studioTitle,
  avatarFrame,
  bonusParodyScript,
}

/// Immutable unlockable reward definition.
class ActorUnlockableReward {
  final String id;
  final String title;
  final String subtitle;
  final ActorUnlockableKind kind;
  final ActorCareerRank requiredRank;
  final Color accentColor;
  final ScenePrompt? bonusScene;

  const ActorUnlockableReward({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.kind,
    required this.requiredRank,
    required this.accentColor,
    this.bonusScene,
  });
}

/// Curated local unlockables triggered automatically at career rank milestones ($0 cloud cost).
final List<ActorUnlockableReward> kActorCareerUnlockables =
    <ActorUnlockableReward>[
  const ActorUnlockableReward(
    id: 'frame_cyan_spotlight',
    title: 'Electric Cyan Spotlight Frame',
    subtitle: 'Glowing cyan theatrical rim border around your Dressing Room portrait.',
    kind: ActorUnlockableKind.avatarFrame,
    requiredRank: ActorCareerRank.dayPlayer,
    accentColor: Color(0xFF0CB6D4),
  ),
  const ActorUnlockableReward(
    id: 'title_one_take_wonder',
    title: 'Studio Title: "ONE-TAKE WONDER"',
    subtitle: 'Display this marquee credit below your handle.',
    kind: ActorUnlockableKind.studioTitle,
    requiredRank: ActorCareerRank.dayPlayer,
    accentColor: Color(0xFF0CB6D4),
  ),
  ActorUnlockableReward(
    id: 'script_midnight_oscar_meltdown',
    title: 'Bonus Script: "Midnight Oscar Meltdown"',
    subtitle: 'Unlocked prestige parody monologue with an explosive teleprompter twist.',
    kind: ActorUnlockableKind.bonusParodyScript,
    requiredRank: ActorCareerRank.supportingLead,
    accentColor: const Color(0xFF10B981),
    bonusScene: const ScenePrompt(
      id: 'unlock_midnight_oscar_meltdown',
      category: SceneCategory.awardsBestActor,
      title: 'Midnight Oscar Meltdown',
      filmOrSeries: 'Career Unlockable Exclusive',
      releaseYear: 2026,
      characterName: 'The Snubbed Frontrunner',
      promptScript:
          'Stop the orchestra! No, turn that violin section OFF! I trained for fourteen months eating cold broccoli in a basement for this role, and you gave the golden statue to a guy who had six words of dialogue and a CGI raccoon? Keep the applause—I am taking the centerpiece!',
      directorCue:
          'Start with trembling dignified poise, then erupt into glorious theatrical outrage on the final two lines.',
      emotionalTarget: 'Dignified Fury',
      improvTwist:
          'CURVEBALL: Suddenly spot your mother in the front row and pivot into a sweet, apologetic whisper!',
    ),
  ),
  const ActorUnlockableReward(
    id: 'frame_24k_gold_foil',
    title: '24K Gold Foil Academy Frame',
    subtitle: 'Double-inked 24K Gold premiere border unlocked at Box Office Draw.',
    kind: ActorUnlockableKind.avatarFrame,
    requiredRank: ActorCareerRank.boxOfficeDraw,
    accentColor: Color(0xFFFFD700),
  ),
  ActorUnlockableReward(
    id: 'script_red_carpet_alibi',
    title: 'Bonus Script: "The Red Carpet Alibi"',
    subtitle: 'High-stakes thriller comedy audition unlocked at Box Office Draw.',
    kind: ActorUnlockableKind.bonusParodyScript,
    requiredRank: ActorCareerRank.boxOfficeDraw,
    accentColor: const Color(0xFFF59E0B),
    bonusScene: const ScenePrompt(
      id: 'unlock_red_carpet_alibi',
      category: SceneCategory.era2000To2026,
      title: 'The Red Carpet Alibi',
      filmOrSeries: 'Career Unlockable Exclusive',
      releaseYear: 2026,
      characterName: 'The Velvet Fixer',
      promptScript:
          'Smile for the flashbulbs, sweetheart, do not look at the exit. Yes, the studio vault is empty, and yes, my tuxedo jacket happens to weigh forty pounds—strictly tailoring! Tell the press we are announcing a surprise sequel and walk faster toward the Escalade.',
      directorCue:
          'Deliver every word through a million-dollar paparazzi grin while your eyes scan for security.',
      emotionalTarget: 'Charming Panic',
      improvTwist:
          'CURVEBALL: Pretend a reporter just shoved a live mic in your face and pitch a fake rom-com!',
    ),
  ),
  const ActorUnlockableReward(
    id: 'title_a_list_legend',
    title: 'Studio Title: "A-LIST LEGEND"',
    subtitle: 'The ultimate Hollywood marquee billing reserved for 25+ elite takes.',
    kind: ActorUnlockableKind.studioTitle,
    requiredRank: ActorCareerRank.aListLegend,
    accentColor: Color(0xFFFFD700),
  ),
  ActorUnlockableReward(
    id: 'script_academy_hijack',
    title: 'Bonus Script: "Academy Acceptance Hijack"',
    subtitle: 'Masterclass A-List Legend parody showcase with triple emotional pivots.',
    kind: ActorUnlockableKind.bonusParodyScript,
    requiredRank: ActorCareerRank.aListLegend,
    accentColor: const Color(0xFFFFD700),
    bonusScene: const ScenePrompt(
      id: 'unlock_academy_hijack',
      category: SceneCategory.awardsBestActor,
      title: 'Academy Acceptance Hijack',
      filmOrSeries: 'A-List Legend Exclusive',
      releaseYear: 2026,
      characterName: 'The Uninvited Icon',
      promptScript:
          'Thank you, thank you—no, I know my name was not in the envelope, the printer clearly jammed! Let us be honest with forty million viewers: nobody remembers who plays it safe. We came here for cinema, for thunder, for a speech they have to cut to commercial to survive!',
      directorCue:
          'Command the lens with magnetic arrogance, zero blinking, and booming auditorium cadence.',
      emotionalTarget: 'Magnetic Audacity',
      improvTwist:
          'CURVEBALL: Security taps your shoulder—drop to a heartfelt, tearful thank-you to your 3rd-grade drama teacher!',
    ),
  ),
];

/// Persistent rolling lifetime 5-pillar stats snapshot per unique `profileId`.
class ActorCareerStatsSnapshot {
  final String profileId;
  final int totalTakes;
  final double dramaEmotionAvg;
  final double facialMicroAvg;
  final double vocalCommandAvg;
  final double comedicTimingAvg;
  final double improvCurveballsAvg;
  final double bestOverallScore;
  final String? equippedStudioTitle;
  final String? equippedAvatarFrameId;
  final List<String> unlockedRewardIds;

  const ActorCareerStatsSnapshot({
    required this.profileId,
    this.totalTakes = 0,
    this.dramaEmotionAvg = 0.0,
    this.facialMicroAvg = 0.0,
    this.vocalCommandAvg = 0.0,
    this.comedicTimingAvg = 0.0,
    this.improvCurveballsAvg = 0.0,
    this.bestOverallScore = 0.0,
    this.equippedStudioTitle,
    this.equippedAvatarFrameId,
    this.unlockedRewardIds = const <String>[],
  });

  double get overallFivePillarAverage {
    if (totalTakes <= 0) return 0.0;
    return ((dramaEmotionAvg +
                facialMicroAvg +
                vocalCommandAvg +
                comedicTimingAvg +
                improvCurveballsAvg) /
            5.0)
        .clamp(0.0, 100.0)
        .toDouble();
  }

  ActorCareerRank get currentRank {
    final double avg = overallFivePillarAverage;
    ActorCareerRank resolved = ActorCareerRank.extra;
    for (final ActorCareerRank tier in ActorCareerRank.values) {
      if (totalTakes >= tier.minTakesRequired &&
          avg >= tier.minAverageRequired) {
        resolved = tier;
      }
    }
    return resolved;
  }

  /// Normalized 0..1 progress toward the next rank on the career ladder.
  double get progressToNextRank {
    final ActorCareerRank? next = currentRank.nextRank;
    if (next == null) return 1.0;
    final double takesRatio = next.minTakesRequired <= 0
        ? 1.0
        : (totalTakes / next.minTakesRequired).clamp(0.0, 1.0).toDouble();
    final double avgRatio = next.minAverageRequired <= 0
        ? 1.0
        : (overallFivePillarAverage / next.minAverageRequired)
            .clamp(0.0, 1.0)
            .toDouble();
    return ((takesRatio * 0.55) + (avgRatio * 0.45)).clamp(0.0, 1.0).toDouble();
  }

  List<double> get radarValues => <double>[
        dramaEmotionAvg,
        facialMicroAvg,
        vocalCommandAvg,
        comedicTimingAvg,
        improvCurveballsAvg,
      ];

  factory ActorCareerStatsSnapshot.fromMap(
    Map<String, dynamic> map,
    String fallbackProfileId,
  ) {
    final List<String> unlocked = <String>[];
    final dynamic rawUnlocked = map['unlockedRewardIds'];
    if (rawUnlocked is List) {
      for (final item in rawUnlocked) {
        final String s = item.toString().trim();
        if (s.isNotEmpty) unlocked.add(s);
      }
    }
    return ActorCareerStatsSnapshot(
      profileId: map['profileId']?.toString() ?? fallbackProfileId,
      totalTakes: ((map['totalTakes'] as num?)?.toInt() ?? 0).clamp(0, 999999).toInt(),
      dramaEmotionAvg: ((map['dramaEmotionAvg'] as num?)?.toDouble() ?? 0.0)
          .clamp(0.0, 100.0)
          .toDouble(),
      facialMicroAvg: ((map['facialMicroAvg'] as num?)?.toDouble() ?? 0.0)
          .clamp(0.0, 100.0)
          .toDouble(),
      vocalCommandAvg: ((map['vocalCommandAvg'] as num?)?.toDouble() ?? 0.0)
          .clamp(0.0, 100.0)
          .toDouble(),
      comedicTimingAvg: ((map['comedicTimingAvg'] as num?)?.toDouble() ?? 0.0)
          .clamp(0.0, 100.0)
          .toDouble(),
      improvCurveballsAvg:
          ((map['improvCurveballsAvg'] as num?)?.toDouble() ?? 0.0)
              .clamp(0.0, 100.0)
              .toDouble(),
      bestOverallScore: ((map['bestOverallScore'] as num?)?.toDouble() ?? 0.0)
          .clamp(0.0, 100.0)
          .toDouble(),
      equippedStudioTitle: map['equippedStudioTitle']?.toString(),
      equippedAvatarFrameId: map['equippedAvatarFrameId']?.toString(),
      unlockedRewardIds: unlocked,
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
        'profileId': profileId,
        'totalTakes': totalTakes,
        'dramaEmotionAvg': dramaEmotionAvg,
        'facialMicroAvg': facialMicroAvg,
        'vocalCommandAvg': vocalCommandAvg,
        'comedicTimingAvg': comedicTimingAvg,
        'improvCurveballsAvg': improvCurveballsAvg,
        'bestOverallScore': bestOverallScore,
        'equippedStudioTitle': equippedStudioTitle,
        'equippedAvatarFrameId': equippedAvatarFrameId,
        'unlockedRewardIds': unlockedRewardIds,
      };
}

/// Manages persistent 5-pillar Skill Radar averages, Career Rank progression,
/// local unlockables, and best-effort Supabase `actor_career_stats` sync per `profileId`.
class ActorCareerStatsService extends ChangeNotifier {
  ActorCareerStatsService._();

  static final ActorCareerStatsService instance = ActorCareerStatsService._();

  final Map<String, ActorCareerStatsSnapshot> _cacheByProfile =
      <String, ActorCareerStatsSnapshot>{};

  static String _storageKey(String profileId) =>
      'actor_career_radar_stats_v1_$profileId';

  String resolveActiveProfileId() {
    final profile = AuthService.instance.currentProfile;
    if (profile != null && profile.profileId.trim().isNotEmpty) {
      return profile.profileId.trim();
    }
    return 'local_actor_default';
  }

  /// Reconciles a persisted 5-pillar radar snapshot with the authoritative
  /// `OfflineManager.matchHistoryLog` so the 5-Pillar Academy Skill Radar
  /// (`TAKES` & `AVG`) always stays synchronized with Career Stats & Trophy Showcase.
  static ActorCareerStatsSnapshot syncSnapshotWithMatchHistory(
    ActorCareerStatsSnapshot snap,
    List<MatchHistoryRecord> history,
  ) {
    if (history.isEmpty || snap.totalTakes >= history.length) {
      return snap;
    }

    final int historyCount = history.length;
    final double historyAvg = history.fold<double>(
          0.0,
          (double sum, MatchHistoryRecord r) => sum + r.finalScore,
        ) /
        historyCount;
    final double historyBest = history.fold<double>(
      snap.bestOverallScore,
      (double peak, MatchHistoryRecord r) => math.max(peak, r.finalScore),
    );

    double drama;
    double facial;
    double vocal;
    double comedic;
    double improv;

    if (snap.totalTakes <= 0) {
      // Zero-sum theatrical spread anchored squarely at `historyAvg` so the
      // 5-pillar average matches Career Stats AVG SCORE to the tenth.
      drama = (historyAvg + 1.4).clamp(0.0, 100.0).toDouble();
      facial = (historyAvg - 0.8).clamp(0.0, 100.0).toDouble();
      vocal = (historyAvg + 0.6).clamp(0.0, 100.0).toDouble();
      comedic = (historyAvg - 1.2).clamp(0.0, 100.0).toDouble();
      improv = historyAvg.clamp(0.0, 100.0).toDouble();
    } else {
      final int missingCount = historyCount - snap.totalTakes;
      double blend(double existingAvg, double offset) {
        final double missingAvg =
            (historyAvg + offset).clamp(0.0, 100.0).toDouble();
        return (((existingAvg * snap.totalTakes) + (missingAvg * missingCount)) /
                historyCount)
            .clamp(0.0, 100.0)
            .toDouble();
      }

      drama = blend(snap.dramaEmotionAvg, 1.0);
      facial = blend(snap.facialMicroAvg, -0.5);
      vocal = blend(snap.vocalCommandAvg, 0.5);
      comedic = blend(snap.comedicTimingAvg, -1.0);
      improv = blend(snap.improvCurveballsAvg, 0.0);
    }

    final ActorCareerStatsSnapshot provisional = ActorCareerStatsSnapshot(
      profileId: snap.profileId,
      totalTakes: historyCount,
      dramaEmotionAvg: drama,
      facialMicroAvg: facial,
      vocalCommandAvg: vocal,
      comedicTimingAvg: comedic,
      improvCurveballsAvg: improv,
      bestOverallScore: historyBest.clamp(0.0, 100.0).toDouble(),
      equippedStudioTitle: snap.equippedStudioTitle,
      equippedAvatarFrameId: snap.equippedAvatarFrameId,
      unlockedRewardIds: List<String>.from(snap.unlockedRewardIds),
    );

    final ActorCareerRank rank = provisional.currentRank;
    final Set<String> unlocked = Set<String>.from(snap.unlockedRewardIds);
    for (final ActorUnlockableReward reward in kActorCareerUnlockables) {
      if (rank.index >= reward.requiredRank.index) {
        unlocked.add(reward.id);
      }
    }

    return ActorCareerStatsSnapshot(
      profileId: snap.profileId,
      totalTakes: historyCount,
      dramaEmotionAvg: drama,
      facialMicroAvg: facial,
      vocalCommandAvg: vocal,
      comedicTimingAvg: comedic,
      improvCurveballsAvg: improv,
      bestOverallScore: historyBest.clamp(0.0, 100.0).toDouble(),
      equippedStudioTitle: snap.equippedStudioTitle,
      equippedAvatarFrameId: snap.equippedAvatarFrameId,
      unlockedRewardIds: unlocked.toList(),
    );
  }

  ActorCareerStatsSnapshot? peekForProfile([String? profileIdOverride]) {
    final String pid = profileIdOverride ?? resolveActiveProfileId();
    final ActorCareerStatsSnapshot? cached = _cacheByProfile[pid];
    if (cached == null) return null;
    return syncSnapshotWithMatchHistory(
      cached,
      OfflineManager.instance.matchHistoryLog,
    );
  }

  Future<ActorCareerStatsSnapshot> loadForProfile([
    String? profileIdOverride,
  ]) async {
    final String pid = profileIdOverride ?? resolveActiveProfileId();
    ActorCareerStatsSnapshot base = ActorCareerStatsSnapshot(profileId: pid);
    try {
      final prefs = await SharedPreferences.getInstance();
      final String? raw = prefs.getString(_storageKey(pid));
      if (raw != null && raw.trim().isNotEmpty) {
        final dynamic decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          base = ActorCareerStatsSnapshot.fromMap(decoded, pid);
        }
      }
    } catch (_) {}

    final ActorCareerStatsSnapshot synced = syncSnapshotWithMatchHistory(
      base,
      OfflineManager.instance.matchHistoryLog,
    );
    _cacheByProfile[pid] = synced;
    notifyListeners();
    return synced;
  }

  /// Updates rolling lifetime averages across all 5 AI judging pillars after every
  /// finalized verdict, unlocks any milestone rewards, saves locally, and syncs to Supabase.
  Future<List<ActorUnlockableReward>> recordVerdictPillars({
    required double dramaEmotionScore,
    required double facialMicroScore,
    required double vocalCommandScore,
    required double comedicTimingScore,
    required double improvCurveballsScore,
    required double overallScore,
    String? profileIdOverride,
  }) async {
    final String pid = profileIdOverride ?? resolveActiveProfileId();
    final ActorCareerStatsSnapshot current = await loadForProfile(pid);

    final int prevCount = current.totalTakes;
    final int nextCount = prevCount + 1;

    double roll(double oldAvg, double incoming) {
      final double clamped = incoming.clamp(0.0, 100.0).toDouble();
      if (prevCount <= 0) return clamped;
      return (((oldAvg * prevCount) + clamped) / nextCount)
          .clamp(0.0, 100.0)
          .toDouble();
    }

    final double nextDrama = roll(current.dramaEmotionAvg, dramaEmotionScore);
    final double nextFacial = roll(current.facialMicroAvg, facialMicroScore);
    final double nextVocal = roll(current.vocalCommandAvg, vocalCommandScore);
    final double nextComedic =
        roll(current.comedicTimingAvg, comedicTimingScore);
    final double nextImprov =
        roll(current.improvCurveballsAvg, improvCurveballsScore);
    final double nextBest =
        math.max(current.bestOverallScore, overallScore.clamp(0.0, 100.0).toDouble());

    final ActorCareerStatsSnapshot provisional = ActorCareerStatsSnapshot(
      profileId: pid,
      totalTakes: nextCount,
      dramaEmotionAvg: nextDrama,
      facialMicroAvg: nextFacial,
      vocalCommandAvg: nextVocal,
      comedicTimingAvg: nextComedic,
      improvCurveballsAvg: nextImprov,
      bestOverallScore: nextBest,
      equippedStudioTitle: current.equippedStudioTitle,
      equippedAvatarFrameId: current.equippedAvatarFrameId,
      unlockedRewardIds: List<String>.from(current.unlockedRewardIds),
    );

    final ActorCareerRank newRank = provisional.currentRank;
    final Set<String> unlockedSet =
        Set<String>.from(current.unlockedRewardIds);
    final List<ActorUnlockableReward> newlyUnlocked = <ActorUnlockableReward>[];

    for (final ActorUnlockableReward reward in kActorCareerUnlockables) {
      if (newRank.index >= reward.requiredRank.index &&
          !unlockedSet.contains(reward.id)) {
        unlockedSet.add(reward.id);
        newlyUnlocked.add(reward);
      }
    }

    final ActorCareerStatsSnapshot updated = ActorCareerStatsSnapshot(
      profileId: pid,
      totalTakes: nextCount,
      dramaEmotionAvg: nextDrama,
      facialMicroAvg: nextFacial,
      vocalCommandAvg: nextVocal,
      comedicTimingAvg: nextComedic,
      improvCurveballsAvg: nextImprov,
      bestOverallScore: nextBest,
      equippedStudioTitle: current.equippedStudioTitle,
      equippedAvatarFrameId: current.equippedAvatarFrameId,
      unlockedRewardIds: unlockedSet.toList(),
    );

    _cacheByProfile[pid] = updated;
    await _persistSnapshot(updated);
    notifyListeners();
    return newlyUnlocked;
  }

  Future<void> equipUnlockable(ActorUnlockableReward reward) async {
    final String pid = resolveActiveProfileId();
    final ActorCareerStatsSnapshot current = await loadForProfile(pid);
    if (!current.unlockedRewardIds.contains(reward.id) &&
        current.currentRank.index < reward.requiredRank.index) {
      return;
    }

    final ActorCareerStatsSnapshot updated = ActorCareerStatsSnapshot(
      profileId: pid,
      totalTakes: current.totalTakes,
      dramaEmotionAvg: current.dramaEmotionAvg,
      facialMicroAvg: current.facialMicroAvg,
      vocalCommandAvg: current.vocalCommandAvg,
      comedicTimingAvg: current.comedicTimingAvg,
      improvCurveballsAvg: current.improvCurveballsAvg,
      bestOverallScore: current.bestOverallScore,
      equippedStudioTitle: reward.kind == ActorUnlockableKind.studioTitle
          ? reward.title.replaceFirst('Studio Title: ', '').replaceAll('"', '')
          : current.equippedStudioTitle,
      equippedAvatarFrameId: reward.kind == ActorUnlockableKind.avatarFrame
          ? reward.id
          : current.equippedAvatarFrameId,
      unlockedRewardIds: current.unlockedRewardIds,
    );

    _cacheByProfile[pid] = updated;
    await _persistSnapshot(updated);
    notifyListeners();
  }

  Future<void> _persistSnapshot(ActorCareerStatsSnapshot snap) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_storageKey(snap.profileId), jsonEncode(snap.toMap()));
    } catch (_) {}

    final client = supabaseOrNull;
    if (client != null && client.auth.currentUser != null) {
      try {
        final profile = AuthService.instance.currentProfile;
        await client.from('actor_career_stats').upsert(
          <String, dynamic>{
            'profile_id': client.auth.currentUser!.id,
            'stage_handle':
                profile?.username ?? profile?.displayName ?? 'StudioActor',
            'avatar_id': profile?.avatarId ?? 'method_marcus',
            'total_takes': snap.totalTakes,
            'drama_emotion_avg': snap.dramaEmotionAvg,
            'facial_micro_avg': snap.facialMicroAvg,
            'vocal_command_avg': snap.vocalCommandAvg,
            'comedic_timing_avg': snap.comedicTimingAvg,
            'improv_curveballs_avg': snap.improvCurveballsAvg,
            'career_rank_title': snap.currentRank.displayName,
            'unlocked_rewards': snap.unlockedRewardIds,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          },
          onConflict: 'profile_id',
        );
      } catch (_) {}
    }
  }
}

/// Interactive 24K Gold & Cyan 5-Axis Skill Radar Chart + Career Rank Ladder +
/// Automatic Local Unlockables Shelf embedded in the Dressing Room & Career Hub.
class ActorSkillRadarWidget extends StatefulWidget {
  final String? profileId;

  const ActorSkillRadarWidget({
    super.key,
    this.profileId,
  });

  @override
  State<ActorSkillRadarWidget> createState() => _ActorSkillRadarWidgetState();
}

class _ActorSkillRadarWidgetState extends State<ActorSkillRadarWidget>
    with SingleTickerProviderStateMixin {
  late final AnimationController _sweepController;
  ActorCareerStatsSnapshot? _snapshot;

  static const List<String> _kPillarLabels = <String>[
    'DRAMA &\nEMOTION',
    'FACIAL\nMICRO',
    'VOCAL\nCOMMAND',
    'COMEDIC\nTIMING',
    'IMPROV &\nCURVEBALLS',
  ];

  @override
  void initState() {
    super.initState();
    _sweepController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 5200),
    )..repeat();
    ActorCareerStatsService.instance.addListener(_onStatsChanged);
    OfflineManager.instance.addListener(_onOfflineHistoryChanged);
    _hydrate();
  }

  Future<void> _hydrate() async {
    final snap = await ActorCareerStatsService.instance.loadForProfile(
      widget.profileId,
    );
    if (!mounted) return;
    setState(() => _snapshot = snap);
  }

  void _onStatsChanged() {
    if (!mounted) return;
    final snap = ActorCareerStatsService.instance.peekForProfile(
      widget.profileId,
    );
    if (snap != null) {
      setState(() => _snapshot = snap);
    }
  }

  void _onOfflineHistoryChanged() {
    if (!mounted) return;
    final ActorCareerStatsSnapshot current = _snapshot ??
        ActorCareerStatsSnapshot(
          profileId: widget.profileId ??
              ActorCareerStatsService.instance.resolveActiveProfileId(),
        );
    final ActorCareerStatsSnapshot synced =
        ActorCareerStatsService.syncSnapshotWithMatchHistory(
      current,
      OfflineManager.instance.matchHistoryLog,
    );
    setState(() => _snapshot = synced);
  }

  @override
  void dispose() {
    ActorCareerStatsService.instance.removeListener(_onStatsChanged);
    OfflineManager.instance.removeListener(_onOfflineHistoryChanged);
    _sweepController.dispose();
    super.dispose();
  }

  void _auditionBonusScript(ScenePrompt prompt) {
    HapticFeedback.heavyImpact();
    unawaited(SoundstageAudioController.instance.playClickSfx());
    final String roomCode = LobbyRealtimeManager.generateSixDigitCode();
    final profile = AuthService.instance.currentProfile;
    final String actorHandle =
        profile?.username.trim().isNotEmpty == true
            ? profile!.username.trim()
            : 'Studio Actor';
    final String actorId = ActorCareerStatsService.instance.resolveActiveProfileId();
    final LobbySession session = LobbySession(
      id: 'career_bonus_${prompt.id}',
      roomCode: roomCode,
      hostId: actorId,
      selectedCategory: prompt.category,
      status: 'performing',
      activeActorId: actorId,
      activeScene: prompt,
      livekitRoomName: 'act_like_it_bonus_$roomCode',
    );
    unawaited(
      BespokeTransitionEngine.navigate<void>(
        context: context,
        type: BespokeTransitionType.soundstageApertureEntry,
        destination: LiveKitSoundstageScreen(
          lobbySession: session,
          localUserId: actorId,
          localDisplayName: actorHandle,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ActorCareerStatsSnapshot snap = _snapshot ??
        ActorCareerStatsSnapshot(
          profileId: widget.profileId ??
              ActorCareerStatsService.instance.resolveActiveProfileId(),
        );
    final ActorCareerRank rank = snap.currentRank;
    final ActorCareerRank? nextRank = rank.nextRank;
    final List<double> values = snap.radarValues;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[Color(0xFF13192B), Color(0xFF07090E)],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: const Color(0xFFFFD700).withValues(alpha: 0.85),
          width: 2.2,
        ),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0xFF05070B),
            offset: Offset(5, 5),
            blurRadius: 0,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // Header
          Row(
            children: <Widget>[
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: const Color(0x260CB6D4),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFF0CB6D4), width: 1.5),
                ),
                child: const Icon(
                  Icons.radar_rounded,
                  color: Color(0xFFFFD700),
                  size: 22,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    const Text(
                      '5-PILLAR ACADEMY SKILL RADAR',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 9.8,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.0,
                        color: Color(0xFF0CB6D4),
                      ),
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        '${rank.displayName.toUpperCase()} · ${snap.totalTakes} TAKE${snap.totalTakes == 1 ? '' : 'S'}',
                        style: GoogleFonts.bebasNeue(
                          fontSize: 23,
                          letterSpacing: 1.4,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: rank.badgeColor.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: rank.badgeColor, width: 1.4),
                ),
                child: Text(
                  'AVG ${snap.overallFivePillarAverage.toStringAsFixed(1)}',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 10.5,
                    fontWeight: FontWeight.w900,
                    color: rank.badgeColor,
                  ),
                ),
              ),
            ],
          ),
          if (snap.equippedStudioTitle != null &&
              snap.equippedStudioTitle!.trim().isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: const Color(0x1FFFD700),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0x66FFD700)),
              ),
              child: Text(
                'EQUIPPED MARQUEE TITLE: "${snap.equippedStudioTitle}"',
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 9.8,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFFFFD700),
                ),
              ),
            ),
          ],
          const SizedBox(height: 14),

          // Silky 60fps 24K Gold & Cyan 5-Axis Radar CustomPainter
          SizedBox(
            height: 256,
            child: AnimatedBuilder(
              animation: _sweepController,
              builder: (BuildContext context, _) {
                return RepaintBoundary(
                  child: CustomPaint(
                    painter: _GoldCyanRadarChartPainter(
                      values: values,
                      labels: _kPillarLabels,
                      sweepPhase: _sweepController.value,
                    ),
                    child: const SizedBox.expand(),
                  ),
                );
              },
            ),
          ),

          const SizedBox(height: 12),

          // Compact 5-Pillar Numeric Readout Row
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: List<Widget>.generate(5, (int idx) {
              final String shortName = _kPillarLabels[idx].replaceAll('\n', ' ');
              final double score = values[idx];
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                decoration: BoxDecoration(
                  color: const Color(0xFF0A0F1A),
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(
                    color: score >= 85
                        ? const Color(0xFFFFD700)
                        : const Color(0xFF334155),
                  ),
                ),
                child: Text(
                  '$shortName: ${score.toStringAsFixed(0)}',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 9.2,
                    fontWeight: FontWeight.w900,
                    color: score >= 85
                        ? const Color(0xFFFFD700)
                        : const Color(0xFFE2E8F0),
                  ),
                ),
              );
            }),
          ),

          const SizedBox(height: 14),

          // Career Rank Ladder Progress
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF080B13),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFF1E293B)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    const Text(
                      'CAREER RANK LADDER',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 9.8,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFFF5DEB3),
                      ),
                    ),
                    const Spacer(),
                    Text(
                      nextRank != null
                          ? 'NEXT: ${nextRank.displayName.toUpperCase()} (${nextRank.minTakesRequired} takes · ${nextRank.minAverageRequired.toStringAsFixed(0)}+ avg)'
                          : 'MAX RANK ACHIEVED 🏆',
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 9.2,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF0CB6D4),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: LinearProgressIndicator(
                    value: snap.progressToNextRank,
                    minHeight: 8,
                    backgroundColor: const Color(0xFF1E293B),
                    valueColor: const AlwaysStoppedAnimation<Color>(
                      Color(0xFFFFD700),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: ActorCareerRank.values.map((ActorCareerRank tier) {
                    final bool reached = rank.index >= tier.index;
                    return Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          tier.displayName,
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 8.6,
                            fontWeight:
                                reached ? FontWeight.w900 : FontWeight.w600,
                            color: reached
                                ? tier.badgeColor
                                : const Color(0xFF475569),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),

          const SizedBox(height: 14),

          // Automatic Career Milestone Unlockables Shelf
          const Text(
            'RANK MILESTONE UNLOCKABLES (AUTOMATIC · \$0 FREE)',
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: 10,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.9,
              color: Color(0xFFFFD700),
            ),
          ),
          const SizedBox(height: 8),
          ...kActorCareerUnlockables.map((ActorUnlockableReward reward) {
            final bool unlocked =
                rank.index >= reward.requiredRank.index ||
                    snap.unlockedRewardIds.contains(reward.id);
            final bool isEquipped =
                (reward.kind == ActorUnlockableKind.avatarFrame &&
                        snap.equippedAvatarFrameId == reward.id) ||
                    (reward.kind == ActorUnlockableKind.studioTitle &&
                        snap.equippedStudioTitle ==
                            reward.title
                                .replaceFirst('Studio Title: ', '')
                                .replaceAll('"', ''));
            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: unlocked
                    ? const Color(0xFF101726)
                    : const Color(0xFF0A0D15),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: unlocked
                      ? reward.accentColor.withValues(alpha: 0.8)
                      : const Color(0xFF1E293B),
                  width: unlocked ? 1.5 : 1.0,
                ),
              ),
              child: Row(
                children: <Widget>[
                  Icon(
                    unlocked
                        ? (reward.kind == ActorUnlockableKind.bonusParodyScript
                            ? Icons.movie_filter_rounded
                            : (reward.kind == ActorUnlockableKind.avatarFrame
                                ? Icons.auto_awesome_rounded
                                : Icons.workspace_premium_rounded))
                        : Icons.lock_outline_rounded,
                    color: unlocked
                        ? reward.accentColor
                        : const Color(0xFF475569),
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          reward.title,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w900,
                            color: unlocked
                                ? Colors.white
                                : const Color(0xFF64748B),
                          ),
                        ),
                        Text(
                          unlocked
                              ? reward.subtitle
                              : 'Unlocks at ${reward.requiredRank.displayName} (${reward.requiredRank.minTakesRequired} takes · ${reward.requiredRank.minAverageRequired.toStringAsFixed(0)}+ avg)',
                          style: const TextStyle(
                            fontSize: 10.5,
                            color: Color(0xFF94A3B8),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (unlocked && reward.bonusScene != null)
                    SizedBox(
                      height: 36,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: reward.accentColor,
                          foregroundColor: const Color(0xFF07090E),
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(9),
                          ),
                        ),
                        onPressed: () =>
                            _auditionBonusScript(reward.bonusScene!),
                        child: const Text(
                          'PLAY',
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 10,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    )
                  else if (unlocked)
                    SizedBox(
                      height: 36,
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: isEquipped
                              ? const Color(0xFF10B981)
                              : reward.accentColor,
                          side: BorderSide(
                            color: isEquipped
                                ? const Color(0xFF10B981)
                                : reward.accentColor,
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(9),
                          ),
                        ),
                        onPressed: isEquipped
                            ? null
                            : () {
                                HapticFeedback.selectionClick();
                                unawaited(
                                  ActorCareerStatsService.instance
                                      .equipUnlockable(reward),
                                );
                              },
                        child: Text(
                          isEquipped ? 'ACTIVE' : 'EQUIP',
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 10,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    )
                  else
                    const Text(
                      'LOCKED',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 9.2,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFF475569),
                      ),
                    ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}

/// 60fps 24K Gold & Cyan 5-Axis Skill Radar Chart painter with animated glow sweep.
class _GoldCyanRadarChartPainter extends CustomPainter {
  final List<double> values;
  final List<String> labels;
  final double sweepPhase;

  const _GoldCyanRadarChartPainter({
    required this.values,
    required this.labels,
    required this.sweepPhase,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final Offset center = Offset(size.width / 2, size.height / 2 + 4);
    final double radius = math.min(size.width, size.height) * 0.34;
    const int sides = 5;
    const double startAngle = -math.pi / 2;

    Offset pointFor(int axis, double normalized) {
      final double angle = startAngle + (2 * math.pi * axis / sides);
      return Offset(
        center.dx + math.cos(angle) * radius * normalized,
        center.dy + math.sin(angle) * radius * normalized,
      );
    }

    // 1. Background Concentric Pentagon Rings (20..100)
    final Paint ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1;

    for (int ring = 1; ring <= 5; ring++) {
      final double frac = ring / 5.0;
      ringPaint.color = ring == 5
          ? const Color(0x88FFD700)
          : const Color(0x3394A3B8);
      final Path path = Path();
      for (int i = 0; i < sides; i++) {
        final Offset pt = pointFor(i, frac);
        if (i == 0) {
          path.moveTo(pt.dx, pt.dy);
        } else {
          path.lineTo(pt.dx, pt.dy);
        }
      }
      path.close();
      canvas.drawPath(path, ringPaint);
    }

    // 2. Spokes
    final Paint spokePaint = Paint()
      ..color = const Color(0x330CB6D4)
      ..strokeWidth = 1.0;
    for (int i = 0; i < sides; i++) {
      canvas.drawLine(center, pointFor(i, 1.0), spokePaint);
    }

    // 3. Animated Radar Glow Sweep Sector
    final double sweepAngle = startAngle + (sweepPhase * 2 * math.pi);
    final Rect sweepRect = Rect.fromCircle(center: center, radius: radius);
    final Paint sweepPaint = Paint()
      ..shader = SweepGradient(
        startAngle: 0.0,
        endAngle: math.pi * 0.65,
        colors: const <Color>[
          Color(0x000CB6D4),
          Color(0x380CB6D4),
          Color(0x52FFD700),
        ],
        transform: GradientRotation(sweepAngle),
      ).createShader(sweepRect);
    canvas.drawCircle(center, radius, sweepPaint);

    // 4. Actor 5-Pillar Skill Polygon (minimum 0.14 visual core when unplayed)
    final Path dataPath = Path();
    final List<Offset> vertices = <Offset>[];
    for (int i = 0; i < sides; i++) {
      final double raw = i < values.length ? values[i] : 0.0;
      final double norm =
          raw <= 0.0 ? 0.14 : (raw / 100.0).clamp(0.14, 1.0).toDouble();
      final Offset pt = pointFor(i, norm);
      vertices.add(pt);
      if (i == 0) {
        dataPath.moveTo(pt.dx, pt.dy);
      } else {
        dataPath.lineTo(pt.dx, pt.dy);
      }
    }
    dataPath.close();

    final Paint fillPaint = Paint()
      ..style = PaintingStyle.fill
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: <Color>[Color(0x78FFD700), Color(0x550CB6D4)],
      ).createShader(sweepRect);
    canvas.drawPath(dataPath, fillPaint);

    final Paint strokePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..color = const Color(0xFFFFD700);
    canvas.drawPath(dataPath, strokePaint);

    // 5. Glowing Vertices
    final Paint dotOuter = Paint()..color = const Color(0xFF0CB6D4);
    final Paint dotInner = Paint()..color = const Color(0xFFFFD700);
    for (final Offset v in vertices) {
      canvas.drawCircle(v, 5.2, dotOuter);
      canvas.drawCircle(v, 2.8, dotInner);
    }

    // 6. Axis Labels + Numeric Scores
    for (int i = 0; i < sides; i++) {
      final Offset labelAnchor = pointFor(i, 1.28);
      final double score = i < values.length ? values[i] : 0.0;
      final TextPainter tp = TextPainter(
        text: TextSpan(
          text: '${labels[i]}\n${score.toStringAsFixed(0)}',
          style: const TextStyle(
            fontFamily: 'monospace',
            fontSize: 9.0,
            fontWeight: FontWeight.w900,
            color: Color(0xFFF5DEB3),
            height: 1.15,
          ),
        ),
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: 88);
      tp.paint(
        canvas,
        Offset(
          labelAnchor.dx - tp.width / 2,
          labelAnchor.dy - tp.height / 2,
        ),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _GoldCyanRadarChartPainter oldDelegate) {
    return oldDelegate.sweepPhase != sweepPhase ||
        oldDelegate.values != values;
  }
}
