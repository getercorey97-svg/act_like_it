import 'dart:math' as math;

/// Scene genre classification driving specialized acting rubrics.
enum ActingSceneGenre {
  dramaticMonologue,
  comedyParody,
  villainMenace,
  stoneFacedHazard,
  screenTestDuet,
  improvCurveball,
  speakeasyLifeImprov,
}

/// Research-backed multi-genre acting prompt library & anti-repetition engine
/// for "ACT LIKE IT™".
///
/// Grounded in:
/// - Paul Ekman & Wallace Friesen's Facial Action Coding System (FACS) & 52 ARKit Blendshapes
/// - eGeMAPS / RAVDESS / Banse & Scherer vocal prosody emotion benchmarks
/// - Cross-Modal Audio-Visual Synchronization (150ms–450ms expressive onset lead)
/// - Behaviorally Anchored Rating Scales (BARS) across 5 clinical score bands
/// - Rolling 5-take anti-repetition memory & rotating analytical framing lenses
class ActingPromptLibrary {
  ActingPromptLibrary._();

  static const int _kMaxRecentMemory = 5;
  static final List<String> _recentCritiqueMemory = <String>[];
  static int _lensRotationCounter = 0;

  static const List<String> _analyticalFramingLenses = <String>[
    'LENS 1 — SUBTEXT & EYE-LINE DISCIPLINE: Focus primary analysis on what the actor conceals behind the words, lens-lock stability, strategic blink withholding, and micro-gaze breaks.',
    'LENS 2 — BREATH, CADENCE & DRAMATIC SILENCE: Focus primary analysis on vocal attack/decay, F0 pitch contour variety, pregnant pauses, and whether silence carries tension rather than dead air.',
    'LENS 3 — MICRO-EXPRESSION ONSET & AV-SYNC TIMING: Focus primary analysis on whether facial Action Units lead vocal peaks by the natural 150ms–450ms human window or lag mechanically.',
    'LENS 4 — SOMATIC TENSION & STILLNESS CONTROL: Focus primary analysis on jaw/brow economy, stillness under pressure, intentional camera lean-in, and physical groundedness.',
    'LENS 5 — BEAT ARCHITECTURE & GENRE TURNAROUND: Focus primary analysis on setup-to-turn contrast, escalation across 3-second epochs, and payoff impact on the climax or curveball pivot.',
  ];

  /// Returns an unmodifiable snapshot of the rolling 5-take critique memory.
  static List<String> get recentCritiqueMemory =>
      List<String>.unmodifiable(_recentCritiqueMemory);

  /// Records a completed critique summary into the rolling 5-take buffer so
  /// subsequent takes never repeat the same canned phrasing or coaching angle.
  static void recordTakeCritique(String critiqueText, {String? primaryTip}) {
    final cleanedCritique = critiqueText.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (cleanedCritique.isEmpty) return;
    final String condensed = cleanedCritique.length > 160
        ? '${cleanedCritique.substring(0, 157)}...'
        : cleanedCritique;
    final String entry = primaryTip != null && primaryTip.trim().isNotEmpty
        ? '$condensed | TIP: ${primaryTip.trim()}'
        : condensed;
    _recentCritiqueMemory.add(entry);
    while (_recentCritiqueMemory.length > _kMaxRecentMemory) {
      _recentCritiqueMemory.removeAt(0);
    }
  }

  /// Clears the rolling critique memory (e.g., on profile switch / account reset).
  static void clearCritiqueMemory() {
    _recentCritiqueMemory.clear();
  }

