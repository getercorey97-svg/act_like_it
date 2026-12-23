import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../main.dart';
import 'edge_session_auth.dart';

/// Configurable thinking depth for ACT LIKE IT™ AI judging and script synthesis.
///
/// MANDATORY FLOOR: Strictly enforces at least `MEDIUM` reasoning across all
/// primary and backup providers (`LOW` and `OFF` are intentionally excluded).
enum AiThinkingDepth {
  medium('MEDIUM', 'medium'),
  high('HIGH', 'high');

  final String geminiLevel;
  final String groqReasoningEffort;

  const AiThinkingDepth(this.geminiLevel, this.groqReasoningEffort);
}

/// Thrown when all configured cloud AI tiers (Edge Proxy, Gemini, Groq, OpenRouter)
/// are unavailable, in cooldown, or exhausted so callers seamlessly run Tier 4
/// deterministic on-device local biometric/acoustic scoring.
class AiRouterExhaustedException implements Exception {
  final String message;

  const AiRouterExhaustedException(this.message);

  @override
  String toString() => 'AiRouterExhaustedException: $message';
}

/// Immutable per-provider readiness & circuit-breaker telemetry snapshot.
@immutable
class AiProviderStatus {
  final String id;
  final String label;
  final bool configured;
  final bool inCooldown;
  final int cooldownRemainingSeconds;
  final String? lastError;
  final String? lastModelUsed;

  const AiProviderStatus({
    required this.id,
    required this.label,
    required this.configured,
    required this.inCooldown,
    required this.cooldownRemainingSeconds,
    this.lastError,
    this.lastModelUsed,
  });

  String get readinessTag {
    if (!configured) return 'MISSING';
    if (inCooldown) return 'COOLDOWN';
    return 'READY';
  }
}

/// Standardized structured response returned by `AiFailoverRouter`.
@immutable
class AiRouterResponse {
  final Map<String, dynamic> json;
  final String rawText;
  final String providerName;
  final String modelUsed;
  final String thinkingLevel;

  const AiRouterResponse({
    required this.json,
    required this.rawText,
    required this.providerName,
    required this.modelUsed,
    required this.thinkingLevel,
  });
}

/// Top-level isolate helper: strips `<think>...</think>` blocks, removes Markdown
/// code fences, isolates the outer JSON object, cleans trailing commas, and parses
/// into a `Map<String, dynamic>` off the UI thread.
Map<String, dynamic> _stripThoughtAndDecodeJsonInIsolate(String raw) {
  var cleaned = raw
      .replaceAll(
        RegExp(r'<think>[\s\S]*?</think>', caseSensitive: false),
        '',
      )
      .trim();

  final fencedMatch = RegExp(
    r'```(?:json)?\s*([\s\S]*?)\s*```',
    caseSensitive: false,
  ).firstMatch(cleaned);
  if (fencedMatch != null && fencedMatch.group(1) != null) {
    cleaned = fencedMatch.group(1)!.trim();
  } else {
    cleaned = cleaned
        .replaceAll(RegExp(r'```(?:json)?', caseSensitive: false), '')
        .replaceAll('```', '')
        .trim();
  }

  final firstBrace = cleaned.indexOf('{');
  final lastBrace = cleaned.lastIndexOf('}');
  if (firstBrace >= 0 && lastBrace > firstBrace) {
    cleaned = cleaned.substring(firstBrace, lastBrace + 1);
  }
  cleaned = cleaned.replaceAllMapped(
    RegExp(r',\s*([}\]])'),
    (match) => match.group(1)!,
  );

  final decoded = jsonDecode(cleaned);
  if (decoded is Map) {
    return Map<String, dynamic>.from(decoded);
  }
  throw const FormatException('AI response did not decode to a JSON object.');
}

/// Top-level isolate helper: parses a Gemini `v1beta` REST envelope while
/// explicitly skipping every internal thought part (`part['thought'] == true`).
Map<String, dynamic> _parseGeminiRestResponseInIsolate(String responseBody) {
  final envelope = jsonDecode(responseBody);
  if (envelope is! Map) {
    throw const FormatException('Gemini v1beta envelope was not a JSON object.');
  }
  final candidates = envelope['candidates'];
  if (candidates is! List || candidates.isEmpty) {
    throw const FormatException('Gemini v1beta response contained no candidates.');
  }
  final firstCandidate = candidates.first;
  if (firstCandidate is! Map) {
    throw const FormatException('Gemini candidate entry was malformed.');
  }
  final content = firstCandidate['content'];
  if (content is! Map) {
    throw const FormatException('Gemini candidate contained no content object.');
  }
  final parts = content['parts'];
  if (parts is! List || parts.isEmpty) {
    throw const FormatException('Gemini content contained no parts.');
  }

  final buffer = StringBuffer();
  for (final dynamic rawPart in parts) {
    if (rawPart is! Map) continue;
    // CRITICAL Gemini 3.x Thinking Model Guard:
    // Never include internal chain-of-thought parts in final JSON extraction.
    if (rawPart['thought'] == true) continue;
    final dynamic text = rawPart['text'];
    if (text is String && text.trim().isNotEmpty) {
      if (buffer.isNotEmpty) buffer.writeln();
      buffer.write(text);
    }
  }
  final extracted = buffer.toString().trim();
  if (extracted.isEmpty) {
    throw const FormatException('Gemini response contained no non-thought text.');
  }
  return _stripThoughtAndDecodeJsonInIsolate(extracted);
}

/// Top-level isolate helper: parses an OpenAI-compatible response envelope
/// (Groq Cloud & OpenRouter), stripping `<think>...</think>` reasoning blocks
/// before extracting and decoding JSON.
Map<String, dynamic> _parseOpenAiCompatibleEnvelopeInIsolate(
  String responseBody,
) {
  final envelope = jsonDecode(responseBody);
  if (envelope is! Map) {
    throw const FormatException('Chat completion envelope was not a JSON object.');
  }
  final choices = envelope['choices'];
  if (choices is! List || choices.isEmpty) {
    throw const FormatException('Chat completion contained no choices.');
  }
  final firstChoice = choices.first;
  if (firstChoice is! Map) {
    throw const FormatException('Chat completion choice was malformed.');
  }
  final message = firstChoice['message'];
  if (message is! Map) {
    throw const FormatException('Chat completion choice contained no message.');
  }

  final dynamic content = message['content'];
  String extracted = '';
  if (content is String) {
    extracted = content;
  } else if (content is List) {
    final buf = StringBuffer();
    for (final dynamic part in content) {
      if (part is Map && part['type'] == 'text' && part['text'] is String) {
        if (buf.isNotEmpty) buf.writeln();
        buf.write(part['text'] as String);
      }
    }
    extracted = buf.toString();
  }

  if (extracted.trim().isEmpty) {
    throw const FormatException('Chat completion message content was empty.');
  }
  return _stripThoughtAndDecodeJsonInIsolate(extracted);
}

