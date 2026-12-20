import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../auth/auth_service.dart';
import '../lobby.dart';
import '../webrtc_manager.dart';
import 'interactive_instructions.dart';
import 'lobby_models_and_realtime.dart';
import 'soundstage_audio_controller.dart';
import 'studio_quick_jump_bar.dart';
import 'transitions.dart';

/// User-authored 30-second parody script stored locally per `profileId`.
class CustomParodyScript {
  final String id;
  final String title;
  final String genreTag;
  final String coStarSetupLine;
  final String actorScript;
  final String curveball15Sec;
  final String authorHandle;
  final String createdAtIso;

  const CustomParodyScript({
    required this.id,
    required this.title,
    required this.genreTag,
    required this.coStarSetupLine,
    required this.actorScript,
    required this.curveball15Sec,
    required this.authorHandle,
    required this.createdAtIso,
  });

  ScenePrompt toScenePrompt() {
    final String combinedScript = coStarSetupLine.trim().isEmpty
        ? actorScript.trim()
        : 'CO-STAR: "${coStarSetupLine.trim()}"\n\nYOU: ${actorScript.trim()}';
    return ScenePrompt(
      id: 'custom_script_$id',
      category: SceneCategory.era2000To2026,
      title: title.trim(),
      filmOrSeries: 'Writer\'s Room Original · @$authorHandle ($genreTag)',
      releaseYear: DateTime.now().year,
      characterName: '$genreTag Lead',
      promptScript: combinedScript,
      directorCue:
          'Commit 100% to the $genreTag tone and react seamlessly to your Co-Star\'s opening setup!',
      emotionalTarget: genreTag,
      duetLeadA: coStarSetupLine.trim(),
      duetLeadB: actorScript.trim(),
      improvTwist: curveball15Sec.trim().isNotEmpty
          ? '15s CURVEBALL: ${curveball15Sec.trim()}'
          : '15s CURVEBALL: Drop into an intense conspiratorial whisper without breaking eye-line!',
    );
  }

  factory CustomParodyScript.fromMap(Map<String, dynamic> map) {
    return CustomParodyScript(
      id: map['id']?.toString() ??
          DateTime.now().millisecondsSinceEpoch.toString(),
      title: map['title']?.toString() ?? 'Untitled Parody',
      genreTag: map['genreTag']?.toString() ?? 'Comedy',
      coStarSetupLine: map['coStarSetupLine']?.toString() ?? '',
      actorScript: map['actorScript']?.toString() ?? '',
      curveball15Sec: map['curveball15Sec']?.toString() ?? '',
      authorHandle: map['authorHandle']?.toString() ?? 'StudioWriter',
      createdAtIso:
          map['createdAtIso']?.toString() ?? DateTime.now().toUtc().toIso8601String(),
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
        'id': id,
        'title': title,
        'genreTag': genreTag,
        'coStarSetupLine': coStarSetupLine,
        'actorScript': actorScript,
        'curveball15Sec': curveball15Sec,
        'authorHandle': authorHandle,
        'createdAtIso': createdAtIso,
      };
}

/// Fast, $0 client-side safety/profanity filter & strict teleprompter character caps.
class CustomScriptSafetyGuard {
  const CustomScriptSafetyGuard._();

  static const int kMaxTitleChars = 48;
  static const int kMaxSetupLineChars = 120;
  static const int kMaxActorScriptChars = 320;
  static const int kMaxCurveballChars = 110;

  static final RegExp _blockedTermsPattern = RegExp(
    r'\b(f+u+c+k+|s+h+i+t+|b+i+t+c+h+|c+u+n+t+|n+i+g+g+[ae]+r?|f+a+g+g?o?t?|r+e+t+a+r+d+|k+i+k+e+|s+p+i+c+|c+h+i+n+k+|w+h+o+r+e+|s+l+u+t+|r+a+p+e+|k+i+l+l\s+y+o+u+r+s+e+l+f)\b',
    caseSensitive: false,
  );

