// Servicio `SettingsService`: Persiste de forma cifrada en el dispositivo la API Key
// personal del usuario y sus preferencias del editor utilizando `flutter_secure_storage` v11.
// Ninguna clave se envía a terceros distintos al endpoint AI elegido por el propio usuario.

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../models/ide_models.dart';
import '../src/rust/api/models.dart';

class SettingsService {
  static const _kProvider = 'amber_ai_provider';
  static const _kApiKey = 'amber_ai_api_key';
  static const _kModel = 'amber_ai_model';
  static const _kBaseUrl = 'amber_ai_base_url';
  static const _kReasoningEffort = 'amber_ai_reasoning_effort';
  static const _kFontSize = 'amber_editor_font_size';
  static const _kTabSize = 'amber_editor_tab_size';
  static const _kWordWrap = 'amber_editor_word_wrap';
  static const _kAutoSave = 'amber_editor_auto_save';

  final FlutterSecureStorage _storage = const FlutterSecureStorage(
    aOptions: AndroidOptions(),
  );

  AiProviderKind _parseProvider(String? raw) {
    switch (raw) {
      case 'openai':
        return AiProviderKind.openAiCompatible;
      case 'nvidia_nim':
        return AiProviderKind.nvidiaNim;
      default:
        return AiProviderKind.geminiRest;
    }
  }

  String _serializeProvider(AiProviderKind kind) {
    switch (kind) {
      case AiProviderKind.geminiRest:
        return 'gemini';
      case AiProviderKind.openAiCompatible:
        return 'openai';
      case AiProviderKind.nvidiaNim:
        return 'nvidia_nim';
    }
  }

  AiReasoningEffort _parseReasoningEffort(String? raw) {
    switch (raw) {
      case 'off':
        return AiReasoningEffort.off;
      case 'low':
        return AiReasoningEffort.low;
      case 'high':
        return AiReasoningEffort.high;
      case 'max':
        return AiReasoningEffort.max;
      default:
        return AiReasoningEffort.medium;
    }
  }

  String _serializeReasoningEffort(AiReasoningEffort effort) {
    switch (effort) {
      case AiReasoningEffort.off:
        return 'off';
      case AiReasoningEffort.low:
        return 'low';
      case AiReasoningEffort.medium:
        return 'medium';
      case AiReasoningEffort.high:
        return 'high';
      case AiReasoningEffort.max:
        return 'max';
    }
  }

  Future<UserAiSettings> loadAiSettings() async {
    final providerRaw = await _storage.read(key: _kProvider);
    final apiKey = await _storage.read(key: _kApiKey) ?? '';
    final model = await _storage.read(key: _kModel);
    final baseUrl = await _storage.read(key: _kBaseUrl);
    final reasoningRaw = await _storage.read(key: _kReasoningEffort);

    final provider = _parseProvider(providerRaw);

    return UserAiSettings(
      provider: provider,
      apiKey: apiKey,
      model: (model != null && model.isNotEmpty)
          ? model
          : UserAiSettings.defaultModelFor(provider),
      baseUrl: (baseUrl != null && baseUrl.isNotEmpty)
          ? baseUrl
          : UserAiSettings.defaultBaseUrlFor(provider),
      reasoningEffort: _parseReasoningEffort(reasoningRaw),
    );
  }

  Future<void> saveAiSettings(UserAiSettings settings) async {
    await _storage.write(
      key: _kProvider,
      value: _serializeProvider(settings.provider),
    );
    await _storage.write(key: _kApiKey, value: settings.apiKey.trim());
    await _storage.write(key: _kModel, value: settings.model.trim());
    await _storage.write(key: _kBaseUrl, value: settings.baseUrl.trim());
    await _storage.write(
      key: _kReasoningEffort,
      value: _serializeReasoningEffort(settings.reasoningEffort),
    );
  }

  Future<EditorPreferences> loadEditorPreferences() async {
    final fontRaw = await _storage.read(key: _kFontSize);
    final tabRaw = await _storage.read(key: _kTabSize);
    final wrapRaw = await _storage.read(key: _kWordWrap);
    final saveRaw = await _storage.read(key: _kAutoSave);

    return EditorPreferences(
      fontSize: double.tryParse(fontRaw ?? '') ?? 14.0,
      tabSize: int.tryParse(tabRaw ?? '') ?? 2,
      wordWrap: wrapRaw == null ? true : wrapRaw == 'true',
      autoSave: saveRaw == null ? true : saveRaw == 'true',
    );
  }

  Future<void> saveEditorPreferences(EditorPreferences prefs) async {
    await _storage.write(key: _kFontSize, value: prefs.fontSize.toString());
    await _storage.write(key: _kTabSize, value: prefs.tabSize.toString());
    await _storage.write(key: _kWordWrap, value: prefs.wordWrap.toString());
    await _storage.write(key: _kAutoSave, value: prefs.autoSave.toString());
  }
}