/// 100% Free-Tier Multi-API AI Failover Router & Smart Circuit Breaker (Nov 2026).
///
/// 4-Tier Cascade locked to minimum `MEDIUM` thinking/reasoning depth:
/// - Tier 0 (Optional): Supabase Edge Proxy `ai-judge-proxy` when `USE_AI_EDGE_PROXY=true`
/// - Tier 1 (Primary): Google Gemini Developer API (`GEMINI_API_KEY`, then `GEMINI_API_KEY_BACKUP`)
///   Models: `gemini-3.5-flash-lite` (primary), `gemini-3.6-flash` (secondary)
/// - Tier 2 (Primary Backup): Groq Cloud (`GROQ_API_KEY`)
///   Step 2A: Whisper STT (`whisper-large-v3-turbo` -> `whisper-large-v3`)
///   Step 2B: Multimodal (`qwen/qwen3.8-27b`) -> TPM/Vision step-down (`openai/gpt-oss-120b` -> `openai/gpt-oss-20b`)
/// - Tier 3 (Tertiary Safety Net): OpenRouter `:free` (`OPENROUTER_API_KEY`)
///   Models: `google/gemma-4-26b-a4b-it:free`, `google/gemma-4-31b-it:free`, `openrouter/free`
/// - Tier 4: Throws `AiRouterExhaustedException` so callers execute local biometric/acoustic fallback.
class AiFailoverRouter extends ChangeNotifier {
  AiFailoverRouter._internal();

  static final AiFailoverRouter instance = AiFailoverRouter._internal();

  // ---------------------------------------------------------------------------
  // LIVE-VERIFIED DEC 2026 MODEL CHAINS (ZERO RETIRED MODELS)
  // ---------------------------------------------------------------------------
  static const List<String> kGeminiModels = <String>[
    'gemini-3.5-flash-lite',
    'gemini-3.6-flash',
  ];

  static const List<String> kGroqWhisperModels = <String>[
    'whisper-large-v3-turbo',
    'whisper-large-v3',
  ];

  static const String kGroqMultimodalPrimaryModel = 'qwen/qwen3.8-27b';

  static const List<String> kGroqTextStepDownModels = <String>[
    'openai/gpt-oss-120b',
    'openai/gpt-oss-20b',
  ];

  static const List<String> kOpenRouterFreeModels = <String>[
    'google/gemma-4-26b-a4b-it:free',
    'google/gemma-4-31b-it:free',
    'openrouter/free',
  ];

  static const List<String> kOpenRouterTextModels = <String>[
    'openrouter/free',
    'google/gemma-4-26b-a4b-it:free',
    'google/gemma-4-31b-it:free',
  ];

  static const Duration kUpstreamHttpTimeout = Duration(seconds: 30);
  static const Duration kGroqWhisperTimeout = Duration(seconds: 12);
  static const Duration kRpmCooldownDuration = Duration(seconds: 60);
  static const Duration kRpdCooldownDuration = Duration(minutes: 15);
  static const int kMaxOutputTokens = 4096;

  @visibleForTesting
  static Map<String, dynamic> parseStructuredPayloadForTest(String raw) =>
      _stripThoughtAndDecodeJsonInIsolate(raw);

  @visibleForTesting
  static Map<String, dynamic> parseGeminiEnvelopeForTest(String responseBody) =>
      _parseGeminiRestResponseInIsolate(responseBody);

  @visibleForTesting
  static Map<String, dynamic> parseOpenAiEnvelopeForTest(String responseBody) =>
      _parseOpenAiCompatibleEnvelopeInIsolate(responseBody);

  static const String _kGeminiBaseUrl =
      'https://generativelanguage.googleapis.com/v1beta/models';
  static const String _kGroqTranscriptionsUrl =
      'https://api.groq.com/openai/v1/audio/transcriptions';
  static const String _kGroqChatCompletionsUrl =
      'https://api.groq.com/openai/v1/chat/completions';
  static const String _kOpenRouterChatCompletionsUrl =
      'https://openrouter.ai/api/v1/chat/completions';

  // ---------------------------------------------------------------------------
  // COMPILE-TIME ENVIRONMENT KEYS (DUAL PLAIN + VITE_ FALLBACK)
  // ---------------------------------------------------------------------------
  static const String _envGeminiPrimary = String.fromEnvironment(
    'GEMINI_API_KEY',
    defaultValue: '',
  );
  static const String _envViteGeminiPrimary = String.fromEnvironment(
    'VITE_GEMINI_API_KEY',
    defaultValue: '',
  );
  static const String _envGeminiBackup = String.fromEnvironment(
    'GEMINI_API_KEY_BACKUP',
    defaultValue: '',
  );
  static const String _envViteGeminiBackup = String.fromEnvironment(
    'VITE_GEMINI_API_KEY_BACKUP',
    defaultValue: '',
  );
  static const String _envGroqKey = String.fromEnvironment(
    'GROQ_API_KEY',
    defaultValue: '',
  );
  static const String _envViteGroqKey = String.fromEnvironment(
    'VITE_GROQ_API_KEY',
    defaultValue: '',
  );
  static const String _envOpenRouterKey = String.fromEnvironment(
    'OPENROUTER_API_KEY',
    defaultValue: '',
  );
  static const String _envViteOpenRouterKey = String.fromEnvironment(
    'VITE_OPENROUTER_API_KEY',
    defaultValue: '',
  );
  static const bool useAiEdgeProxy = bool.fromEnvironment(
    'USE_AI_EDGE_PROXY',
    defaultValue: false,
  );

  static String _cleanEnv(String raw) {
    final trimmed = raw.trim();
    if (trimmed.length >= 2 &&
        ((trimmed.startsWith('"') && trimmed.endsWith('"')) ||
            (trimmed.startsWith("'") && trimmed.endsWith("'")))) {
      return trimmed.substring(1, trimmed.length - 1).trim();
    }
    return trimmed;
  }

  String get _resolvedGeminiPrimaryKey {
    final runtimeKey = _cleanEnv(AppConfig.geminiApiKey);
    if (runtimeKey.isNotEmpty) return runtimeKey;
    final plain = _cleanEnv(_envGeminiPrimary);
    if (plain.isNotEmpty) return plain;
    return _cleanEnv(_envViteGeminiPrimary);
  }

  String get _resolvedGeminiBackupKey {
    final plain = _cleanEnv(_envGeminiBackup);
    if (plain.isNotEmpty) return plain;
    return _cleanEnv(_envViteGeminiBackup);
  }

  String get _resolvedGroqKey {
    final plain = _cleanEnv(_envGroqKey);
    if (plain.isNotEmpty) return plain;
    return _cleanEnv(_envViteGroqKey);
  }

  String get _resolvedOpenRouterKey {
    final plain = _cleanEnv(_envOpenRouterKey);
    if (plain.isNotEmpty) return plain;
    return _cleanEnv(_envViteOpenRouterKey);
  }

  // ---------------------------------------------------------------------------
  // LIVE CIRCUIT-BREAKER & TELEMETRY STATE
  // ---------------------------------------------------------------------------
  AiThinkingDepth _thinkingDepth = AiThinkingDepth.medium;
  bool simulatePrimaryQuotaExhausted = false;

  final Map<String, DateTime?> _cooldownUntilByProvider = <String, DateTime?>{
    'GEMINI': null,
    'GEMINI-BACKUP': null,
    'GROQ': null,
    'OPENROUTER': null,
  };
  final Map<String, String?> _lastErrorByProvider = <String, String?>{};
  final Map<String, String?> _lastModelByProvider = <String, String?>{};

  String _activeProviderName = 'GEMINI';
  String _activeModelUsed = kGeminiModels.first;
  String? _lastFailoverReason;
  int? _lastHttpStatusCode;
  String? _lastCloudErrorSummary;