  static String? validate({
    required String title,
    required String coStarSetupLine,
    required String actorScript,
    required String curveball15Sec,
  }) {
    final String cleanTitle = title.trim();
    final String cleanSetup = coStarSetupLine.trim();
    final String cleanScript = actorScript.trim();
    final String cleanCurveball = curveball15Sec.trim();

    if (cleanTitle.length < 3) {
      return 'Scene Title must be at least 3 characters.';
    }
    if (cleanTitle.length > kMaxTitleChars) {
      return 'Scene Title exceeds $kMaxTitleChars characters.';
    }
    if (cleanSetup.length > kMaxSetupLineChars) {
      return 'Co-Star Setup Line exceeds $kMaxSetupLineChars characters.';
    }
    if (cleanScript.length < 24) {
      return 'Actor Script must be at least 24 characters for a 30s take.';
    }
    if (cleanScript.length > kMaxActorScriptChars) {
      return 'Actor Script exceeds $kMaxActorScriptChars characters (teleprompter fit cap).';
    }
    if (cleanCurveball.length > kMaxCurveballChars) {
      return '15-Second Curveball exceeds $kMaxCurveballChars characters.';
    }

    final String combined = '$cleanTitle $cleanSetup $cleanScript $cleanCurveball';
    if (_blockedTermsPattern.hasMatch(combined)) {
      return 'Studio Standards Filter: Please keep custom scripts free of hate speech or explicit profanity.';
    }
    return null;
  }
}

/// Persistent local repository for player-created scripts per `profileId` ($0 cloud cost).
class CustomSceneRepository {
  CustomSceneRepository._();

  static final CustomSceneRepository instance = CustomSceneRepository._();

  static String _storageKey(String profileId) =>
      'custom_scene_studio_scripts_v1_$profileId';

  String _activeProfileId() {
    final profile = AuthService.instance.currentProfile;
    if (profile != null && profile.profileId.trim().isNotEmpty) {
      return profile.profileId.trim();
    }
    return 'local_actor_default';
  }

  Future<List<CustomParodyScript>> loadScripts([String? profileIdOverride]) async {
    final String pid = profileIdOverride ?? _activeProfileId();
    try {
      final prefs = await SharedPreferences.getInstance();
      final String? raw = prefs.getString(_storageKey(pid));
      if (raw != null && raw.trim().isNotEmpty) {
        final dynamic decoded = jsonDecode(raw);
        if (decoded is List) {
          return decoded
              .whereType<Map>()
              .map(
                (m) => CustomParodyScript.fromMap(Map<String, dynamic>.from(m)),
              )
              .toList();
        }
      }
    } catch (_) {}
    return <CustomParodyScript>[];
  }

  Future<List<CustomParodyScript>> saveScript(
    CustomParodyScript script, {
    String? profileIdOverride,
  }) async {
    final String pid = profileIdOverride ?? _activeProfileId();
    final List<CustomParodyScript> existing = await loadScripts(pid);
    final List<CustomParodyScript> updated = <CustomParodyScript>[
      script,
      for (final item in existing)
        if (item.id != script.id) item,
    ];
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _storageKey(pid),
        jsonEncode(updated.map((e) => e.toMap()).toList()),
      );
    } catch (_) {}
    return updated;
  }

  Future<List<CustomParodyScript>> deleteScript(
    String scriptId, {
    String? profileIdOverride,
  }) async {
    final String pid = profileIdOverride ?? _activeProfileId();
    final List<CustomParodyScript> existing = await loadScripts(pid);
    final List<CustomParodyScript> updated = existing
        .where((s) => s.id != scriptId)
        .toList();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _storageKey(pid),
        jsonEncode(updated.map((e) => e.toMap()).toList()),
      );
    } catch (_) {}
    return updated;
  }
}

/// Phase 3 Feature 7: Custom Scene Studio / Writer's Room ($0 Local Creator).
class CustomSceneStudioScreen extends StatefulWidget {
  /// `0` = Write Script composer, `1` = My Scripts library.
  final int initialTabIndex;

  const CustomSceneStudioScreen({
    super.key,
    this.initialTabIndex = 0,
  });

