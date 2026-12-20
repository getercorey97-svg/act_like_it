import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../ui/boondocks_character_rig.dart';

/// Per-cast telemetry snapshot used to calculate authentic End-of-Match
/// 24K Gold Academy Award Superlatives & Duet Co-Star Chemistry %.
class CastMemberTelemetrySnapshot {
  final String profileId;
  final String stageHandle;
  final String avatarId;
  final double compositeScore;
  final double deadpanControlScore;
  final double twistCurveballScore;
  final double vocalCommandScore;
  final double? turnCadenceGapSeconds;

  const CastMemberTelemetrySnapshot({
    required this.profileId,
    required this.stageHandle,
    required this.avatarId,
    required this.compositeScore,
    required this.deadpanControlScore,
    required this.twistCurveballScore,
    required this.vocalCommandScore,
    this.turnCadenceGapSeconds,
  });
}

/// Collectible 24K Gold Academy Award Superlative Card descriptor.
class AcademySuperlativeAward {
  final String id;
  final String awardTitle;
  final String reasonLabel;
  final CastMemberTelemetrySnapshot recipient;
  final double metricValue;
  final String metricUnit;
  final IconData trophyIcon;
  final Color accentColor;

  const AcademySuperlativeAward({
    required this.id,
    required this.awardTitle,
    required this.reasonLabel,
    required this.recipient,
    required this.metricValue,
    required this.metricUnit,
    required this.trophyIcon,
    required this.accentColor,
  });
}

/// Pure telemetry calculator for the 4 Academy Superlative Cards + Duet Co-Star Chemistry %.
class CastSuperlativesCalculator {
  const CastSuperlativesCalculator._();

  static List<AcademySuperlativeAward> calculateSuperlatives(
    List<CastMemberTelemetrySnapshot> cast,
  ) {
    if (cast.isEmpty) return const <AcademySuperlativeAward>[];

    CastMemberTelemetrySnapshot bestBy(
      double Function(CastMemberTelemetrySnapshot m) selector,
    ) {
      CastMemberTelemetrySnapshot winner = cast.first;
      double top = selector(winner);
      for (final m in cast.skip(1)) {
        final double val = selector(m);
        if (val > top) {
          top = val;
          winner = m;
        }
      }
      return winner;
    }

    final sceneStealer = bestBy((m) => m.compositeScore);
    final deadpanKing = bestBy((m) => m.deadpanControlScore);
    final twistSavior = bestBy((m) => m.twistCurveballScore);
    final vocalTitan = bestBy((m) => m.vocalCommandScore);

    return <AcademySuperlativeAward>[
      AcademySuperlativeAward(
        id: 'scene_stealer',
        awardTitle: 'SCENE STEALER',
        reasonLabel: 'Highest Composite Peak Performance',
        recipient: sceneStealer,
        metricValue: sceneStealer.compositeScore,
        metricUnit: 'PTS',
        trophyIcon: Icons.emoji_events_rounded,
        accentColor: const Color(0xFFFFD700),
      ),
      AcademySuperlativeAward(
        id: 'ice_cold_deadpan',
        awardTitle: 'ICE-COLD DEADPAN',
        reasonLabel: 'Best Straight-Face Micro-Control',
        recipient: deadpanKing,
        metricValue: deadpanKing.deadpanControlScore,
        metricUnit: 'CTRL',
        trophyIcon: Icons.ac_unit_rounded,
        accentColor: const Color(0xFF0CB6D4),
      ),
      AcademySuperlativeAward(
        id: 'biggest_plot_twist_save',
        awardTitle: 'BIGGEST PLOT-TWIST SAVE',
        reasonLabel: 'Highest Curveball & Director\'s Twist Score',
        recipient: twistSavior,
        metricValue: twistSavior.twistCurveballScore,
        metricUnit: 'TWIST',
        trophyIcon: Icons.bolt_rounded,
        accentColor: const Color(0xFFE11342),
      ),
      AcademySuperlativeAward(
        id: 'vocal_powerhouse',
        awardTitle: 'VOCAL POWERHOUSE',
        reasonLabel: 'Best Vocal Command & Dynamic Range',
        recipient: vocalTitan,
        metricValue: vocalTitan.vocalCommandScore,
        metricUnit: 'VOCAL',
        trophyIcon: Icons.graphic_eq_rounded,
        accentColor: const Color(0xFF10B981),
      ),
    ];
  }