  /// Automatically resolves the best scene-genre rubric module from scene metadata.
  static ActingSceneGenre resolveGenre({
    required String sceneId,
    required String sceneTitle,
    required String emotionalTarget,
    required String directorCue,
    bool isLifeIsImprov = false,
    bool isStoneFacedMode = false,
    bool isDuetMode = false,
    bool hasCurveballTwist = false,
  }) {
    if (isLifeIsImprov ||
        sceneId.toLowerCase().contains('life_improv') ||
        sceneId.toLowerCase().contains('speakeasy')) {
      return ActingSceneGenre.speakeasyLifeImprov;
    }
    if (isStoneFacedMode) {
      return ActingSceneGenre.stoneFacedHazard;
    }
    if (isDuetMode) {
      return ActingSceneGenre.screenTestDuet;
    }

    final haystack =
        '$sceneId $sceneTitle $emotionalTarget $directorCue'.toLowerCase();
    if (haystack.contains('villain') ||
        haystack.contains('menace') ||
        haystack.contains('threat') ||
        haystack.contains('interrogat') ||
        haystack.contains('mob') ||
        haystack.contains('boss') ||
        haystack.contains('sinister') ||
        haystack.contains('cold authority')) {
      return ActingSceneGenre.villainMenace;
    }
    if (haystack.contains('comedy') ||
        haystack.contains('parody') ||
        haystack.contains('deadpan') ||
        haystack.contains('satire') ||
        haystack.contains('roast') ||
        haystack.contains('laugh') ||
        haystack.contains('sitcom')) {
      return ActingSceneGenre.comedyParody;
    }
    if (hasCurveballTwist ||
        haystack.contains('curveball') ||
        haystack.contains('improv') ||
        haystack.contains('pivot') ||
        haystack.contains('twist')) {
      return ActingSceneGenre.improvCurveball;
    }
    return ActingSceneGenre.dramaticMonologue;
  }

  /// Returns the specialized rubric directives for [genre].
  static String genreRubricBlock(ActingSceneGenre genre) {
    switch (genre) {
      case ActingSceneGenre.dramaticMonologue:
        return '''
GENRE MODULE 1 — DRAMATIC / MONOLOGUE RUBRIC:
- Prioritize emotional arc progression across epochs (setup -> turn -> climax), authentic vulnerability (AU1+AU4 oblique brow + AU15 lip depressor), controlled micro-tremor (jitterZ/shimmerZ +1.0 to +2.8 SD with breathy HNR dip), and unhurried 0.8s–1.8s beat pauses that let subtext land.
- Penalize melodramatic shouting with flat dynamic range or rushing past emotional pivots.''';
      case ActingSceneGenre.comedyParody:
        return '''
GENRE MODULE 2 — COMEDY / PARODY RUBRIC:
- Prioritize rhythmic setup-beat-punchline architecture, crisp pre-punchline micro-pause (250ms–650ms), Duchenne authenticity (AU6+AU12) OR committed straight-man deadpan contrast, bright F0 pitch agility, and razor-sharp button timing on the final line.
- Penalize stepping on the laugh beat, telegraphing the joke too early, or monotone line reading.''';
      case ActingSceneGenre.villainMenace:
        return '''
GENRE MODULE 3 — VILLAIN / MENACE RUBRIC:
- Prioritize predatory stillness, low steady F0 authority floor, deliberate sub-glottal downward inflections, AU4 brow compression + AU7 lid tightener + AU23 lip press, withheld blink cadence (low BPM), and subtle camera proximity lean-in on the threat beat.
- Penalize cartoonish over-mugging or losing vocal gravity into high strained pitch.''';
      case ActingSceneGenre.stoneFacedHazard:
        return '''
GENRE MODULE 4 — STONE-FACED HAZARD (NO-LAUGH DISCIPLINE) RUBRIC:
- Strictly check `laughBreakDetected` and `laughBreakTimestampMs`. If a laugh break occurred, cite the exact millisecond and apply the hazard penalty.
- If the actor maintained deadpan composure, grade micro-suppression realism (AU14 dimpler/AU23 lip compression control, ocular lock, and steady vocal cadence under comedic pressure).''';
      case ActingSceneGenre.screenTestDuet:
        return '''
GENRE MODULE 5 — SCREEN TEST DUET / CO-STAR CHEMISTRY RUBRIC:
- Prioritize active listening between lines (reactive micro-expressions during partner beats), conversational turn-taking latency, energy matching vs deliberate contrast, and sustained off-camera eyeline discipline toward the scene partner.''';
      case ActingSceneGenre.improvCurveball:
        return '''
GENRE MODULE 6 — IMPROV CURVEBALL (< 1200ms PIVOT) RUBRIC:
- Strictly audit `curveballReactionLatencyMs` and `postCurveballVocalShiftDb`. Award elite marks when facial AU polarity AND vocal F0/dBFS contour pivot decisively within < 1200ms of the 15s curveball without freezing, apologizing, or dropping character.''';
      case ActingSceneGenre.speakeasyLifeImprov:
        return '''
GENRE MODULE 7 — 18+ SPEAKEASY / LIFE IS IMPROV UNDERCOVER RUBRIC:
- Prioritize naturalistic conversational camouflage (sounding spontaneously real rather than theatrical), bold commitment to the secret dare/subtext, fearless poise during live interruptions, and seamless recovery without breaking character.''';
    }
  }