  AiThinkingDepth get thinkingDepth => _thinkingDepth;
  String get activeThinkingDepthLabel => _thinkingDepth.geminiLevel;
  String get activeModelUsed => _activeModelUsed;
  String? get lastFailoverReason => _lastFailoverReason;
  int? get lastHttpStatusCode => _lastHttpStatusCode;
  String? get lastCloudErrorSummary => _lastCloudErrorSummary;

  bool get hasPrimaryGeminiConfigured =>
      _resolvedGeminiPrimaryKey.isNotEmpty ||
      _resolvedGeminiBackupKey.isNotEmpty;
  bool get hasBackupGeminiConfigured => _resolvedGeminiBackupKey.isNotEmpty;
  bool get hasGroqConfigured => _resolvedGroqKey.isNotEmpty;
  bool get hasOpenRouterConfigured => _resolvedOpenRouterKey.isNotEmpty;
  bool get hasCloudFailoverConfigured =>
      hasGroqConfigured || hasOpenRouterConfigured || hasBackupGeminiConfigured;

  bool get hasAnyCloudKeyConfigured =>
      useAiEdgeProxy ||
      hasPrimaryGeminiConfigured ||
      hasGroqConfigured ||
      hasOpenRouterConfigured;

  bool isProviderInCooldown(String providerKey) {
    if (providerKey == 'GEMINI' && simulatePrimaryQuotaExhausted) {
      return true;
    }
    final until = _cooldownUntilByProvider[providerKey];
    if (until == null) return false;
    if (DateTime.now().toUtc().isAfter(until)) {
      _cooldownUntilByProvider[providerKey] = null;
      return false;
    }
    return true;
  }

  int cooldownRemainingSecondsFor(String providerKey) {
    if (providerKey == 'GEMINI' && simulatePrimaryQuotaExhausted) {
      return 60;
    }
    final until = _cooldownUntilByProvider[providerKey];
    if (until == null) return 0;
    final diff = until.difference(DateTime.now().toUtc()).inSeconds;
    return diff > 0 ? diff : 0;
  }

  bool get isPrimaryGeminiInCooldown =>
      simulatePrimaryQuotaExhausted ||
      (isProviderInCooldown('GEMINI') &&
          (!hasBackupGeminiConfigured ||
              isProviderInCooldown('GEMINI-BACKUP')));

  /// Current active provider label (`GEMINI`, `GEMINI-BACKUP`, `GROQ`, `OPENROUTER`, `LOCAL`).
  String get activeProviderName {
    if (simulatePrimaryQuotaExhausted || isPrimaryGeminiInCooldown) {
      if (hasGroqConfigured && !isProviderInCooldown('GROQ')) {
        return 'GROQ';
      }
      if (hasOpenRouterConfigured && !isProviderInCooldown('OPENROUTER')) {
        return 'OPENROUTER';
      }
      return _activeProviderName == 'GROQ' ||
              _activeProviderName == 'OPENROUTER'
          ? _activeProviderName
          : 'LOCAL';
    }
    if (!hasPrimaryGeminiConfigured) {
      if (hasGroqConfigured && !isProviderInCooldown('GROQ')) return 'GROQ';
      if (hasOpenRouterConfigured && !isProviderInCooldown('OPENROUTER')) {
        return 'OPENROUTER';
      }
      return useAiEdgeProxy ? 'GEMINI' : 'LOCAL';
    }
    return _activeProviderName;
  }

  bool get isUsingFailover {
    final active = activeProviderName;
    return active == 'GROQ' ||
        active == 'OPENROUTER' ||
        active == 'GEMINI-BACKUP' ||
        simulatePrimaryQuotaExhausted ||
        isPrimaryGeminiInCooldown;
  }

  /// Snapshot of all cloud provider statuses for System Health & Founder Command Dashboard.
  Map<String, AiProviderStatus> get providerStatuses {
    AiProviderStatus buildStatus(
      String key,
      String label,
      bool configured,
    ) {
      final inCd = configured && isProviderInCooldown(key);
      return AiProviderStatus(
        id: key,
        label: label,
        configured: configured,
        inCooldown: inCd,
        cooldownRemainingSeconds: inCd ? cooldownRemainingSecondsFor(key) : 0,
        lastError: _lastErrorByProvider[key],
        lastModelUsed: _lastModelByProvider[key],
      );
    }

    return <String, AiProviderStatus>{
      'GEMINI': buildStatus(
        'GEMINI',
        'PRIMARY GEMINI',
        _resolvedGeminiPrimaryKey.isNotEmpty || useAiEdgeProxy,
      ),
      'GEMINI-BACKUP': buildStatus(
        'GEMINI-BACKUP',
        'GEMINI BACKUP KEY',
        _resolvedGeminiBackupKey.isNotEmpty,
      ),
      'GROQ': buildStatus(
        'GROQ',
        'BACKUP GROQ',
        _resolvedGroqKey.isNotEmpty,
      ),
      'OPENROUTER': buildStatus(
        'OPENROUTER',
        'TIER 3 OPENROUTER',
        _resolvedOpenRouterKey.isNotEmpty,
      ),
    };
  }

  void setThinkingDepth(AiThinkingDepth depth) {
    if (_thinkingDepth == depth) return;
    _thinkingDepth = depth;
    notifyListeners();
  }

  void setSimulatePrimaryQuotaExhausted(bool enabled) {
    if (simulatePrimaryQuotaExhausted == enabled) return;
    simulatePrimaryQuotaExhausted = enabled;
    if (enabled) {
      _lastFailoverReason =
          'Founder QA simulated HTTP 429 primary quota exhaustion.';
      if (hasGroqConfigured) {
        _activeProviderName = 'GROQ';
        _activeModelUsed = kGroqMultimodalPrimaryModel;
      } else if (hasOpenRouterConfigured) {
        _activeProviderName = 'OPENROUTER';
        _activeModelUsed = kOpenRouterFreeModels.first;
      } else {
        _activeProviderName = 'LOCAL';
        _activeModelUsed = 'on-device-biometric';
      }
    } else {
      _cooldownUntilByProvider['GEMINI'] = null;
      _lastFailoverReason = null;
      if (hasPrimaryGeminiConfigured) {
        _activeProviderName = 'GEMINI';
        _activeModelUsed = kGeminiModels.first;
      }
    }
    notifyListeners();
  }

  void resetCooldowns() {
    for (final key in _cooldownUntilByProvider.keys) {
      _cooldownUntilByProvider[key] = null;
    }
    _lastErrorByProvider.clear();
    _lastFailoverReason = null;
    _lastHttpStatusCode = null;
    _lastCloudErrorSummary = null;
    simulatePrimaryQuotaExhausted = false;
    if (hasPrimaryGeminiConfigured || useAiEdgeProxy) {
      _activeProviderName = 'GEMINI';
      _activeModelUsed = kGeminiModels.first;
    } else if (hasGroqConfigured) {
      _activeProviderName = 'GROQ';
      _activeModelUsed = kGroqMultimodalPrimaryModel;
    } else if (hasOpenRouterConfigured) {
      _activeProviderName = 'OPENROUTER';
      _activeModelUsed = kOpenRouterFreeModels.first;
    } else {
      _activeProviderName = 'LOCAL';
      _activeModelUsed = 'on-device-biometric';
    }
    notifyListeners();
  }

