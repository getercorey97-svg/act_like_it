import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:share_plus/share_plus.dart';

import '../auth/auth_service.dart';
import '../ui/boondocks_character_rig.dart';
import '../ui/soundstage_audio_controller.dart';
import '../ui/transitions.dart';
import 'premiere_reel_download_stub.dart'
    if (dart.library.js_interop) 'premiere_reel_download_web.dart';

/// Top-level isolate worker validating & packaging captured PNG bytes cleanly
/// off the main UI isolate via `compute()`.
Uint8List _finalizePremiereReelPngInIsolate(Uint8List rawBytes) {
  if (rawBytes.length < 8) return rawBytes;
  // Verify PNG magic signature (89 50 4E 47 0D 0A 1A 0A)
  final bool validPng = rawBytes[0] == 0x89 &&
      rawBytes[1] == 0x50 &&
      rawBytes[2] == 0x4E &&
      rawBytes[3] == 0x47;
  if (!validPng) return rawBytes;
  return Uint8List.fromList(rawBytes);
}

/// Immutable data payload for rendering a vertical 9:16 Hybrid Hollywood Movie
/// Poster + Graphic-Novel Splash Cover share card.
class PremiereReelCardPayload {
  final String actorDisplayName;
  final String avatarId;
  final String sceneTitle;
  final String characterName;
  final String filmOrSeries;
  final double compositeScore;
  final String academyTierLabel;
  final String judgePullQuote;
  final Uint8List? peakKeyframeBytes;
  final String? activeDirectorsTwist;
  final bool? forceHideWatermark;

  const PremiereReelCardPayload({
    required this.actorDisplayName,
    required this.avatarId,
    required this.sceneTitle,
    required this.characterName,
    required this.filmOrSeries,
    required this.compositeScore,
    required this.academyTierLabel,
    required this.judgePullQuote,
    this.peakKeyframeBytes,
    this.activeDirectorsTwist,
    this.forceHideWatermark,
  });

  bool get shouldHideWatermark {
    if (forceHideWatermark != null) return forceHideWatermark!;
    final auth = AuthService.instance;
    return auth.isVipUnlimitedActive || auth.hasFullPaywallBypass;
  }
}

/// Vertical 9:16 Hybrid Hollywood Movie Poster + Graphic-Novel Splash Cover.
class PremiereReelPosterWidget extends StatelessWidget {
  final PremiereReelCardPayload payload;

  const PremiereReelPosterWidget({
    super.key,
    required this.payload,
  });