  /// Computes a glowing **Co-Star Chemistry %** (0..100%) for Screen Test Duets
  /// derived from turn cadence timing + combined score synergy.
  static double computeDuetChemistryPercent({
    required double leadAScore,
    required double leadBScore,
    double? turnCadenceGapSeconds,
  }) {
    final double clampedA = leadAScore.clamp(0.0, 100.0).toDouble();
    final double clampedB = leadBScore.clamp(0.0, 100.0).toDouble();
    final double combinedAvg = (clampedA + clampedB) * 0.5;
    final double balanceSynergy =
        (100.0 - (clampedA - clampedB).abs() * 1.15).clamp(40.0, 100.0).toDouble();
    final double cadenceTiming = turnCadenceGapSeconds == null
        ? 88.0
        : (100.0 - (turnCadenceGapSeconds.abs() - 1.2).abs() * 11.0)
            .clamp(55.0, 100.0)
            .toDouble();
    return ((combinedAvg * 0.52) +
            (balanceSynergy * 0.28) +
            (cadenceTiming * 0.20))
        .clamp(0.0, 100.0)
        .toDouble();
  }

  static String chemistryTierLabel(double percent) {
    if (percent >= 90.0) return 'ELECTRIC BLOCKBUSTER CHEMISTRY';
    if (percent >= 80.0) return 'BOX OFFICE DREAM DUO';
    if (percent >= 70.0) return 'SOLID ENSEMBLE SYNERGY';
    return 'CHAOTIC IMPROV SPARKS';
  }
}

/// Embeddable End-of-Match Cast Superlatives & Duet Co-Star Chemistry % section
/// with animated 24K Gold shimmering foil sweep.
class CastSuperlativesSectionWidget extends StatefulWidget {
  final List<CastMemberTelemetrySnapshot> cast;
  final bool isScreenTestDuet;

  const CastSuperlativesSectionWidget({
    super.key,
    required this.cast,
    this.isScreenTestDuet = false,
  });

  @override
  State<CastSuperlativesSectionWidget> createState() =>
      _CastSuperlativesSectionWidgetState();
}