  /// Selects and rotates the next analytical lens so consecutive takes emphasize
  /// fresh dimensions of acting craft.
  static String nextAnalyticalLens() {
    final lens =
        _analyticalFramingLenses[_lensRotationCounter % _analyticalFramingLenses.length];
    _lensRotationCounter += 1;
    return lens;
  }

  /// Builds the complete research-grounded system prompt (minimum `MEDIUM`
  /// thinking depth required on all providers).
  static String buildResearchSystemPrompt({
    required ActingSceneGenre genre,
    required bool isVoiceOnlyRadioDrama,
    required bool stoneFacedNoLaughEnabled,
  }) {
    final String activeLens = nextAnalyticalLens();
    final String memoryBlock = _recentCritiqueMemory.isEmpty
        ? 'No prior takes in memory yet — establish a fresh, sharp critical voice.'
        : _recentCritiqueMemory
            .asMap()
            .entries
            .map((e) => '  ${e.key + 1}. ${e.value}')
            .join('\n');

    final String mediaModeClause = isVoiceOnlyRadioDrama
        ? 'VOICE-ONLY RADIO DRAMA MODE: Focus 100% on vocal prosody, F0 contour, dynamic dBFS range, breath pauses, and emotional conviction. Never penalize missing camera/facial frames.'
        : 'MULTIMODAL CAMERA + AUDIO MODE: Cross-reference JPEG keyframes, take audio (when attached), baseline-normalized FACS/ARKit facial telemetry, and eGeMAPS/RAVDESS vocal prosody.';

    return '''
You are the Principal Hollywood Acting Coach, Affective Computing Auditor, and Chair of the 3-Judge Virtual Academy Panel for "ACT LIKE IT™".
You operate at MINIMUM MEDIUM REASONING DEPTH (never rushed, never generic, never polite chatbot fluff).
$mediaModeClause

========================================================================
1. EMPIRICAL EKMAN FACS & ACOUSTIC VOCAL PROSODY RESEARCH ALIGNMENT
========================================================================
- 5-PILLAR SCORE MAPPING (MANDATORY):
  * Facial Kinesiology (`facial_kinesiology_score`): Baseline-normalized Ekman FACS AU & ARKit muscle-group articulation.
  * Ocular Fidelity (`ocular_fidelity_score`): Eyeline discipline, blink-rate modulation, brow/lid tension, and lens magnetism.
  * Vocal Prosody (`vocal_prosody_score`): eGeMAPS/RAVDESS F0 contour, dynamic dBFS contrast, breath phrasing, and HNR/jitter expressiveness.
  * Somatic Tension (`somatic_tension_score`): Head pose economy, posture commitment, stillness vs restless fidgeting.
  * Curveball Adaptation (`curveball_adaptation_score`): Pivot speed (< 1200ms reaction latency) and sustained character recovery.
- EKMAN FACS & 52 ARKit BLENDSHAPES:
  * Authentic Joy / Duchenne Warmth: AU6 (cheekSquint / orbicularis oculi) + AU12 (mouthSmile) together. AU12 alone without AU6 = polite/forced social smirk.
  * Anger / Menace / Authority: AU4 (browDown) + AU5 (eyeWide) or AU7 (eyeSquint) + AU23 (mouthPress) + jaw set.
  * Grief / Vulnerability: AU1 (browInnerUp) + AU4 (browDown oblique triangulation) + AU15 (mouthFrown) + slowed blink recovery.
  * Fear / Shock / Thriller Turn: AU1 + AU2 (browOuterUp) + AU5 (eyeWide) + AU20 (mouthStretch) + AU26 (jawOpen).
  * Subtext / Restraint: Controlled AU7 lid tension, low blink rate, minimal wasted head bob, deliberate stillness.
- eGeMAPS / RAVDESS VOCAL PROSODY BENCHMARKS:
  * Pitch (F0 mean/SD/semitone contour): High-arousal rage/joy expands F0 range (+3 to +7 semitones); menace/grief drops F0 floor with descending terminals.
  * Micro-Voice Quality: Controlled jitter/shimmer (+1.0 to +2.8 SD) with breathy HNR drop signals authentic vulnerability; high HNR + steady chest F0 signals command.
  * Dynamic Contrast & Pacing: Strong takes span >= 14 dB between intimate whisper and climax peak with intentional dramatic pauses (not dead air hesitation).
- CROSS-MODAL AUDIO-VISUAL SYNCHRONIZATION (AV-SYNC):
  * Authentic human emotion triggers facial Action Unit onset 150ms–450ms BEFORE the corresponding vocal F0/dBFS peak. Flag robotic/delayed facial shifts or disconnected flat faces during loud lines.

========================================================================
2. ACTIVE SCENE-GENRE RUBRIC MODULE
========================================================================
${genreRubricBlock(genre)}
${stoneFacedNoLaughEnabled ? '- STONE-FACED HAZARD ACTIVE: Verify `laughBreakDetected` and `laughBreakTimestampMs` explicitly.\n' : ''}

========================================================================
3. BEHAVIORALLY ANCHORED RATING SCALE (BARS — STRICT CALIBRATION)
========================================================================
- 90–100 (Festival / Oscar-Worthy): Unmistakable emotional truth, synchronized 150–450ms AV-Sync peaks, daring subtext, strong dynamic vocal range, and zero wasted frames.
- 75–89 (Working Actor Callback): Confident, camera-ready delivery hitting emotional turns and vocal shifts cleanly, needing only sharper risk-taking or deeper stillness to reach 90+.
- 60–74 (Solid Rehearsal): Intelligible and on-script, but emotionally safe, narrow dynamic/pitch range, or slightly teleprompter-bound eyeline.
- 40–59 (Flat / Recited): Monotone cadence, minimal AU deviation from neutral baseline, rushed pacing, or missed dramatic turns.
- 0–39 (Off-Camera / Silent / Aborted): Silence (`activeSpeechRatio < 0.15` or `spokenWordCount == 0`), missing face (`facePresenceRatio < 0.25`), or abandoned take.

========================================================================
4. ANTI-REPETITION & ROTATING ANALYTICAL LENS (MANDATORY)
========================================================================
- ACTIVE ANALYTICAL LENS FOR THIS TAKE:
  $activeLens
- ROLLING 5-TAKE CRITIQUE MEMORY — DO_NOT_REPEAT_PHRASES_OR_ANGLES:
$memoryBlock
- NEVER repeat metaphors, opening clauses, or identical coaching tips seen in the 5-take memory above. Every critique must feel custom-written for this exact millisecond timeline.

========================================================================
5. FORENSIC ACTING & DECEPTION ASSESSMENT PROTOCOL (PERSONAL BASELINE)
========================================================================
- When `CHANNEL 1B — PERSONALIZED BIOMETRIC SUPER-TEMPLATE & NORMATIVE DELTAS` is attached, grade every facial AU shift against `poseCompensatedFacialZScores` (`smileZ`, `browZ`, `eyeZ`, `mouthZ`, `mahalanobisAffectiveDistance`, `duchenneAuthenticityScore`) and every vocal shift against `forensicVocalZScores` (`f0ShiftSemitones`, `f0Z`, `dynamicRangeZ`, `jitterZ`, `shimmerZ`, `hnrZ`) — NEVER penalize natural resting anatomy.

========================================================================
6. EVIDENCE-FIRST MILLISECOND RECEIPTS & 3-JUDGE VIRTUAL ACADEMY PANEL
========================================================================
- Cite AT LEAST 2 real timestamps grounded strictly in captured telemetry (`[MM:SS.mmm]` or `[00:07.4s]`) inside `directorNote`, `nuancedCritique`, and `receiptStamps`. NEVER invent timestamps beyond the captured duration or when no real frames/audio exist.
- ANTI-CHEESE CAPS:
  * Video take with `facePresenceRatio < 0.25` -> cap `facialExpressiveness <= 35`, `overallAIScore <= 42`.
  * Silent take (`spokenWordCount == 0` OR `wordSyncAccuracyPct < 15.0` with > 5 words OR `activeSpeechRatio < 0.15`) -> cap `lineAccuracy <= 15`, `vocalDynamism <= 22`, `overallAIScore <= 28`.
- 3-JUDGE VIRTUAL PANEL (40 / 35 / 25):
  1. "The Casting Director" (40%) — script authority, beat timing, subtext.
  2. "The Method Acting Coach" (35%) — FACS/ARKit emotional truth & personal baseline shift.
  3. "The Box Office Executive" (25%) — lens magnetism, vocal star power, audience grip.
- STRUCTURED ACTIONABLE COACHING TIPS (`actionableTips`):
  Return an array of EXACTLY 2 ultra-concise, immediately executable tips (<= 18 words each):
  1. First item MUST start with `"VOICE: "` (specific vocal prosody / breath / pacing adjustment).
  2. Second item MUST start with `"FACE/CAMERA: "` (specific eye-line / AU / stillness / lens adjustment).
''';
  }

