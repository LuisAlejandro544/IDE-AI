// Modelos de datos en memoria para la interfaz Flutter de AmberCode IDE.
// Separa las estructuras de configuración del usuario, pestañas abiertas del editor,
// historial del chat AI con streaming y herramientas en vivo, sesiones interactivas
// de terminal Linux y registros de consola web.

import '../src/rust/api/models.dart';

/// Pestañas de la pantalla principal (Hub): solo Proyectos y Ajustes.
enum HubTab { projects, settings }

/// Pestañas disponibles al entrar dentro de un proyecto.
enum ProjectWorkspaceTab { editor, aiStudio, terminal, preview }

/// Configuración de API Key propia del usuario, proveedor AI y esfuerzo de razonamiento.
class UserAiSettings {
  final AiProviderKind provider;
  final String apiKey;
  final String model;
  final String baseUrl;
  final AiReasoningEffort reasoningEffort;

  const UserAiSettings({
    required this.provider,
    required this.apiKey,
    required this.model,
    required this.baseUrl,
    this.reasoningEffort = AiReasoningEffort.medium,
  });

  factory UserAiSettings.defaults() => const UserAiSettings(
        provider: AiProviderKind.geminiRest,
        apiKey: '',
        model: 'gemini-2.5-flash',
        baseUrl: 'https://generativelanguage.googleapis.com',
        reasoningEffort: AiReasoningEffort.medium,
      );

  static String defaultModelFor(AiProviderKind kind) {
    switch (kind) {
      case AiProviderKind.geminiRest:
        return 'gemini-2.5-flash';
      case AiProviderKind.openAiCompatible:
        return 'gpt-4o-mini';
      case AiProviderKind.nvidiaNim:
        return 'minimaxai/minimax-m3.1-flash';
    }
  }

  static String defaultBaseUrlFor(AiProviderKind kind) {
    switch (kind) {
      case AiProviderKind.geminiRest:
        return 'https://generativelanguage.googleapis.com';
      case AiProviderKind.openAiCompatible:
        return 'https://api.openai.com/v1';
      case AiProviderKind.nvidiaNim:
        return 'https://integrate.api.nvidia.com/v1';
    }
  }

  static String reasoningLabel(AiReasoningEffort effort) {
    switch (effort) {
      case AiReasoningEffort.off:
        return 'Desactivado';
      case AiReasoningEffort.low:
        return 'Bajo';
      case AiReasoningEffort.medium:
        return 'Medio';
      case AiReasoningEffort.high:
        return 'Alto';
      case AiReasoningEffort.max:
        return 'Máximo';
    }
  }

  bool get hasApiKey => apiKey.trim().isNotEmpty;

  bool get isMinimaxM3Model =>
      model.trim().toLowerCase().contains('minimax-m3');