class _CastSuperlativesSectionWidgetState
    extends State<CastSuperlativesSectionWidget>
    with SingleTickerProviderStateMixin {
  late final AnimationController _foilSweepController;

  @override
  void initState() {
    super.initState();
    _foilSweepController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3400),
    )..repeat();
  }

  @override
  void dispose() {
    _foilSweepController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final List<AcademySuperlativeAward> awards =
        CastSuperlativesCalculator.calculateSuperlatives(widget.cast);
    if (awards.isEmpty) return const SizedBox.shrink();

    final bool showDuetChemistry =
        widget.isScreenTestDuet && widget.cast.length >= 2;
    final double chemistryPct = showDuetChemistry
        ? CastSuperlativesCalculator.computeDuetChemistryPercent(
            leadAScore: widget.cast[0].compositeScore,
            leadBScore: widget.cast[1].compositeScore,
            turnCadenceGapSeconds: widget.cast[1].turnCadenceGapSeconds,
          )
        : 0.0;

    return AnimatedBuilder(
      animation: _foilSweepController,
      builder: (BuildContext context, _) {
        final double sweep = _foilSweepController.value;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (showDuetChemistry) ...<Widget>[
              _buildCoStarChemistryBadge(
                leadA: widget.cast[0],
                leadB: widget.cast[1],
                chemistryPct: chemistryPct,
                sweep: sweep,
              ),
              const SizedBox(height: 14),
            ],
            Row(
              children: <Widget>[
                const Icon(
                  Icons.auto_awesome_rounded,
                  color: Color(0xFFFFD700),
                  size: 18,
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '24K GOLD ACADEMY CAST SUPERLATIVES',
                      style: GoogleFonts.bebasNeue(
                        fontSize: 21,
                        letterSpacing: 1.5,
                        color: const Color(0xFFFFD700),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: awards.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 0.84,
              ),
              itemBuilder: (BuildContext context, int idx) {
                return _buildFoilSuperlativeCard(
                  awards[idx],
                  sweep: (sweep + idx * 0.18) % 1.0,
                );
              },
            ),
          ],
        );
      },
    );
  }

  Widget _buildCoStarChemistryBadge({
    required CastMemberTelemetrySnapshot leadA,
    required CastMemberTelemetrySnapshot leadB,
    required double chemistryPct,
    required double sweep,
  }) {
    final double beginX = -1.6 + (sweep * 3.2);
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment(beginX, -0.6),
          end: Alignment(beginX + 1.2, 0.8),
          colors: const <Color>[
            Color(0xFF1F0916),
            Color(0xFF3B2406),
            Color(0xFF0A2433),
          ],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFFFD700), width: 2.2),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0xFF05070B),
            offset: Offset(5, 5),
            blurRadius: 0,
          ),
        ],
      ),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: 82,
            height: 52,
            child: Stack(
              children: <Widget>[
                Positioned(
                  left: 0,
                  child: BoondocksAvatarPortrait(
                    archetype: resolveAvatarArchetype(leadA.avatarId),
                    size: 48,
                    isSelected: true,
                  ),
                ),
                Positioned(
                  left: 34,
                  child: BoondocksAvatarPortrait(
                    archetype: resolveAvatarArchetype(leadB.avatarId),
                    size: 48,
                    isSelected: true,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text(
                  'SCREEN TEST DUET · CO-STAR CHEMISTRY',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 9.2,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF0CB6D4),
                  ),
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '${chemistryPct.toStringAsFixed(0)}% CHEMISTRY',
                    style: GoogleFonts.bebasNeue(
                      fontSize: 28,
                      letterSpacing: 1.4,
                      color: const Color(0xFFFFD700),
                    ),
                  ),
                ),
                Text(
                  CastSuperlativesCalculator.chemistryTierLabel(chemistryPct),
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 9.2,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFFF5DEB3),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFoilSuperlativeCard(
    AcademySuperlativeAward award, {
    required double sweep,
  }) {
    final double shimmerX = -1.4 + (sweep * 2.8);
    return Container(
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment(shimmerX, -1.0),
          end: Alignment(shimmerX + 1.0, 1.0),
          colors: <Color>[
            const Color(0xFF121726),
            award.accentColor.withValues(alpha: 0.24),
            const Color(0xFF07090E),
          ],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: award.accentColor.withValues(alpha: 0.9),
          width: 2.0,
        ),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0xFF05070B),
            offset: Offset(4, 4),
            blurRadius: 0,
          ),
        ],
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(award.trophyIcon, color: award.accentColor, size: 17),
              const SizedBox(width: 4),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    award.awardTitle,
                    style: GoogleFonts.bebasNeue(
                      fontSize: 16,
                      letterSpacing: 1.0,
                      color: award.accentColor,
                    ),
                  ),
                ),
              ),
            ],
          ),
          BoondocksAvatarPortrait(
            archetype: resolveAvatarArchetype(award.recipient.avatarId),
            size: 56,
            isSelected: true,
          ),
          Column(
            children: <Widget>[
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '@${award.recipient.stageHandle.toUpperCase()}',
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                award.reasonLabel,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 9.2,
                  color: Color(0xFFCBD5E1),
                  height: 1.2,
                ),
              ),
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: award.accentColor.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: award.accentColor),
                ),
                child: Text(
                  '${award.metricValue.toStringAsFixed(1)} ${award.metricUnit}',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 9.5,
                    fontWeight: FontWeight.w900,
                    color: award.accentColor,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Standalone full-screen End-of-Match Cast Superlatives & Co-Star Chemistry Celebration.
class CastSuperlativesScreen extends StatelessWidget {
  final String matchHeadline;
  final List<CastMemberTelemetrySnapshot> cast;
  final bool isScreenTestDuet;

  const CastSuperlativesScreen({
    super.key,
    required this.matchHeadline,
    required this.cast,
    this.isScreenTestDuet = false,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF07090E),
      appBar: AppBar(
        backgroundColor: const Color(0xFF07090E),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            color: Color(0xFFFFD700),
          ),
          onPressed: () {
            HapticFeedback.lightImpact();
            Navigator.of(context).maybePop();
          },
        ),
        title: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            matchHeadline.toUpperCase(),
            style: GoogleFonts.bebasNeue(
              fontSize: 22,
              letterSpacing: 1.5,
              color: const Color(0xFFFFD700),
            ),
          ),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
          children: <Widget>[
            CastSuperlativesSectionWidget(
              cast: cast,
              isScreenTestDuet: isScreenTestDuet,
            ),
            const SizedBox(height: 18),
            SizedBox(
              height: 52,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFFFD700),
                  foregroundColor: const Color(0xFF05070B),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: () {
                  HapticFeedback.mediumImpact();
                  Navigator.of(context).maybePop();
                },
                icon: const Icon(Icons.check_circle_rounded),
                label: const Text(
                  'WRAP PREMIERE AWARDS',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