  @override
  Widget build(BuildContext context) {
    final bool isAcademyWinner = payload.compositeScore >= 85.0;
    final bool hideWatermark = payload.shouldHideWatermark;
    final Color sealAccent = isAcademyWinner
        ? const Color(0xFFFFD700)
        : (payload.compositeScore >= 70.0
            ? const Color(0xFF0CB6D4)
            : const Color(0xFFE11342));

    return AspectRatio(
      aspectRatio: 9 / 16,
      child: Container(
        decoration: BoxDecoration(
          gradient: const RadialGradient(
            center: Alignment(0.0, -0.35),
            radius: 1.25,
            colors: <Color>[
              Color(0xFF520002),
              Color(0xFF1A0710),
              Color(0xFF07090E),
            ],
            stops: <double>[0.0, 0.48, 1.0],
          ),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: const Color(0xFF07090E),
            width: 5.0,
          ),
          boxShadow: const <BoxShadow>[
            BoxShadow(
              color: Color(0xFF05070B),
              offset: Offset(6, 6),
              blurRadius: 0,
            ),
          ],
        ),
        child: Container(
          margin: const EdgeInsets.all(5),
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(13),
            border: Border.all(
              color: const Color(0xFFFFD700).withValues(alpha: 0.85),
              width: 2.0,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              // Top Premiere Marquee Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE11342),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: const Color(0xFF05070B),
                        width: 1.8,
                      ),
                    ),
                    child: const Text(
                      'MIDNIGHT PREMIERE REEL',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 8.2,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                        letterSpacing: 0.9,
                      ),
                    ),
                  ),
                  Text(
                    isAcademyWinner ? '★ ACADEMY WINNER' : 'OFFICIAL SCREENING',
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 8.5,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFFFFD700),
                      letterSpacing: 0.8,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),

              // Movie Poster Title
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  payload.sceneTitle.toUpperCase(),
                  textAlign: TextAlign.center,
                  style: GoogleFonts.cinzel(
                    fontSize: 21,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                    letterSpacing: 1.1,
                  ),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'STARRING @${payload.actorDisplayName.toUpperCase()} AS ${payload.characterName.toUpperCase()}',
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 8.8,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFFF5DEB3),
                  letterSpacing: 0.7,
                ),
              ),
              const SizedBox(height: 10),

              // Center Hero Spotlight Panel (Peak Keyframe OR Equipped Avatar)
              Expanded(
                flex: 5,
                child: Stack(
                  fit: StackFit.expand,
                  children: <Widget>[
                    Container(
                      decoration: BoxDecoration(
                        color: const Color(0xFF0A0E18),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: const Color(0xFF05070B),
                          width: 3.2,
                        ),
                        boxShadow: <BoxShadow>[
                          BoxShadow(
                            color: sealAccent.withValues(alpha: 0.35),
                            blurRadius: 18,
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(11),
                        child: payload.peakKeyframeBytes != null &&
                                payload.peakKeyframeBytes!.isNotEmpty
                            ? Image.memory(
                                payload.peakKeyframeBytes!,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => _buildAvatarStage(),
                              )
                            : _buildAvatarStage(),
                      ),
                    ),

                    // Optional Director's Twist Slash Badge
                    if (payload.activeDirectorsTwist != null &&
                        payload.activeDirectorsTwist!.trim().isNotEmpty)
                      Positioned(
                        top: 8,
                        left: 8,
                        right: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xE607090E),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: const Color(0xFF0CB6D4),
                              width: 1.5,
                            ),
                          ),
                          child: Text(
                            '⚡ TWIST NAILED: ${payload.activeDirectorsTwist!.toUpperCase()}',
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 8.2,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFF0CB6D4),
                            ),
                          ),
                        ),
                      ),

                    // Giant 24K Gold Academy Score Seal
                    Positioned(
                      right: 10,
                      bottom: 10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: <Color>[
                              sealAccent,
                              const Color(0xFFF5DEB3),
                            ],
                          ),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: const Color(0xFF05070B),
                            width: 3.0,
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
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Text(
                              payload.compositeScore.toStringAsFixed(1),
                              style: GoogleFonts.bebasNeue(
                                fontSize: 34,
                                height: 0.95,
                                color: const Color(0xFF05070B),
                              ),
                            ),
                            Text(
                              payload.academyTierLabel.toUpperCase(),
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 7.5,
                                fontWeight: FontWeight.w900,
                                color: Color(0xFF05070B),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),

              // Punchy 3-Judge Pull Quote Comic Box
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFF0D111C),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: const Color(0xFFFFD700),
                    width: 1.8,
                  ),
                  boxShadow: const <BoxShadow>[
                    BoxShadow(
                      color: Color(0xFF05070B),
                      offset: Offset(3, 3),
                      blurRadius: 0,
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    const Text(
                      '★★★★★  VIRTUAL ACADEMY PANEL',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 8.2,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFFFFD700),
                        letterSpacing: 0.8,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '"${payload.judgePullQuote.trim()}"',
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        fontStyle: FontStyle.italic,
                        color: Color(0xFFF8FAFC),
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),

              // Theatrical Billing Block
              Text(
                'A MIDNIGHT PREMIERE PRODUCTION · ${payload.filmOrSeries.toUpperCase()} · SCORED BY 3-JUDGE VIRTUAL ACADEMY · LIVE SOUNDSTAGE EDITION',
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 6.8,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF94A3B8),
                  letterSpacing: 0.8,
                  height: 1.35,
                ),
              ),

              // Subtle Free-Tier Watermark (Auto-Hidden for VIP & Founder)
              if (!hideWatermark) ...<Widget>[
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xCC07090E),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0x44FFD700)),
                  ),
                  child: const Text(
                    'ACT LIKE IT™ · act-like-it.vercel.app',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 8.2,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFFF5DEB3),
                      letterSpacing: 1.0,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAvatarStage() {
    return Container(
      decoration: const BoxDecoration(
        gradient: RadialGradient(
          colors: <Color>[Color(0xFF28111E), Color(0xFF07090E)],
        ),
      ),
      alignment: Alignment.center,
      child: BoondocksAvatarPortrait(
        archetype: resolveAvatarArchetype(payload.avatarId),
        size: 168,
        isSelected: true,
      ),
    );
  }
}

/// Dedicated Preview & One-Tap Export Screen for the 9:16 Viral Premiere Reel Card.
class PremiereReelExporterScreen extends StatefulWidget {
  final PremiereReelCardPayload payload;

  const PremiereReelExporterScreen({
    super.key,
    required this.payload,
  });

  static Future<void> openWithShutterTransition(
    BuildContext context, {
    required PremiereReelCardPayload payload,
  }) {
    return BespokeTransitionEngine.navigate<void>(
      context: context,
      type: BespokeTransitionType.premiereReelShutter,
      destination: PremiereReelExporterScreen(payload: payload),
    );
  }

  @override
  State<PremiereReelExporterScreen> createState() =>
      _PremiereReelExporterScreenState();
}