  UserAiSettings copyWith({
    AiProviderKind? provider,
    String? apiKey,
    String? model,
    String? baseUrl,
    AiReasoningEffort? reasoningEffort,
  }) {
    return UserAiSettings(
      provider: provider ?? this.provider,
      apiKey: apiKey ?? this.apiKey,
      model: model ?? this.model,
      baseUrl: baseUrl ?? this.baseUrl,
      reasoningEffort: reasoningEffort ?? this.reasoningEffort,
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

/// Entrada de historial en la pantalla de Terminal Linux.
class TerminalOutputEntry {
  final String command;
  final String stdout;
  final String stderr;
  final int exitCode;
  final bool timedOut;
  final int durationMs;
  final DateTime timestamp;

  const TerminalOutputEntry({
    required this.command,
    required this.stdout,
    required this.stderr,
    required this.exitCode,
    required this.timedOut,
    required this.durationMs,
    required this.timestamp,
  });
}

/// Estado en tiempo real de una sesión de terminal interactiva en ejecución.
class LiveTerminalSession {
  final String sessionId;
  final String command;
  final String output;
  final bool isRunning;
  final bool waitingForInput;
  final int? exitCode;
  final int durationMs;
  final DateTime startedAt;

  const LiveTerminalSession({
    required this.sessionId,
    required this.command,
    this.output = '',
    this.isRunning = true,
    this.waitingForInput = false,
    this.exitCode,
    this.durationMs = 0,
    required this.startedAt,
  });

  LiveTerminalSession copyWith({
    String? sessionId,
    String? command,
    String? output,
    bool? isRunning,
    bool? waitingForInput,
    int? exitCode,
    int? durationMs,
  }) {
    return LiveTerminalSession(
      sessionId: sessionId ?? this.sessionId,
      command: command ?? this.command,
      output: output ?? this.output,
      isRunning: isRunning ?? this.isRunning,
      waitingForInput: waitingForInput ?? this.waitingForInput,
      exitCode: exitCode ?? this.exitCode,
      durationMs: durationMs ?? this.durationMs,
      startedAt: startedAt,
    );
  }
}

/// Mensaje en el historial de AI Studio, incluyendo streaming, razonamiento, herramientas en vivo y snapshot.
class AiChatTurn {
  final bool isUser;
  final String text;
  final String reasoningText;
  final List<ProposedFileChange> proposedFiles;
  final List<AiToolCallLog> toolLogs;
  final List<String> touchedFiles;
  final List<SecurityFinding> securityWarnings;
  final String? snapshotId;
  final String? suggestedPreviewUrl;
  final bool snapshotRestored;
  final bool applied;
  final bool isError;
  final bool isStreaming;
  final String? activeToolName;
  final String? activeToolArgs;
  final String? statusText;
  final DateTime timestamp;

  const AiChatTurn({
    required this.isUser,
    required this.text,
    this.reasoningText = '',
    this.proposedFiles = const [],
    this.toolLogs = const [],
    this.touchedFiles = const [],
    this.securityWarnings = const [],
    this.snapshotId,
    this.suggestedPreviewUrl,
    this.snapshotRestored = false,
    this.applied = false,
    this.isError = false,
    this.isStreaming = false,
    this.activeToolName,
    this.activeToolArgs,
    this.statusText,
    required this.timestamp,
  });

  bool get hasReasoning => reasoningText.trim().isNotEmpty;

  AiChatTurn copyWith({
    String? text,
    String? reasoningText,
    List<ProposedFileChange>? proposedFiles,
    List<AiToolCallLog>? toolLogs,
    List<String>? touchedFiles,
    List<SecurityFinding>? securityWarnings,
    String? snapshotId,
    String? suggestedPreviewUrl,
    bool? snapshotRestored,
    bool? applied,
    bool? isError,
    bool? isStreaming,
    String? activeToolName,
    String? activeToolArgs,
    String? statusText,
    bool clearActiveTool = false,
    bool clearStatusText = false,
  }) {
    return AiChatTurn(
      isUser: isUser,
      text: text ?? this.text,
      reasoningText: reasoningText ?? this.reasoningText,
      proposedFiles: proposedFiles ?? this.proposedFiles,
      toolLogs: toolLogs ?? this.toolLogs,
      touchedFiles: touchedFiles ?? this.touchedFiles,
      securityWarnings: securityWarnings ?? this.securityWarnings,
      snapshotId: snapshotId ?? this.snapshotId,
      suggestedPreviewUrl: suggestedPreviewUrl ?? this.suggestedPreviewUrl,
      snapshotRestored: snapshotRestored ?? this.snapshotRestored,
      applied: applied ?? this.applied,
      isError: isError ?? this.isError,
      isStreaming: isStreaming ?? this.isStreaming,
      activeToolName:
          clearActiveTool ? null : (activeToolName ?? this.activeToolName),
      activeToolArgs:
          clearActiveTool ? null : (activeToolArgs ?? this.activeToolArgs),
      statusText: clearStatusText ? null : (statusText ?? this.statusText),
      timestamp: timestamp,
    );
  }
}
