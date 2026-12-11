// Modelos de datos en memoria para la interfaz Flutter de AmberCode IDE.
// Separa las estructuras de configuración del usuario, pestañas abiertas del editor,
// mensajes del chat AI y registros de la consola web.

import '../src/rust/api/models.dart';

/// Pestañas de la pantalla principal (Hub): solo Proyectos y Ajustes.
enum HubTab { projects, settings }

/// Pestañas disponibles al entrar dentro de un proyecto.
enum ProjectWorkspaceTab { editor, aiStudio, preview }

/// Configuración de API Key propia del usuario y proveedor AI seleccionado.
class UserAiSettings {
  final AiProviderKind provider;
  final String apiKey;
  final String model;
  final String baseUrl;

  const UserAiSettings({
    required this.provider,
    required this.apiKey,
    required this.model,
    required this.baseUrl,
  });

  factory UserAiSettings.defaults() => const UserAiSettings(
        provider: AiProviderKind.geminiRest,
        apiKey: '',
        model: 'gemini-2.5-flash',
        baseUrl: 'https://generativelanguage.googleapis.com',
      );

  bool get hasApiKey => apiKey.trim().isNotEmpty;

  UserAiSettings copyWith({
    AiProviderKind? provider,
    String? apiKey,
    String? model,
    String? baseUrl,
  }) {
    return UserAiSettings(
      provider: provider ?? this.provider,
      apiKey: apiKey ?? this.apiKey,
      model: model ?? this.model,
      baseUrl: baseUrl ?? this.baseUrl,
    );
  }
}

/// Preferencias ergonómicas del editor móvil.
class EditorPreferences {
  final double fontSize;
  final int tabSize;
  final bool wordWrap;
  final bool autoSave;

  const EditorPreferences({
    this.fontSize = 14.0,
    this.tabSize = 2,
    this.wordWrap = true,
    this.autoSave = true,
  });

  EditorPreferences copyWith({
    double? fontSize,
    int? tabSize,
    bool? wordWrap,
    bool? autoSave,
  }) {
    return EditorPreferences(
      fontSize: fontSize ?? this.fontSize,
      tabSize: tabSize ?? this.tabSize,
      wordWrap: wordWrap ?? this.wordWrap,
      autoSave: autoSave ?? this.autoSave,
    );
  }
}

/// Representa un archivo abierto en las pestañas superiores del editor.
class OpenEditorTab {
  final String relativePath;
  final String language;
  String content;
  bool isDirty;

  OpenEditorTab({
    required this.relativePath,
    required this.language,
    required this.content,
    this.isDirty = false,
  });

  String get fileName => relativePath.split('/').last;
}

/// Entrada capturada desde `console.log/warn/error` del WebView de vista previa.
class ConsoleLogEntry {
  final String level;
  final String message;
  final DateTime timestamp;

  const ConsoleLogEntry({
    required this.level,
    required this.message,
    required this.timestamp,
  });
}

/// Mensaje en el historial de AI Studio, incluyendo archivos propuestos para aplicar.
class AiChatTurn {
  final bool isUser;
  final String text;
  final List<ProposedFileChange> proposedFiles;
  final bool applied;
  final bool isError;
  final DateTime timestamp;

  const AiChatTurn({
    required this.isUser,
    required this.text,
    this.proposedFiles = const [],
    this.applied = false,
    this.isError = false,
    required this.timestamp,
  });

  AiChatTurn copyWith({bool? applied}) {
    return AiChatTurn(
      isUser: isUser,
      text: text,
      proposedFiles: proposedFiles,
      applied: applied ?? this.applied,
      isError: isError,
      timestamp: timestamp,
    );
  }
}