class _PremiereReelExporterScreenState
    extends State<PremiereReelExporterScreen> {
  final GlobalKey _posterBoundaryKey = GlobalKey();
  bool _isExporting = false;
  String? _statusMessage;

  Future<void> _exportAndSharePoster() async {
    if (_isExporting || !mounted) return;
    HapticFeedback.heavyImpact();
    unawaited(SoundstageAudioController.instance.playClickSfx());
    setState(() {
      _isExporting = true;
      _statusMessage = 'Rendering high-DPI 9:16 Premiere Reel PNG...';
    });

    try {
      final BuildContext? ctx = _posterBoundaryKey.currentContext;
      if (ctx == null) {
        throw StateError('Poster preview not mounted yet.');
      }
      final RenderObject? renderObj = ctx.findRenderObject();
      if (renderObj is! RenderRepaintBoundary) {
        throw StateError('Poster boundary unavailable.');
      }
      final ui.Image image = await renderObj.toImage(pixelRatio: 3.0);
      final ByteData? byteData =
          await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) {
        throw StateError('PNG byte encoding failed.');
      }
      final Uint8List rawBytes = byteData.buffer.asUint8List();
      final Uint8List pngBytes = await compute<Uint8List, Uint8List>(
        _finalizePremiereReelPngInIsolate,
        rawBytes,
      );

      final String scoreStr = widget.payload.compositeScore.toStringAsFixed(1);
      final String shareCaption =
          'Scored $scoreStr on ACT LIKE IT™! 🎬 "${widget.payload.sceneTitle}" — https://act-like-it.vercel.app';

      bool sharedSuccessfully = false;
      try {
        await SharePlus.instance.share(
          ShareParams(
            files: <XFile>[
              XFile.fromData(
                pngBytes,
                mimeType: 'image/png',
                name: 'act_like_it_premiere_reel.png',
              ),
            ],
            text: shareCaption,
            sharePositionOrigin: const Rect.fromLTWH(0, 0, 1, 1),
          ),
        );
        sharedSuccessfully = true;
      } catch (_) {
        sharedSuccessfully = false;
      }

      if (!sharedSuccessfully && kIsWeb) {
        final bool downloaded = await triggerWebPremiereReelDownload(
          pngBytes,
          fileName: 'act_like_it_premiere_reel.png',
        );
        try {
          await Clipboard.setData(ClipboardData(text: shareCaption));
        } catch (_) {}
        if (!mounted) return;
        setState(() {
          _isExporting = false;
          _statusMessage = downloaded
              ? '✅ 9:16 Premiere Reel PNG downloaded & caption copied!'
              : '✅ Share caption copied to clipboard!';
        });
        return;
      }

      if (!mounted) return;
      setState(() {
        _isExporting = false;
        _statusMessage = sharedSuccessfully
            ? '✅ 9:16 Premiere Reel shared!'
            : 'Saved ready for sharing.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isExporting = false;
        _statusMessage = 'Could not export PNG: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool vipClean = widget.payload.shouldHideWatermark;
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
            '9:16 VIRAL PREMIERE REEL POSTER',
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
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
          children: <Widget>[
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 340),
                child: RepaintBoundary(
                  key: _posterBoundaryKey,
                  child: PremiereReelPosterWidget(payload: widget.payload),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFF0E1320),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: vipClean
                      ? const Color(0xFFFFD700)
                      : const Color(0xFF334155),
                ),
              ),
              child: Text(
                vipClean
                    ? '👑 VIP / FOUNDER CLEAN POSTER ACTIVE · WATERMARK REMOVED'
                    : '9:16 TIKTOK / REELS / SHORTS POSTER · FREE TIER WATERMARK',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 9.8,
                  fontWeight: FontWeight.w900,
                  color: vipClean
                      ? const Color(0xFFFFD700)
                      : const Color(0xFFCBD5E1),
                ),
              ),
            ),
            if (_statusMessage != null) ...<Widget>[
              const SizedBox(height: 10),
              Text(
                _statusMessage!,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFF34D399),
                ),
              ),
            ],
            const SizedBox(height: 14),
            SizedBox(
              height: 54,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFFFD700),
                  foregroundColor: const Color(0xFF05070B),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: const BorderSide(
                      color: Color(0xFF05070B),
                      width: 2.4,
                    ),
                  ),
                ),
                onPressed: _isExporting ? null : _exportAndSharePoster,
                icon: _isExporting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: Color(0xFF05070B),
                        ),
                      )
                    : const Icon(Icons.ios_share_rounded, size: 22),
                label: Text(
                  _isExporting
                      ? 'PACKAGING HIGH-DPI PNG...'
                      : 'SHARE / EXPORT 9:16 PREMIERE REEL',
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 12.5,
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