  /// Lightweight live reachability probe against the primary Dec-2026 Gemini
  /// model endpoint (`gemini-3.5-flash-lite`) for honest Studio Telemetry.
  Future<({bool ok, int? statusCode, String model, String message})>
      probeGeminiEndpoint() async {
    final String primaryModel = kGeminiModels.first;
    final String apiKey = _resolvedGeminiPrimaryKey.isNotEmpty
        ? _resolvedGeminiPrimaryKey
        : _resolvedGeminiBackupKey;
    if (apiKey.isEmpty) {
      if (useAiEdgeProxy) {
        return (
          ok: _lastHttpStatusCode == null ||
              (_lastHttpStatusCode! >= 200 && _lastHttpStatusCode! < 300),
          statusCode: _lastHttpStatusCode,
          model: primaryModel,
          message: _lastCloudErrorSummary ??
              'Server Edge Proxy configured ($primaryModel)',
        );
      }
      return (
        ok: false,
        statusCode: null,
        model: primaryModel,
        message: 'GEMINI_API_KEY missing in build',
      );
    }

    try {
      final uri = Uri.parse('$_kGeminiBaseUrl/$primaryModel');
      final response = await http
          .get(
            uri,
            headers: <String, String>{
              'x-goog-api-key': apiKey,
            },
          )
          .timeout(const Duration(seconds: 5));
      if (response.statusCode >= 200 && response.statusCode < 300) {
        _lastHttpStatusCode = response.statusCode;
        _lastCloudErrorSummary = null;
        return (
          ok: true,
          statusCode: response.statusCode,
          model: primaryModel,
          message: '$primaryModel reachable (HTTP ${response.statusCode})',
        );
      }
      final String detail = _extractConciseApiError(response.body);
      final String summary = detail.isNotEmpty
          ? 'HTTP ${response.statusCode} ($primaryModel): $detail'
          : 'HTTP ${response.statusCode} ($primaryModel)';
      _lastHttpStatusCode = response.statusCode;
      _lastCloudErrorSummary = summary;
      _lastErrorByProvider['GEMINI'] = summary;
      notifyListeners();
      return (
        ok: false,
        statusCode: response.statusCode,
        model: primaryModel,
        message: summary,
      );
    } on TimeoutException {
      final String summary = 'HTTP 504 ($primaryModel): Reachability timeout';
      _lastHttpStatusCode = 504;
      _lastCloudErrorSummary = summary;
      notifyListeners();
      return (
        ok: false,
        statusCode: 504,
        model: primaryModel,
        message: summary,
      );
    } catch (e) {
      final String summary = 'Network error ($primaryModel): ${_safeErrSummary(e)}';
      _lastCloudErrorSummary = summary;
      return (
        ok: false,
        statusCode: _lastHttpStatusCode,
        model: primaryModel,
        message: summary,
      );
    }
  }

  // ---------------------------------------------------------------------------
  // PUBLIC ENTRY POINTS (STRUCTURED MULTIMODAL JSON + TEXT/JSON WRITER'S ROOM)
  // ---------------------------------------------------------------------------

  /// Primary multimodal structured JSON call for TriModalJudgingEngine & OfflineManager.
  Future<AiRouterResponse> generateStructuredJson({
    required String promptText,
    String? systemInstruction,
    List<Uint8List> jpegKeyframes = const <Uint8List>[],
    Uint8List? takeAudioBytes,
    String takeAudioMimeType = 'audio/mp4',
    List<({String mimeType, Uint8List bytes})> extraInlineMedia =
        const <({String mimeType, Uint8List bytes})>[],
    AiThinkingDepth? thinkingDepthOverride,
    String? explicitGeminiApiKey,
  }) async {
    return _executeCascade(
      promptText: promptText,
      systemInstruction: systemInstruction,
      jpegKeyframes: jpegKeyframes,
      takeAudioBytes: takeAudioBytes,
      takeAudioMimeType: takeAudioMimeType,
      extraInlineMedia: extraInlineMedia,
      textOnly: false,
      thinkingDepth: thinkingDepthOverride ?? _thinkingDepth,
      explicitGeminiApiKey: explicitGeminiApiKey,
    );
  }

  /// Text-only JSON/text synthesis call (e.g. "The Writer's Room" custom scripts)
  /// using Gemini -> Groq `openai/gpt-oss-120b` -> `openai/gpt-oss-20b` -> OpenRouter `:free`.
  Future<AiRouterResponse> generateTextOrJson({
    required String promptText,
    String? systemInstruction,
    AiThinkingDepth? thinkingDepthOverride,
  }) async {
    return _executeCascade(
      promptText: promptText,
      systemInstruction: systemInstruction,
      jpegKeyframes: const <Uint8List>[],
      takeAudioBytes: null,
      takeAudioMimeType: 'audio/mp4',
      extraInlineMedia: const <({String mimeType, Uint8List bytes})>[],
      textOnly: true,
      thinkingDepth: thinkingDepthOverride ?? _thinkingDepth,
    );
  }

