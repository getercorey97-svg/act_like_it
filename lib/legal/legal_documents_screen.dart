import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

/// In-app hosted Legal & Info viewer for Privacy Policy and Terms of Service.
/// Matches `web/privacy.html` and `web/terms.html` so every paywall, profile,
/// and onboarding footer link opens cleanly with zero dead links or crashes.
enum LegalDocumentType {
  privacyPolicy,
  termsOfService,
}

class LegalDocumentsScreen extends StatelessWidget {
  final LegalDocumentType initialDocument;

  const LegalDocumentsScreen({
    super.key,
    this.initialDocument = LegalDocumentType.privacyPolicy,
  });

  static Future<void> open(
    BuildContext context, {
    required LegalDocumentType type,
  }) async {
    HapticFeedback.selectionClick();
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => LegalDocumentsScreen(initialDocument: type),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isPrivacy = initialDocument == LegalDocumentType.privacyPolicy;
    final title = isPrivacy ? 'PRIVACY POLICY' : 'TERMS OF SERVICE';
    final webUrl = isPrivacy
        ? 'https://act-like-it.vercel.app/privacy.html'
        : 'https://act-like-it.vercel.app/terms.html';

    return Scaffold(
      backgroundColor: const Color(0xFF07090E),
      appBar: AppBar(
        backgroundColor: const Color(0xFF07090E),
        iconTheme: const IconThemeData(color: Color(0xFFFFD700)),
        title: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            'ACT LIKE IT™ · $title',
            style: GoogleFonts.cinzel(
              fontSize: 15,
              fontWeight: FontWeight.w900,
              color: const Color(0xFFFFD700),
              letterSpacing: 1.0,
            ),
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Copy Hosted URL',
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: webUrl));
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  backgroundColor: const Color(0xFF0E1320),
                  content: Text(
                    'Copied hosted URL: $webUrl',
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11,
                      color: Color(0xFFF5DEB3),
                    ),
                  ),
                ),
              );
            },
            icon: const Icon(Icons.link_rounded, color: Color(0xFF0CB6D4)),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 96),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFF0E1320),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: const Color(0xFFFFD700).withValues(alpha: 0.45),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'EFFECTIVE NOVEMBER 28, 2026',
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 10.5,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFFFFD700),
                        letterSpacing: 0.9,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Hosted Web Version: $webUrl',
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11,
                        color: Color(0xFF0CB6D4),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              if (isPrivacy) ..._buildPrivacySections() else ..._buildTermsSections(),
              const SizedBox(height: 20),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFFF5DEB3),
                  side: const BorderSide(color: Color(0xFF334155)),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                onPressed: () {
                  Navigator.of(context).pushReplacement<void, void>(
                    MaterialPageRoute<void>(
                      builder: (_) => LegalDocumentsScreen(
                        initialDocument: isPrivacy
                            ? LegalDocumentType.termsOfService
                            : LegalDocumentType.privacyPolicy,
                      ),
                    ),
                  );
                },
                icon: const Icon(Icons.description_outlined, size: 18),
                label: Text(
                  isPrivacy ? 'VIEW TERMS OF SERVICE' : 'VIEW PRIVACY POLICY',
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11.5,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _buildPrivacySections() {
    return <Widget>[
      _section(
        '1. Actor Profile & Performance Data',
        'We store your Stage Handle, optional email address (when creating a cloud pass), birth year (for the optional 18+ Midnight Speakeasy gate), avatar archetype, and career progression. Camera keyframes and short audio clips captured during takes are processed solely to generate your AI Director Scorecard.',
      ),
      _section(
        '2. On-Device Neutral Face Baseline & Telemetry',
        'Your optional 5-second Neutral Face Baseline and facial/vocal telemetry ratios are computed locally on your device to personalize acting scores. ACT LIKE IT™ never sells biometric data or third-party facial recognition profiles.',
      ),
      _section(
        '3. Zero In-App Credit Card Collection',
        'ACT LIKE IT™ never collects, transmits, or stores raw credit card numbers or CVC codes inside the app. Pre-launch store placeholders record only anonymous product interest logs. Future commercial billing will run exclusively through official platform stores (Apple App Store, Google Play Store, or certified checkout).',
      ),
      _section(
        '4. Account Deletion & Support',
        'You can clear local caches or permanently delete your Actor Profile and cloud data anytime from Dressing Room → Actor Profile → Privacy, Terms & Account Management, or by contacting getercorey97@gmail.com.',
      ),
    ];
  }

  List<Widget> _buildTermsSections() {
    return <Widget>[
      _section(
        '1. Eligibility & Conduct',
        'You must be at least 13 years old to play ACT LIKE IT™, and at least 18 years old to unlock the optional 18+ Midnight Speakeasy vault. Harassment, hate speech, or non-consensual recordings in multiplayer lobbies or the Cutting Room Floor are strictly prohibited.',
      ),
      _section(
        '2. Original Satirical Parody Content',
        'All Story Mode episodes, Quick Play prompts, Scene Vault scripts, and articulated cast rigs are original copyright-safe parodies. You own your performance clips and grant ACT LIKE IT™ a limited license to process them for scoring and player-initiated sharing.',
      ),
      _section(
        '3. Pre-Launch Store Placeholders & Promo Codes',
        'During pre-launch testing, VIP Studio Passes, AI Token bundles, and Expansion Vaults shown in the VIP Box Office are non-billing placeholders. No financial charge occurs until official checkout launches. VIP tester accounts and promo codes have no cash value.',
      ),
      _section(
        '4. Support & Inquiries',
        'For account help, feedback, or legal inquiries, contact getercorey97@gmail.com.',
      ),
    ];
  }

  Widget _section(String heading, String body) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF0E1320),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF1E293B)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            heading,
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 12,
              fontWeight: FontWeight.w900,
              color: Color(0xFFFFD700),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            body,
            style: const TextStyle(
              fontSize: 13,
              height: 1.5,
              color: Color(0xFFCBD5E1),
            ),
          ),
        ],
      ),
    );
  }
}
