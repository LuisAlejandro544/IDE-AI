/// Servicio `SettingsService`: Persiste de forma cifrada en el dispositivo la API Key
/// personal del usuario y sus preferencias del editor utilizando `flutter_secure_storage` v11.
/// Ninguna clave se envía a terceros distintos al endpoint AI elegido por el propio usuario.

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../models/ide_models.dart';
import '../src/rust/api/models.dart';

class SettingsService {
  static const _kProvider = 'amber_ai_provider';
  static const _kApiKey = 'amber_ai_api_key';
  static const _kModel = 'amber_ai_model';
  static const _kBaseUrl = 'amber_ai_base_url';
  static const _kFontSize = 'amber_editor_font_size';
  static const _kTabSize = 'amber_editor_tab_size';
  static const _kWordWrap = 'amber_editor_word_wrap';
  static const _kAutoSave = 'amber_editor_auto_save';

  final FlutterSecureStorage _storage = const FlutterSecureStorage(
    aOptions: AndroidOptions(),
  );

  Future<UserAiSettings> loadAiSettings() async {
    final providerRaw = await _storage.read(key: _kProvider);
    final apiKey = await _storage.read(key: _kApiKey) ?? '';
    final model = await _storage.read(key: _kModel);
    final baseUrl = await _storage.read(key: _kBaseUrl);

    final provider = providerRaw == 'openai'
        ? AiProviderKind.openAiCompatible
        : AiProviderKind.geminiRest;

    final defaults = UserAiSettings.defaults();
    return UserAiSettings(
      provider: provider,
      apiKey: apiKey,
      model: (model != null && model.isNotEmpty)
          ? model
          : (provider == AiProviderKind.geminiRest
              ? defaults.model
              : 'gpt-4o-mini'),
      baseUrl: (baseUrl != null && baseUrl.isNotEmpty)
          ? baseUrl
          : (provider == AiProviderKind.geminiRest
              ? defaults.baseUrl
              : 'https://api.openai.com/v1'),
    );
  }

  Future<void> saveAiSettings(UserAiSettings settings) async {
    await _storage.write(
      key: _kProvider,
      value: settings.provider == AiProviderKind.openAiCompatible
          ? 'openai'
          : 'gemini',
    );
    await _storage.write(key: _kApiKey, value: settings.apiKey.trim());
    await _storage.write(key: _kModel, value: settings.model.trim());
    await _storage.write(key: _kBaseUrl, value: settings.baseUrl.trim());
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
