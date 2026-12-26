/// The AI services a user can bring a key for.
class AiProvider {
  const AiProvider({
    required this.id,
    required this.name,
    required this.baseUrl,
    this.keyPage = '',
    this.keyHint = '',
    this.note = '',
    this.preferred = const [],
    this.claude = false,
  });

  final String id;
  final String name;
  final String baseUrl;
  final String keyPage; // where to create a key
  final String keyHint; // how its keys start
  final String note; // free tier or credit
  final List<String> preferred; // patterns for the model picked first, best first; the newest match wins
  final bool claude; // speaks the Claude Messages API; all others use the OpenAI format

  bool get isCustom => id == 'custom';

  static const all = [
    AiProvider(
      id: 'gemini',
      name: 'Google Gemini',
      baseUrl: 'https://generativelanguage.googleapis.com/v1beta/openai',
      keyPage: 'https://aistudio.google.com/apikey',
      keyHint: 'AIza… or AQ.…',
      note: 'Free for some Google accounts. Others need to set up billing.',
      preferred: [r'^gemini-flash-latest$', r'^gemini-[\d.]+-flash$'],
    ),
    AiProvider(
      id: 'groq',
      name: 'Groq',
      baseUrl: 'https://api.groq.com/openai/v1',
      keyPage: 'https://console.groq.com/keys',
      keyHint: 'gsk_…',
      note: 'Has a free tier with a limit per minute.',
      preferred: [r'^openai/gpt-oss-20b$', r'^openai/gpt-oss', r'^llama'],
    ),
    AiProvider(
      id: 'openai',
      name: 'OpenAI',
      baseUrl: 'https://api.openai.com/v1',
      keyPage: 'https://platform.openai.com/api-keys',
      keyHint: 'sk-…',
      note: 'Needs API credit. A ChatGPT subscription does not include it.',
      preferred: [r'^gpt-[\d.]+-mini$', r'^gpt-[\d.]+$'],
    ),
    AiProvider(
      id: 'claude',
      name: 'Anthropic Claude',
      baseUrl: 'https://api.anthropic.com/v1',
      keyPage: 'https://platform.claude.com/settings/keys',
      keyHint: 'sk-ant-…',
      note: 'Needs API credit. Haiku models cost the least.',
      preferred: [r'^claude-opus-5-6$', r'^claude-opus', r'^claude-'],
      claude: true,
    ),
    AiProvider(
      id: 'openrouter',
      name: 'OpenRouter',
      baseUrl: 'https://openrouter.ai/api/v1',
      keyPage: 'https://openrouter.ai/keys',
      keyHint: 'sk-or-…',
      note: 'One key for many models. Models ending in “:free” cost nothing.',
      preferred: [r'^google/gemini-[\d.]+-flash$', r'^openrouter/auto$'],
    ),
    AiProvider(
      id: 'xai',
      name: 'xAI Grok',
      baseUrl: 'https://api.x.ai/v1',
      keyPage: 'https://console.x.ai',
      keyHint: 'xai-…',
      note: 'Needs API credit.',
      preferred: [r'^grok-[\d.-]+-fast', r'^grok-[\d.]+$', r'^grok'],
    ),
    AiProvider(
      id: 'deepseek',
      name: 'DeepSeek',
      baseUrl: 'https://api.deepseek.com',
      keyPage: 'https://platform.deepseek.com/api_keys',
      keyHint: 'sk-…',
      note: 'Needs API credit.',
      preferred: [r'^deepseek-chat$', r'flash', r'^deepseek'],
    ),
    AiProvider(
      id: 'mistral',
      name: 'Mistral',
      baseUrl: 'https://api.mistral.ai/v1',
      keyPage: 'https://console.mistral.ai/api-keys',
      note: 'Keys have no special start, so choose Mistral yourself.',
      preferred: [r'^mistral-small-latest$', r'^mistral-small'],
    ),
    AiProvider(
      id: 'custom',
      name: 'Custom (OpenAI-compatible)',
      baseUrl: '',
      note:
          'Any service with an OpenAI-compatible address, or a model on this computer '
          'such as Ollama (http://localhost:11434/v1). The key can be empty if the service has none.',
    ),
  ];

  static AiProvider byId(String? id) => all.firstWhere((p) => p.id == id, orElse: () => all.first);

  /// Recognizes a key by how it starts. Null when the start says nothing.
  static AiProvider? detect(String key) {
    final id = switch (key.trim()) {
      final k when k.startsWith('sk-ant-') => 'claude',
      final k when k.startsWith('sk-or-') => 'openrouter',
      final k when k.startsWith('gsk_') => 'groq',
      final k when k.startsWith('xai-') => 'xai',
      final k when k.startsWith('AIza') || k.startsWith('AQ.') => 'gemini',
      final k when k.startsWith('sk-proj-') || k.startsWith('sk-svcacct-') => 'openai',
      _ => null, // plain "sk-" is used by both OpenAI and DeepSeek
    };
    return id == null ? null : byId(id);
  }

  /// The model to start with, from the ones the key can use.
  String? pickModel(List<String> models) {
    for (final pattern in preferred) {
      final matches = models.where(RegExp(pattern).hasMatch).toList()..sort(_byVersion);
      if (matches.isNotEmpty) return matches.last;
    }
    return models.firstOrNull;
  }

  static int _byVersion(String a, String b) {
    List<int> numbers(String s) => [for (final m in RegExp(r'\d+').allMatches(s)) int.tryParse(m[0]!) ?? 0];
    final x = numbers(a), y = numbers(b);
    for (var i = 0; i < x.length && i < y.length; i++) {
      if (x[i] != y[i]) return x[i].compareTo(y[i]);
    }
    return x.length != y.length ? x.length.compareTo(y.length) : a.compareTo(b);
  }
}