  @override
  State<CustomSceneStudioScreen> createState() =>
      _CustomSceneStudioScreenState();
}

class _CustomSceneStudioScreenState extends State<CustomSceneStudioScreen> {
  static const List<String> _kGenreTags = <String>[
    'Heist Comedy',
    'Prestige Drama',
    'Sci-Fi Parody',
    'Noir Thriller',
    'Award Speech',
    'Rom-Com Chaos',
  ];

  late int _activeTab;
  String? _editingScriptId;
  String _selectedGenre = _kGenreTags.first;
  String? _validationError;
  List<CustomParodyScript> _savedScripts = <CustomParodyScript>[];
  bool _isLoading = true;

  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _setupLineController = TextEditingController();
  final TextEditingController _actorScriptController = TextEditingController();
  final TextEditingController _curveballController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _activeTab = widget.initialTabIndex.clamp(0, 1).toInt();
    _loadSavedScripts();
  }

  Future<void> _loadSavedScripts() async {
    final loaded = await CustomSceneRepository.instance.loadScripts();
    if (!mounted) return;
    setState(() {
      _savedScripts = loaded;
      _isLoading = false;
    });
  }

  @override
  void dispose() {
    _titleController.dispose();
    _setupLineController.dispose();
    _actorScriptController.dispose();
    _curveballController.dispose();
    super.dispose();
  }

  Future<CustomParodyScript?> _saveCurrentDraft() async {
    HapticFeedback.mediumImpact();
    final String? err = CustomScriptSafetyGuard.validate(
      title: _titleController.text,
      coStarSetupLine: _setupLineController.text,
      actorScript: _actorScriptController.text,
      curveball15Sec: _curveballController.text,
    );
    if (err != null) {
      setState(() => _validationError = err);
      return null;
    }

    final profile = AuthService.instance.currentProfile;
    final String handle = profile?.username.trim().isNotEmpty == true
        ? profile!.username.trim()
        : 'StudioWriter';

    final CustomParodyScript script = CustomParodyScript(
      id: _editingScriptId ?? DateTime.now().millisecondsSinceEpoch.toString(),
      title: _titleController.text.trim(),
      genreTag: _selectedGenre,
      coStarSetupLine: _setupLineController.text.trim(),
      actorScript: _actorScriptController.text.trim(),
      curveball15Sec: _curveballController.text.trim(),
      authorHandle: handle,
      createdAtIso: DateTime.now().toUtc().toIso8601String(),
    );

    final updated = await CustomSceneRepository.instance.saveScript(script);
    if (!mounted) return script;
    unawaited(SoundstageAudioController.instance.playClickSfx());
    setState(() {
      _savedScripts = updated;
      _validationError = null;
      _editingScriptId = null;
      _activeTab = 1;
    });
    _clearForm();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: const Color(0xFF065F46),
        content: Text(
          '✅ Saved "${script.title}" to My Scripts!',
          style: const TextStyle(
            fontFamily: 'monospace',
            fontWeight: FontWeight.w900,
            color: Colors.white,
          ),
        ),
      ),
    );
    return script;
  }

  void _clearForm() {
    _titleController.clear();
    _setupLineController.clear();
    _actorScriptController.clear();
    _curveballController.clear();
  }

  void _loadIntoEditor(CustomParodyScript script) {
    HapticFeedback.selectionClick();
    setState(() {
      _editingScriptId = script.id;
      _titleController.text = script.title;
      _selectedGenre = _kGenreTags.contains(script.genreTag)
          ? script.genreTag
          : _kGenreTags.first;
      _setupLineController.text = script.coStarSetupLine;
      _actorScriptController.text = script.actorScript;
      _curveballController.text = script.curveball15Sec;
      _validationError = null;
      _activeTab = 0;
    });
  }

  void _playScriptSolo(CustomParodyScript script) {
    HapticFeedback.heavyImpact();
    unawaited(SoundstageAudioController.instance.playClickSfx());
    final ScenePrompt prompt = script.toScenePrompt();
    final String roomCode = LobbyRealtimeManager.generateSixDigitCode();
    final profile = AuthService.instance.currentProfile;
    final String actorId = profile?.profileId ?? 'local-s26-actor';
    final String actorName = profile?.username.trim().isNotEmpty == true
        ? profile!.username.trim()
        : 'Studio Actor';
    final LobbySession session = LobbySession(
      id: 'custom_solo_${script.id}',
      roomCode: roomCode,
      hostId: actorId,
      selectedCategory: prompt.category,
      status: 'performing',
      activeActorId: actorId,
      activeScene: prompt,
      livekitRoomName: 'act_like_it_custom_$roomCode',
    );
    unawaited(
      BespokeTransitionEngine.navigate<void>(
        context: context,
        type: BespokeTransitionType.soundstageApertureEntry,
        destination: LiveKitSoundstageScreen(
          lobbySession: session,
          localUserId: actorId,
          localDisplayName: actorName,
        ),
      ),
    );
  }

  void _shareScriptInSixDigitRoom(CustomParodyScript script) {
    HapticFeedback.heavyImpact();
    unawaited(SoundstageAudioController.instance.playClickSfx());
    final ScenePrompt prompt = script.toScenePrompt();
    unawaited(
      BespokeTransitionEngine.navigate<void>(
        context: context,
        type: BespokeTransitionType.clapperboardSnap,
        destination: LobbyMatchmakingScreen(
          initialCategory: prompt.category,
          initialPromptOverride: prompt,
          startInJoinMode: false,
          autoCreateOnInit: true,
        ),
      ),
    );
  }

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
            'CUSTOM SCENE STUDIO · WRITER\'S ROOM',
            style: GoogleFonts.bebasNeue(
              fontSize: 22,
              letterSpacing: 1.4,
              color: const Color(0xFFFFD700),
            ),
          ),
        ),
        actions: <Widget>[
          IconButton(
            tooltip: 'How Writer\'s Room Works',
            icon: const Icon(
              Icons.help_outline_rounded,
              color: Color(0xFFFFD700),
              size: 20,
            ),
            onPressed: () {
              unawaited(
                InteractiveInstructionsScreen.show(
                  context,
                  initialTabIndex: 6,
                ),
              );
            },
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 100),
          children: <Widget>[
            // Quick-Jump Studio Icon Rail
            StudioQuickJumpBar(
              compact: true,
              activeId: _activeTab == 0 ? 'write_script' : 'my_scripts',
              margin: const EdgeInsets.only(bottom: 12),
              items: <StudioQuickJumpItem>[
                StudioQuickJumpItem(
                  id: 'write_script',
                  label: 'Write Script',
                  icon: Icons.edit_note_rounded,
                  accentColor: const Color(0xFF0CB6D4),
                  onTap: () => setState(() => _activeTab = 0),
                ),
                StudioQuickJumpItem(
                  id: 'my_scripts',
                  label: 'My Scripts',
                  icon: Icons.auto_stories_rounded,
                  accentColor: const Color(0xFF10B981),
                  badgeText: '${_savedScripts.length}',
                  onTap: () => setState(() => _activeTab = 1),
                ),
                StudioQuickJumpItem(
                  id: 'play_solo',
                  label: 'Play Solo',
                  icon: Icons.videocam_rounded,
                  accentColor: const Color(0xFFFFD700),
                  onTap: () {
                    if (_savedScripts.isNotEmpty) {
                      _playScriptSolo(_savedScripts.first);
                    } else {
                      setState(() => _activeTab = 0);
                    }
                  },
                ),
                StudioQuickJumpItem(
                  id: 'host_room',
                  label: '6-Digit Room',
                  icon: Icons.groups_rounded,
                  accentColor: const Color(0xFFE11342),
                  onTap: () {
                    if (_savedScripts.isNotEmpty) {
                      _shareScriptInSixDigitRoom(_savedScripts.first);
                    } else {
                      setState(() => _activeTab = 0);
                    }
                  },
                ),
              ],
            ),

            if (_activeTab == 0)
              _buildComposerForm()
            else
              _buildSavedScriptsLibrary(),
          ],
        ),
      ),
    );
  }

  Widget _buildComposerForm() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF0D111C),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: const Color(0xFFFFD700).withValues(alpha: 0.85),
          width: 2.0,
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
          Row(
            children: <Widget>[
              const Icon(
                Icons.movie_edit,
                color: Color(0xFFFFD700),
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _editingScriptId != null
                      ? 'EDITING CUSTOM 30s SCRIPT'
                      : 'CRAFT A 30-SECOND PARODY SCRIPT (\$0 FREE)',
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 10.5,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFFFFD700),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          _buildTextField(
            controller: _titleController,
            label: 'SCENE TITLE',
            hint: 'e.g., The Valet Who Stole The Oscar',
            maxLength: CustomScriptSafetyGuard.kMaxTitleChars,
          ),
          const SizedBox(height: 12),

          const Text(
            'GENRE TAG',
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: 10,
              fontWeight: FontWeight.w900,
              color: Color(0xFFF5DEB3),
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: _kGenreTags.map((String tag) {
              final bool selected = tag == _selectedGenre;
              return GestureDetector(
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() => _selectedGenre = tag);
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: selected
                        ? const Color(0xFF0CB6D4)
                        : const Color(0xFF141B2D),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: selected
                          ? const Color(0xFFF5DEB3)
                          : const Color(0xFF334155),
                    ),
                  ),
                  child: Text(
                    tag,
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                      color:
                          selected ? const Color(0xFF07090E) : Colors.white,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 12),

          _buildTextField(
            controller: _setupLineController,
            label: 'CO-STAR SETUP LINE (OPTIONAL)',
            hint: 'e.g., "Security is locked outside—why is the statue in your backpack?"',
            maxLength: CustomScriptSafetyGuard.kMaxSetupLineChars,
            maxLines: 2,
          ),
          const SizedBox(height: 12),

          _buildTextField(
            controller: _actorScriptController,
            label: 'ACTOR SCRIPT (TELEPROMPTER-CAPPED · 30s FIT)',
            hint:
                'Write punchy 30-second dialogue with dramatic pauses, beats, and a killer final line...',
            maxLength: CustomScriptSafetyGuard.kMaxActorScriptChars,
            maxLines: 5,
          ),
          const SizedBox(height: 12),

          _buildTextField(
            controller: _curveballController,
            label: '15-SECOND CURVEBALL',
            hint: 'e.g., Suddenly pretend the backpack started meowing loudly!',
            maxLength: CustomScriptSafetyGuard.kMaxCurveballChars,
            maxLines: 2,
          ),

          if (_validationError != null) ...<Widget>[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0x2AE11342),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFE11342)),
              ),
              child: Text(
                '⚠ $_validationError',
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 10.5,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFFFCA5A5),
                ),
              ),
            ),
          ],

          const SizedBox(height: 14),
          SizedBox(
            height: 52,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFFFD700),
                foregroundColor: const Color(0xFF07090E),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: const BorderSide(color: Color(0xFF05070B), width: 2.2),
                ),
              ),
              onPressed: () => unawaited(_saveCurrentDraft()),
              icon: const Icon(Icons.save_rounded),
              label: Text(
                _editingScriptId != null
                    ? 'UPDATE CUSTOM SCRIPT'
                    : 'SAVE TO MY SCRIPTS',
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
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required int maxLength,
    int maxLines = 1,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          label,
          style: const TextStyle(
            fontFamily: 'monospace',
            fontSize: 10,
            fontWeight: FontWeight.w900,
            color: Color(0xFFF5DEB3),
          ),
        ),
        const SizedBox(height: 5),
        TextField(
          controller: controller,
          maxLength: maxLength,
          maxLines: maxLines,
          style: const TextStyle(
            fontSize: 13,
            color: Colors.white,
            fontWeight: FontWeight.w600,
          ),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: const TextStyle(
              fontSize: 12,
              color: Color(0xFF64748B),
            ),
            filled: true,
            fillColor: const Color(0xFF07090E),
            counterStyle: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 9.5,
              color: Color(0xFF94A3B8),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFF334155)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFF0CB6D4), width: 1.8),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSavedScriptsLibrary() {
    if (_isLoading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 32),
        child: Center(
          child: CircularProgressIndicator(color: Color(0xFFFFD700)),
        ),
      );
    }
    if (_savedScripts.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: const Color(0xFF0D111C),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFF334155)),
        ),
        child: Column(
          children: <Widget>[
            const Icon(
              Icons.auto_stories_rounded,
              color: Color(0xFFFFD700),
              size: 40,
            ),
            const SizedBox(height: 10),
            const Text(
              'YOUR WRITER\'S ROOM PORTFOLIO IS EMPTY',
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 12,
                fontWeight: FontWeight.w900,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Craft your own 30-second parody scripts with custom Co-Star setup lines and 15-second Curveballs, then play them solo or host them in any 6-digit room!',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                color: Color(0xFF94A3B8),
                height: 1.4,
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              height: 48,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0CB6D4),
                  foregroundColor: const Color(0xFF07090E),
                ),
                onPressed: () => setState(() => _activeTab = 0),
                icon: const Icon(Icons.edit_note_rounded),
                label: const Text(
                  'WRITE YOUR FIRST SCRIPT',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: _savedScripts.map((CustomParodyScript script) {
        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFF0D111C),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: const Color(0xFF0CB6D4).withValues(alpha: 0.75),
              width: 1.8,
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
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0x260CB6D4),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFF0CB6D4)),
                    ),
                    child: Text(
                      script.genreTag.toUpperCase(),
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 9.2,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFF0CB6D4),
                      ),
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: 'Edit script',
                    icon: const Icon(
                      Icons.edit_rounded,
                      size: 19,
                      color: Color(0xFFF5DEB3),
                    ),
                    onPressed: () => _loadIntoEditor(script),
                  ),
                  IconButton(
                    tooltip: 'Delete script',
                    icon: const Icon(
                      Icons.delete_outline_rounded,
                      size: 19,
                      color: Color(0xFFE11342),
                    ),
                    onPressed: () async {
                      final updated = await CustomSceneRepository.instance
                          .deleteScript(script.id);
                      if (!mounted) return;
                      setState(() => _savedScripts = updated);
                    },
                  ),
                ],
              ),
              Text(
                script.title.toUpperCase(),
                style: GoogleFonts.cinzel(
                  fontSize: 17,
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                ),
              ),
              if (script.coStarSetupLine.isNotEmpty) ...<Widget>[
                const SizedBox(height: 4),
                Text(
                  'CO-STAR: "${script.coStarSetupLine}"',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontStyle: FontStyle.italic,
                    color: Color(0xFFF5DEB3),
                  ),
                ),
              ],
              const SizedBox(height: 6),
              Text(
                script.actorScript,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12.2,
                  color: Color(0xFFCBD5E1),
                  height: 1.35,
                ),
              ),
              if (script.curveball15Sec.isNotEmpty) ...<Widget>[
                const SizedBox(height: 6),
                Text(
                  '⚡ 15s CURVEBALL: ${script.curveball15Sec}',
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFFF59E0B),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Row(
                children: <Widget>[
                  Expanded(
                    child: SizedBox(
                      height: 46,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFFFD700),
                          foregroundColor: const Color(0xFF07090E),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(11),
                          ),
                        ),
                        onPressed: () => _playScriptSolo(script),
                        icon: const Icon(Icons.videocam_rounded, size: 18),
                        label: const FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            'PLAY SOLO',
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 11,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: SizedBox(
                      height: 46,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF0CB6D4),
                          side: const BorderSide(
                            color: Color(0xFF0CB6D4),
                            width: 1.6,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(11),
                          ),
                        ),
                        onPressed: () => _shareScriptInSixDigitRoom(script),
                        icon: const Icon(Icons.groups_rounded, size: 18),
                        label: const FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            '6-DIGIT ROOM',
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 11,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      }).toList(),
    );
  }
}