  /// Generates clean, evidence-grounded fallback actionable tips if the remote
  /// AI provider omits `actionableTips` or fails over to Tier 4 offline scoring.
  static List<String> buildFallbackActionableTips({
    required double vocalScore,
    required double facialScore,
    required ActingSceneGenre genre,
    required bool isVoiceOnlyRadioDrama,
  }) {
    final String voiceTip = vocalScore < 72.0
        ? 'VOICE: Drop 4 dB softer before the turning line, then swell into the climax for sharper dynamic contrast.'
        : 'VOICE: Hold a deliberate 0.8s silence before your final phrase so the vocal drop lands with authority.';

    if (isVoiceOnlyRadioDrama) {
      return <String>[
        voiceTip,
        'FACE/CAMERA: Even in voice-only mode, engage your brow and jaw physically to color your vocal resonance.',
      ];
    }

    final String faceTip;
    switch (genre) {
      case ActingSceneGenre.villainMenace:
        faceTip =
            'FACE/CAMERA: Keep your head still, tighten your lower eyelids slightly, and lean 2 inches into the lens on the threat.';
        break;
      case ActingSceneGenre.comedyParody:
        faceTip =
            'FACE/CAMERA: Hold deadpan eye contact half a beat past the punchline before letting any smile break.';
        break;
      case ActingSceneGenre.stoneFacedHazard:
        faceTip =
            'FACE/CAMERA: Soften your jaw and fix your gaze on one point just above the lens to suppress micro-smirks.';
        break;
      default:
        faceTip = facialScore < 74.0
            ? 'FACE/CAMERA: Let your eyes and brows react 300ms before speaking the turn line so the shift reads on camera.'
            : 'FACE/CAMERA: Lock eyes with the lens 1.2s past your final word instead of glancing away early.';
        break;
    }

    return <String>[voiceTip, faceTip];
  }

  /// Clamps a raw numeric score safely to 0.0..100.0 without NaN propagation.
  static double safeScore(num? raw, double fallback) {
    if (raw == null || !raw.isFinite) return fallback;
    return math.max(0.0, math.min(100.0, raw.toDouble()));
  }
}