  // ---------------------------------------------------------------------------
  // CORE 4-TIER CASCADE ENGINE
  // ---------------------------------------------------------------------------
  Future<AiRouterResponse> _executeCascade({
    required String promptText,
    String? systemInstruction,
    required List<Uint8List> jpegKeyframes,
    required Uint8List? takeAudioBytes,
    required String takeAudioMimeType,
    required List<({String mimeType, Uint8List bytes})> extraInlineMedia,
    required bool textOnly,
    required AiThinkingDepth thinkingDepth,
    String? explicitGeminiApiKey,
  }) async {
    final List<String> failureTrace = <String>[];

    // -------------------------------------------------------------------------
    // TIER 0 (OPTIONAL): SUPABASE EDGE FUNCTION PROXY (`USE_AI_EDGE_PROXY=true`)
    // -------------------------------------------------------------------------
    if (useAiEdgeProxy && !simulatePrimaryQuotaExhausted) {
      try {
        final proxyResult = await _callSupabaseEdgeProxy(
          promptText: promptText,
          systemInstruction: systemInstruction,
          jpegKeyframes: jpegKeyframes,
          takeAudioBytes: takeAudioBytes,
          takeAudioMimeType: takeAudioMimeType,
          textOnly: textOnly,
          thinkingDepth: thinkingDepth,
        );
        _recordSuccess(
          providerName: proxyResult.providerName,
          modelUsed: proxyResult.modelUsed,
          failoverReason: proxyResult.providerName == 'GEMINI'
              ? null
              : 'Edge Proxy routed via ${proxyResult.providerName}',
        );
        return proxyResult;
      } catch (e) {
        failureTrace.add('EDGE_PROXY: ${_safeErrSummary(e)}');
      }
    }

    // -------------------------------------------------------------------------
    // TIER 1 (PRIMARY): GOOGLE GEMINI DEVELOPER API (PRIMARY + BACKUP KEY)
    // -------------------------------------------------------------------------
    final primaryKey = _cleanEnv(explicitGeminiApiKey ?? '').isNotEmpty
        ? _cleanEnv(explicitGeminiApiKey!)
        : _resolvedGeminiPrimaryKey;
    final backupKey = _resolvedGeminiBackupKey;

    final geminiSlots = <({String providerId, String key})>[
      if (primaryKey.isNotEmpty) (providerId: 'GEMINI', key: primaryKey),
      if (backupKey.isNotEmpty && backupKey != primaryKey)
        (providerId: 'GEMINI-BACKUP', key: backupKey),
    ];

    for (final slot in geminiSlots) {
      if (slot.providerId == 'GEMINI' && simulatePrimaryQuotaExhausted) {
        _tripCooldown(
          'GEMINI',
          statusCode: 429,
          responseBody: 'Simulated HTTP 429 RPM failover via Founder QA toggle',
        );
        failureTrace.add('GEMINI: Simulated 429 quota exhaustion');
        continue;
      }
      if (isProviderInCooldown(slot.providerId)) {
        failureTrace.add(
          '${slot.providerId}: In cooldown (${cooldownRemainingSecondsFor(slot.providerId)}s remaining)',
        );
        continue;
      }

      try {
        final geminiResult = await _callGeminiTier(
          providerId: slot.providerId,
          apiKey: slot.key,
          promptText: promptText,
          systemInstruction: systemInstruction,
          jpegKeyframes: jpegKeyframes,
          takeAudioBytes: takeAudioBytes,
          takeAudioMimeType: takeAudioMimeType,
          extraInlineMedia: extraInlineMedia,
          textOnly: textOnly,
          thinkingDepth: thinkingDepth,
        );
        _recordSuccess(
          providerName: slot.providerId,
          modelUsed: geminiResult.modelUsed,
          failoverReason: slot.providerId == 'GEMINI'
              ? null
              : 'Primary Gemini failed over to ${slot.providerId}',
        );
        return geminiResult;
      } catch (e) {
        failureTrace.add('${slot.providerId}: ${_safeErrSummary(e)}');
      }
    }

    // -------------------------------------------------------------------------
    // TIER 2 (PRIMARY BACKUP): GROQ CLOUD ($0 FREE TIER, NOV 2026 MODELS)
    // -------------------------------------------------------------------------
    final groqKey = _resolvedGroqKey;
    if (groqKey.isNotEmpty && !isProviderInCooldown('GROQ')) {
      try {
        final groqResult = await _callGroqTier(
          apiKey: groqKey,
          promptText: promptText,
          systemInstruction: systemInstruction,
          jpegKeyframes: jpegKeyframes,
          takeAudioBytes: takeAudioBytes,
          takeAudioMimeType: takeAudioMimeType,
          textOnly: textOnly,
          thinkingDepth: thinkingDepth,
        );
        _recordSuccess(
          providerName: 'GROQ',
          modelUsed: groqResult.modelUsed,
          failoverReason: failureTrace.isNotEmpty
              ? failureTrace.first
              : 'Primary Gemini unavailable — running on Groq Cloud',
        );
        return groqResult;
      } catch (e) {
        failureTrace.add('GROQ: ${_safeErrSummary(e)}');
      }
    } else if (groqKey.isEmpty) {
      failureTrace.add('GROQ: GROQ_API_KEY not configured');
    } else {
      failureTrace.add(
        'GROQ: In cooldown (${cooldownRemainingSecondsFor('GROQ')}s remaining)',
      );
    }

    // -------------------------------------------------------------------------
    // TIER 3 (TERTIARY SAFETY NET): OPENROUTER :FREE
    // -------------------------------------------------------------------------
    final openRouterKey = _resolvedOpenRouterKey;
    if (openRouterKey.isNotEmpty && !isProviderInCooldown('OPENROUTER')) {
      try {
        final openRouterResult = await _callOpenRouterTier(
          apiKey: openRouterKey,
          promptText: promptText,
          systemInstruction: systemInstruction,
          jpegKeyframes: jpegKeyframes,
          textOnly: textOnly,
          thinkingDepth: thinkingDepth,
        );
        _recordSuccess(
          providerName: 'OPENROUTER',
          modelUsed: openRouterResult.modelUsed,
          failoverReason: failureTrace.isNotEmpty
              ? failureTrace.first
              : 'Gemini & Groq unavailable — running on OpenRouter :free',
        );
        return openRouterResult;
      } catch (e) {
        failureTrace.add('OPENROUTER: ${_safeErrSummary(e)}');
      }
    } else if (openRouterKey.isEmpty) {
      failureTrace.add('OPENROUTER: OPENROUTER_API_KEY not configured');
    } else {
      failureTrace.add(
        'OPENROUTER: In cooldown (${cooldownRemainingSecondsFor('OPENROUTER')}s remaining)',
      );
    }

    // -------------------------------------------------------------------------
    // TIER 4: LOCAL DETERMINISTIC FALLBACK SIGNAL
    // -------------------------------------------------------------------------
    _activeProviderName = 'LOCAL';
    _activeModelUsed = 'on-device-biometric';
    _lastFailoverReason = failureTrace.isNotEmpty
        ? failureTrace.join(' | ')
        : 'All cloud AI providers unavailable.';
    notifyListeners();
    throw AiRouterExhaustedException(_lastFailoverReason!);
  }

  // ---------------------------------------------------------------------------
  // TIER 0: OPTIONAL SERVER-SIDE SUPABASE EDGE PROXY
  // ---------------------------------------------------------------------------
  Future<AiRouterResponse> _callSupabaseEdgeProxy({
    required String promptText,
    String? systemInstruction,
    required List<Uint8List> jpegKeyframes,
    required Uint8List? takeAudioBytes,
    required String takeAudioMimeType,
    required bool textOnly,
    required AiThinkingDepth thinkingDepth,
  }) async {
    final baseUrl = AppConfig.supabaseUrl.trim();
    final anonKey = AppConfig.supabaseAnonKey.trim();
    if (baseUrl.isEmpty || anonKey.isEmpty) {
      throw Exception('Supabase URL/Anon key missing for ai-judge-proxy.');
    }

    final uri = Uri.parse(
      '${baseUrl.endsWith('/') ? baseUrl.substring(0, baseUrl.length - 1) : baseUrl}/functions/v1/ai-judge-proxy',
    );

    final payload = <String, dynamic>{
      'promptText': promptText,
      if (systemInstruction != null && systemInstruction.trim().isNotEmpty)
        'systemInstruction': systemInstruction,
      'thinkingDepth': thinkingDepth.geminiLevel,
      'textOnly': textOnly,
      if (!textOnly && jpegKeyframes.isNotEmpty)
        'jpegKeyframesBase64': jpegKeyframes
            .where((b) => b.isNotEmpty)
            .take(6)
            .map(base64Encode)
            .toList(growable: false),
      if (!textOnly && takeAudioBytes != null && takeAudioBytes.isNotEmpty)
        'takeAudioBase64': base64Encode(takeAudioBytes),
      if (!textOnly && takeAudioBytes != null && takeAudioBytes.isNotEmpty)
        'takeAudioMimeType': takeAudioMimeType,
    };

    final authHeaders =
        await EdgeSessionAuth.instance.buildAuthorizedEdgeHeaders();
    final response = await http
        .post(
          uri,
          headers: authHeaders,
          body: jsonEncode(payload),
        )
        .timeout(kUpstreamHttpTimeout);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final detail = _extractConciseApiError(response.body);
      _lastHttpStatusCode = response.statusCode;
      _lastCloudErrorSummary = detail.isNotEmpty
          ? 'ai-judge-proxy HTTP ${response.statusCode}: $detail'
          : 'ai-judge-proxy HTTP ${response.statusCode}';
      throw Exception(_lastCloudErrorSummary);
    }

    final decodedEnvelope = jsonDecode(response.body);
    if (decodedEnvelope is! Map) {
      throw const FormatException('ai-judge-proxy returned non-object JSON.');
    }
    final dynamic data = decodedEnvelope['data'];
    if (data is! Map) {
      throw const FormatException('ai-judge-proxy missing data object.');
    }
    final provider = (decodedEnvelope['provider'] ?? 'GEMINI').toString();
    final model =
        (decodedEnvelope['model'] ?? kGeminiModels.first).toString();
    final level = (decodedEnvelope['thinkingLevel'] ??
            thinkingDepth.geminiLevel)
        .toString();

    return AiRouterResponse(
      json: Map<String, dynamic>.from(data),
      rawText: jsonEncode(data),
      providerName: provider,
      modelUsed: model,
      thinkingLevel: level,
    );
  }

  // ---------------------------------------------------------------------------
  // TIER 1: GOOGLE GEMINI DEVELOPER API (DIRECT HTTP, MIN MEDIUM THINKING)
  // ---------------------------------------------------------------------------
  Future<AiRouterResponse> _callGeminiTier({
    required String providerId,
    required String apiKey,
    required String promptText,
    String? systemInstruction,
    required List<Uint8List> jpegKeyframes,
    required Uint8List? takeAudioBytes,
    required String takeAudioMimeType,
    required List<({String mimeType, Uint8List bytes})> extraInlineMedia,
    required bool textOnly,
    required AiThinkingDepth thinkingDepth,
  }) async {
    final requestParts = <Map<String, dynamic>>[
      <String, dynamic>{'text': promptText},
    ];

    if (!textOnly) {
      if (takeAudioBytes != null &&
          takeAudioBytes.isNotEmpty &&
          takeAudioBytes.lengthInBytes <= 1536 * 1024) {
        requestParts.add(<String, dynamic>{
          'inlineData': <String, dynamic>{
            'mimeType': takeAudioMimeType,
            'data': base64Encode(takeAudioBytes),
          },
        });
      }
      for (final frame in jpegKeyframes.take(6)) {
        if (frame.isEmpty) continue;
        requestParts.add(<String, dynamic>{
          'inlineData': <String, dynamic>{
            'mimeType': 'image/jpeg',
            'data': base64Encode(frame),
          },
        });
      }
      for (final media in extraInlineMedia) {
        if (media.bytes.isEmpty) continue;
        requestParts.add(<String, dynamic>{
          'inlineData': <String, dynamic>{
            'mimeType': media.mimeType,
            'data': base64Encode(media.bytes),
          },
        });
      }
    }

    Object? lastError;
    bool hitQuotaOrServerError = false;
    int lastStatusCode = 0;
    String lastResponseBody = '';

    for (final model in kGeminiModels) {
      // CRITICAL GEMINI 3.8 FLASH & MEDIUM THINKING RULE:
      // Send ONLY responseMimeType, maxOutputTokens (4096), and thinkingConfig (MEDIUM/HIGH)
      // on Gemini 3.x thinking models (omitting unsupported candidate/penalty parameters).
      final Map<String, dynamic> generationConfig = <String, dynamic>{
        'responseMimeType': 'application/json',
        'maxOutputTokens': kMaxOutputTokens,
        if (model.startsWith('gemini-3.'))
          'thinkingConfig': <String, dynamic>{
            'thinkingLevel': thinkingDepth.geminiLevel,
          },
      };

      final payloadMap = <String, dynamic>{
        if (systemInstruction != null && systemInstruction.trim().isNotEmpty)
          'systemInstruction': <String, dynamic>{
            'parts': <Map<String, dynamic>>[
              <String, dynamic>{'text': systemInstruction},
            ],
          },
        'contents': <Map<String, dynamic>>[
          <String, dynamic>{
            'role': 'user',
            'parts': requestParts,
          },
        ],
        'generationConfig': generationConfig,
      };

      try {
        final uri = Uri.parse('$_kGeminiBaseUrl/$model:generateContent');
        final response = await http
            .post(
              uri,
              headers: <String, String>{
                'Content-Type': 'application/json; charset=utf-8',
                'x-goog-api-key': apiKey,
              },
              body: jsonEncode(payloadMap),
            )
            .timeout(kUpstreamHttpTimeout);

        if (response.statusCode >= 200 && response.statusCode < 300) {
          Map<String, dynamic> parsed;
          try {
            parsed = await compute(
              _parseGeminiRestResponseInIsolate,
              response.body,
            );
          } catch (_) {
            parsed = _parseGeminiRestResponseInIsolate(response.body);
          }
          if (parsed.isNotEmpty) {
            return AiRouterResponse(
              json: parsed,
              rawText: jsonEncode(parsed),
              providerName: providerId,
              modelUsed: model,
              thinkingLevel: thinkingDepth.geminiLevel,
            );
          }
          lastError = FormatException(
            'Gemini $model returned empty JSON object.',
          );
          continue;
        }

        lastStatusCode = response.statusCode;
        lastResponseBody = response.body;
        final String conciseReason = _extractConciseApiError(response.body);
        final String errSummary = conciseReason.isNotEmpty
            ? 'Gemini $model HTTP ${response.statusCode}: $conciseReason'
            : 'Gemini $model HTTP ${response.statusCode}';
        _lastHttpStatusCode = response.statusCode;
        _lastCloudErrorSummary = errSummary;
        _lastErrorByProvider[providerId] = errSummary;
        lastError = Exception(errSummary);

        if (_isFailoverStatusCode(response.statusCode)) {
          // 404 may only affect one model; keep cascading across remaining Gemini models
          if (response.statusCode == 404) {
            continue;
          }
          hitQuotaOrServerError = true;
          // On 402/403 key-wide failure or daily quota exhaustion, trip cooldown immediately
          if (response.statusCode == 402 ||
              response.statusCode == 403 ||
              _isDailyQuotaBody(response.body)) {
            break;
          }
        }
      } on TimeoutException catch (e) {
        hitQuotaOrServerError = true;
        lastStatusCode = 504;
        lastResponseBody = 'TimeoutException after 30s';
        _lastHttpStatusCode = 504;
        _lastCloudErrorSummary = 'Gemini $model HTTP 504: Request timed out (30s)';
        lastError = e;
      } catch (e) {
        hitQuotaOrServerError = true;
        lastStatusCode = 503;
        lastResponseBody = _safeErrSummary(e);
        _lastHttpStatusCode = 503;
        _lastCloudErrorSummary = 'Gemini $model HTTP 503: $lastResponseBody';
        lastError = e;
      }
    }

    if (hitQuotaOrServerError) {
      _tripCooldown(
        providerId,
        statusCode: lastStatusCode,
        responseBody: lastResponseBody,
      );
    }
    throw lastError ?? Exception('$providerId failed across all models.');
  }

  // ---------------------------------------------------------------------------
  // TIER 2: GROQ CLOUD ($0 FREE TIER — WHISPER STT + QWEN 3.8 / GPT-OSS)
  // ---------------------------------------------------------------------------
  Future<AiRouterResponse> _callGroqTier({
    required String apiKey,
    required String promptText,
    String? systemInstruction,
    required List<Uint8List> jpegKeyframes,
    required Uint8List? takeAudioBytes,
    required String takeAudioMimeType,
    required bool textOnly,
    required AiThinkingDepth thinkingDepth,
  }) async {
    // Step 2A: Optional Audio-to-Transcript Bridge via Whisper Large V3 Turbo
    String? whisperTranscriptBlock;
    if (!textOnly && takeAudioBytes != null && takeAudioBytes.isNotEmpty) {
      whisperTranscriptBlock = await _transcribeAudioWithGroqWhisper(
        apiKey: apiKey,
        audioBytes: takeAudioBytes,
        audioMimeType: takeAudioMimeType,
      );
    }

    final enrichedPrompt = whisperTranscriptBlock != null &&
            whisperTranscriptBlock.trim().isNotEmpty
        ? '$promptText\n\nVERBATIM AUDIO TRANSCRIPT (GROQ WHISPER STT BRIDGE):\n$whisperTranscriptBlock'
        : promptText;

    // Step 2B: Multimodal Vision + Telemetry Judging (`qwen/qwen3.8-27b`)
    // stepping down on TPM/vision limits to `openai/gpt-oss-120b` -> `openai/gpt-oss-20b`.
    final List<({String model, bool includeImages})> attempts = textOnly
        ? <({String model, bool includeImages})>[
            for (final m in kGroqTextStepDownModels)
              (model: m, includeImages: false),
          ]
        : <({String model, bool includeImages})>[
            (
              model: kGroqMultimodalPrimaryModel,
              includeImages: jpegKeyframes.isNotEmpty,
            ),
            for (final m in kGroqTextStepDownModels)
              (model: m, includeImages: false),
          ];

    Object? lastError;
    bool shouldTripCooldown = false;
    int lastStatusCode = 0;
    String lastResponseBody = '';

    for (final attempt in attempts) {
      final messages = <Map<String, dynamic>>[];
      if (systemInstruction != null && systemInstruction.trim().isNotEmpty) {
        messages.add(<String, dynamic>{
          'role': 'system',
          'content': systemInstruction,
        });
      }

      if (attempt.includeImages && jpegKeyframes.isNotEmpty) {
        final contentParts = <Map<String, dynamic>>[
          <String, dynamic>{'type': 'text', 'text': enrichedPrompt},
        ];
        for (final frame in jpegKeyframes.where((b) => b.isNotEmpty).take(4)) {
          contentParts.add(<String, dynamic>{
            'type': 'image_url',
            'image_url': <String, String>{
              'url': 'data:image/jpeg;base64,${base64Encode(frame)}',
            },
          });
        }
        messages.add(<String, dynamic>{
          'role': 'user',
          'content': contentParts,
        });
      } else {
        messages.add(<String, dynamic>{
          'role': 'user',
          'content': enrichedPrompt,
        });
      }

      final payload = <String, dynamic>{
        'model': attempt.model,
        'messages': messages,
        'response_format': <String, String>{'type': 'json_object'},
        'max_completion_tokens': kMaxOutputTokens,
        'reasoning_effort': thinkingDepth.groqReasoningEffort,
      };

      try {
        final response = await http
            .post(
              Uri.parse(_kGroqChatCompletionsUrl),
              headers: <String, String>{
                'Content-Type': 'application/json; charset=utf-8',
                'Authorization': 'Bearer $apiKey',
              },
              body: jsonEncode(payload),
            )
            .timeout(kUpstreamHttpTimeout);

        if (response.statusCode >= 200 && response.statusCode < 300) {
          Map<String, dynamic> parsed;
          try {
            parsed = await compute(
              _parseOpenAiCompatibleEnvelopeInIsolate,
              response.body,
            );
          } catch (_) {
            parsed = _parseOpenAiCompatibleEnvelopeInIsolate(response.body);
          }
          if (parsed.isNotEmpty) {
            return AiRouterResponse(
              json: parsed,
              rawText: jsonEncode(parsed),
              providerName: 'GROQ',
              modelUsed: attempt.model,
              thinkingLevel: thinkingDepth.geminiLevel,
            );
          }
          lastError = FormatException(
            'Groq ${attempt.model} returned empty JSON object.',
          );
          continue;
        }

        lastStatusCode = response.statusCode;
        lastResponseBody = response.body;
        lastError = Exception('Groq ${attempt.model} HTTP ${response.statusCode}');

        // TPM / payload / vision step-down: automatically continue to gpt-oss-120b -> gpt-oss-20b
        if (response.statusCode == 413 ||
            response.statusCode == 400 ||
            response.statusCode == 404 ||
            response.statusCode == 429) {
          if (response.statusCode == 429) {
            shouldTripCooldown = true;
          }
          continue;
        }
        if (_isFailoverStatusCode(response.statusCode)) {
          shouldTripCooldown = true;
          if (response.statusCode == 402 || response.statusCode == 403) {
            break;
          }
        }
      } on TimeoutException catch (e) {
        shouldTripCooldown = true;
        lastStatusCode = 504;
        lastResponseBody = 'Groq TimeoutException after 30s';
        lastError = e;
      } catch (e) {
        shouldTripCooldown = true;
        lastStatusCode = 503;
        lastResponseBody = _safeErrSummary(e);
        lastError = e;
      }
    }

    if (shouldTripCooldown) {
      _tripCooldown(
        'GROQ',
        statusCode: lastStatusCode,
        responseBody: lastResponseBody,
      );
    }
    throw lastError ?? Exception('Groq Cloud failed across all models.');
  }

  /// Step 2A: Transcribes 30s take audio with Groq Whisper (`whisper-large-v3-turbo` -> `whisper-large-v3`).
  Future<String?> _transcribeAudioWithGroqWhisper({
    required String apiKey,
    required Uint8List audioBytes,
    required String audioMimeType,
  }) async {
    final lowerMime = audioMimeType.toLowerCase();
    final filename = lowerMime.contains('webm') ? 'take.webm' : 'take.m4a';

    for (final whisperModel in kGroqWhisperModels) {
      try {
        final request = http.MultipartRequest(
          'POST',
          Uri.parse(_kGroqTranscriptionsUrl),
        );
        request.headers['Authorization'] = 'Bearer $apiKey';
        request.fields['model'] = whisperModel;
        request.fields['response_format'] = 'verbose_json';
        request.files.add(
          http.MultipartFile.fromBytes(
            'file',
            audioBytes,
            filename: filename,
          ),
        );

        final streamed = await request.send().timeout(kGroqWhisperTimeout);
        final response = await http.Response.fromStream(streamed);
        if (response.statusCode >= 200 && response.statusCode < 300) {
          final decoded = jsonDecode(response.body);
          if (decoded is Map) {
            final fullText = (decoded['text'] ?? '').toString().trim();
            final segments = decoded['segments'];
            final buf = StringBuffer();
            if (fullText.isNotEmpty) {
              buf.writeln('Full transcript: "$fullText"');
            }
            if (segments is List && segments.isNotEmpty) {
              buf.writeln('Timestamped segments:');
              for (final dynamic seg in segments.take(12)) {
                if (seg is! Map) continue;
                final startSec = (seg['start'] as num?)?.toDouble() ?? 0.0;
                final endSec = (seg['end'] as num?)?.toDouble() ?? startSec;
                final segText = (seg['text'] ?? '').toString().trim();
                if (segText.isNotEmpty) {
                  buf.writeln(
                    '  - [${startSec.toStringAsFixed(2)}s - ${endSec.toStringAsFixed(2)}s]: "$segText"',
                  );
                }
              }
            }
            final formatted = buf.toString().trim();
            if (formatted.isNotEmpty) return formatted;
          }
        }
      } catch (_) {
        // Silently fall through to next Whisper model or Step 2B telemetry judging
      }
    }
    return null;
  }

  // ---------------------------------------------------------------------------
  // TIER 3: OPENROUTER :FREE (TERTIARY SAFETY NET)
  // ---------------------------------------------------------------------------
  Future<AiRouterResponse> _callOpenRouterTier({
    required String apiKey,
    required String promptText,
    String? systemInstruction,
    required List<Uint8List> jpegKeyframes,
    required bool textOnly,
    required AiThinkingDepth thinkingDepth,
  }) async {
    final models = textOnly ? kOpenRouterTextModels : kOpenRouterFreeModels;

    Object? lastError;
    bool shouldTripCooldown = false;
    int lastStatusCode = 0;
    String lastResponseBody = '';

    for (final model in models) {
      final messages = <Map<String, dynamic>>[];
      if (systemInstruction != null && systemInstruction.trim().isNotEmpty) {
        messages.add(<String, dynamic>{
          'role': 'system',
          'content': systemInstruction,
        });
      }

      if (!textOnly && jpegKeyframes.isNotEmpty) {
        final contentParts = <Map<String, dynamic>>[
          <String, dynamic>{'type': 'text', 'text': promptText},
        ];
        for (final frame in jpegKeyframes.where((b) => b.isNotEmpty).take(4)) {
          contentParts.add(<String, dynamic>{
            'type': 'image_url',
            'image_url': <String, String>{
              'url': 'data:image/jpeg;base64,${base64Encode(frame)}',
            },
          });
        }
        messages.add(<String, dynamic>{
          'role': 'user',
          'content': contentParts,
        });
      } else {
        messages.add(<String, dynamic>{
          'role': 'user',
          'content': promptText,
        });
      }

      final payload = <String, dynamic>{
        'model': model,
        'messages': messages,
        'max_tokens': kMaxOutputTokens,
        'response_format': <String, String>{'type': 'json_object'},
      };

      try {
        final response = await http
            .post(
              Uri.parse(_kOpenRouterChatCompletionsUrl),
              headers: <String, String>{
                'Content-Type': 'application/json; charset=utf-8',
                'Authorization': 'Bearer $apiKey',
                'HTTP-Referer': 'https://act-like-it.vercel.app',
                'X-Title': 'ACT LIKE IT',
              },
              body: jsonEncode(payload),
            )
            .timeout(kUpstreamHttpTimeout);

        if (response.statusCode >= 200 && response.statusCode < 300) {
          Map<String, dynamic> parsed;
          try {
            parsed = await compute(
              _parseOpenAiCompatibleEnvelopeInIsolate,
              response.body,
            );
          } catch (_) {
            parsed = _parseOpenAiCompatibleEnvelopeInIsolate(response.body);
          }
          if (parsed.isNotEmpty) {
            return AiRouterResponse(
              json: parsed,
              rawText: jsonEncode(parsed),
              providerName: 'OPENROUTER',
              modelUsed: model,
              thinkingLevel: thinkingDepth.geminiLevel,
            );
          }
          lastError = FormatException(
            'OpenRouter $model returned empty JSON object.',
          );
          continue;
        }

        lastStatusCode = response.statusCode;
        lastResponseBody = response.body;
        lastError = Exception('OpenRouter $model HTTP ${response.statusCode}');
        if (_isFailoverStatusCode(response.statusCode)) {
          shouldTripCooldown = true;
          if (response.statusCode == 402 || response.statusCode == 403) {
            break;
          }
        }
      } on TimeoutException catch (e) {
        shouldTripCooldown = true;
        lastStatusCode = 504;
        lastResponseBody = 'OpenRouter TimeoutException after 30s';
        lastError = e;
      } catch (e) {
        shouldTripCooldown = true;
        lastStatusCode = 503;
        lastResponseBody = _safeErrSummary(e);
        lastError = e;
      }
    }

    if (shouldTripCooldown) {
      _tripCooldown(
        'OPENROUTER',
        statusCode: lastStatusCode,
        responseBody: lastResponseBody,
      );
    }
    throw lastError ?? Exception('OpenRouter :free failed across all models.');
  }

  // ---------------------------------------------------------------------------
  // CIRCUIT-BREAKER HELPERS
  // ---------------------------------------------------------------------------
  static bool _isFailoverStatusCode(int code) {
    return code == 429 ||
        code == 402 ||
        code == 403 ||
        code == 404 ||
        code == 500 ||
        code == 502 ||
        code == 503 ||
        code == 504;
  }

  static bool _isDailyQuotaBody(String body) {
    final lower = body.toLowerCase();
    return lower.contains('resource_exhausted') ||
        lower.contains('rpd') ||
        lower.contains('per day') ||
        lower.contains('daily') ||
        lower.contains('quota exceeded');
  }

  void _tripCooldown(
    String providerId, {
    required int statusCode,
    required String responseBody,
  }) {
    final Duration duration =
        _isDailyQuotaBody(responseBody) || statusCode == 402
            ? kRpdCooldownDuration
            : kRpmCooldownDuration;
    _cooldownUntilByProvider[providerId] =
        DateTime.now().toUtc().add(duration);
    final reason =
        'HTTP $statusCode (${duration.inMinutes >= 15 ? '15m RPD' : '60s RPM'} cooldown)';
    _lastErrorByProvider[providerId] = reason;
    _lastFailoverReason = '$providerId tripped: $reason';
    notifyListeners();
  }

  void _recordSuccess({
    required String providerName,
    required String modelUsed,
    String? failoverReason,
  }) {
    _activeProviderName = providerName;
    _activeModelUsed = modelUsed;
    _lastModelByProvider[providerName] = modelUsed;
    _lastErrorByProvider[providerName] = null;
    _lastHttpStatusCode = 200;
    _lastCloudErrorSummary = null;
    if (providerName == 'GEMINI') {
      _lastFailoverReason = null;
    } else if (failoverReason != null) {
      _lastFailoverReason = failoverReason;
    }
    notifyListeners();
  }

  static String _extractConciseApiError(String body) {
    final trimmed = body.trim();
    if (trimmed.isEmpty) return '';
    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is Map) {
        final dynamic errObj = decoded['error'];
        if (errObj is Map) {
          final msg = (errObj['message'] ?? errObj['status'] ?? '').toString().trim();
          if (msg.isNotEmpty) {
            return msg.length > 110 ? '${msg.substring(0, 110)}...' : msg;
          }
        }
        final topMsg = (decoded['message'] ?? decoded['error'] ?? '').toString().trim();
        if (topMsg.isNotEmpty) {
          return topMsg.length > 110 ? '${topMsg.substring(0, 110)}...' : topMsg;
        }
      }
    } catch (_) {}
    final cleaned = trimmed.replaceAll(RegExp(r'\s+'), ' ');
    return cleaned.length > 110 ? '${cleaned.substring(0, 110)}...' : cleaned;
  }

  static String _safeErrSummary(Object err) {
    final text = err.toString().replaceAll(RegExp(r'key=[^&\s]+'), 'key=***');
    return text.length > 140 ? '${text.substring(0, 140)}...' : text;
  }
}
