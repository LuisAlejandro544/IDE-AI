// Pruebas unitarias en Dart para validar los modelos de configuración,
// streaming AI, sesiones interactivas de terminal Linux y pestañas de AmberCode IDE.

import 'package:flutter_test/flutter_test.dart';
import 'package:ambercode_ide/models/ide_models.dart';
import 'package:ambercode_ide/src/rust/api/models.dart';

void main() {
  test('UserAiSettings inicia sin API Key, soporta NVIDIA NIM y niveles de razonamiento', () {
    final defaults = UserAiSettings.defaults();
    expect(defaults.hasApiKey, isFalse);
    expect(defaults.reasoningEffort, AiReasoningEffort.medium);

    final configured = defaults.copyWith(
      provider: AiProviderKind.nvidiaNim,
      apiKey: 'nvapi-prueba',
      model: UserAiSettings.defaultModelFor(AiProviderKind.nvidiaNim),
      baseUrl: UserAiSettings.defaultBaseUrlFor(AiProviderKind.nvidiaNim),
      reasoningEffort: AiReasoningEffort.max,
    );
    expect(configured.hasApiKey, isTrue);
    expect(configured.model, 'minimaxai/minimax-m3.1-flash');
    expect(configured.baseUrl, 'https://integrate.api.nvidia.com/v1');
    expect(configured.isMinimaxM3Model, isTrue);
    expect(configured.reasoningEffort, AiReasoningEffort.max);
    expect(UserAiSettings.reasoningLabel(AiReasoningEffort.off), 'Desactivado');
    expect(UserAiSettings.reasoningLabel(AiReasoningEffort.low), 'Bajo');
    expect(UserAiSettings.reasoningLabel(AiReasoningEffort.medium), 'Medio');
    expect(UserAiSettings.reasoningLabel(AiReasoningEffort.high), 'Alto');
    expect(UserAiSettings.reasoningLabel(AiReasoningEffort.max), 'Máximo');
  });

  test('OpenEditorTab extrae correctamente el nombre de archivo', () {
    final tab = OpenEditorTab(
      relativePath: 'src/components/button.js',
      language: 'javascript',
      content: 'console.log(1);',
    );
    expect(tab.fileName, 'button.js');
    expect(tab.isDirty, isFalse);
  });

  test('HubTab y ProjectWorkspaceTab separan el hub principal del espacio de proyecto', () {
    expect(HubTab.values, [HubTab.projects, HubTab.settings]);
    expect(
      ProjectWorkspaceTab.values,
      [
        ProjectWorkspaceTab.editor,
        ProjectWorkspaceTab.aiStudio,
        ProjectWorkspaceTab.terminal,
        ProjectWorkspaceTab.preview,
      ],
    );
  });

  test('TerminalOutputEntry y LiveTerminalSession conservan estado interactivo en tiempo real', () {
    final now = DateTime.now();
    final term = TerminalOutputEntry(
      command: 'node -v',
      stdout: 'v22.0.0',
      stderr: '',
      exitCode: 0,
      timedOut: false,
      durationMs: 42,
      timestamp: now,
    );
    expect(term.exitCode, 0);
    expect(term.stdout, 'v22.0.0');

    final live = LiveTerminalSession(
      sessionId: 'term_123',
      command: 'apk add nodejs',
      output: 'Continue? [y/n] ',
      waitingForInput: true,
      startedAt: now,
    );
    expect(live.isRunning, isTrue);
    expect(live.waitingForInput, isTrue);

    final updated = live.copyWith(
      output: '${live.output}y\nOK',
      waitingForInput: false,
      isRunning: false,
      exitCode: 0,
      durationMs: 320,
    );
    expect(updated.isRunning, isFalse);
    expect(updated.waitingForInput, isFalse);
    expect(updated.exitCode, 0);
  });

  test('AiChatTurn soporta streaming de texto, razonamiento, herramienta activa y snapshot', () {
    final now = DateTime.now();
    final streamingTurn = AiChatTurn(
      isUser: false,
      text: '',
      reasoningText: 'Analizando archivos del proyecto...',
      isStreaming: true,
      activeToolName: 'read_file_lines',
      activeToolArgs: '{"relative_path":"index.html"}',
      statusText: 'Ejecutando herramienta...',
      timestamp: now,
    );
    expect(streamingTurn.isStreaming, isTrue);
    expect(streamingTurn.hasReasoning, isTrue);
    expect(streamingTurn.reasoningText, contains('Analizando archivos'));
    expect(streamingTurn.activeToolName, 'read_file_lines');

    final finishedTurn = streamingTurn.copyWith(
      text: 'Listo.',
      reasoningText: 'Analizando archivos del proyecto... Plan completo.',
      isStreaming: false,
      clearActiveTool: true,
      clearStatusText: true,
      touchedFiles: const ['app.js'],
      securityWarnings: const [
        SecurityFinding(
          layer: 'osv',
          severity: 'warning',
          title: 'GHSA-demo',
          detail: 'Advertencia moderada',
          target: 'npm:demo',
        ),
      ],
      snapshotId: 'snap_123',
      suggestedPreviewUrl: 'http://127.0.0.1:8080',
      applied: true,
    );
    expect(finishedTurn.isStreaming, isFalse);
    expect(finishedTurn.hasReasoning, isTrue);
    expect(finishedTurn.reasoningText, endsWith('Plan completo.'));
    expect(finishedTurn.activeToolName, isNull);
    expect(finishedTurn.statusText, isNull);
    expect(finishedTurn.snapshotRestored, isFalse);

    final emptyReasoningTurn = AiChatTurn(
      isUser: false,
      text: 'Solo respuesta.',
      reasoningText: '   ',
      timestamp: now,
    );
    expect(emptyReasoningTurn.hasReasoning, isFalse);

    final restored = finishedTurn.copyWith(snapshotRestored: true);
    expect(restored.snapshotRestored, isTrue);
    expect(restored.snapshotId, 'snap_123');
    expect(restored.suggestedPreviewUrl, 'http://127.0.0.1:8080');
    expect(restored.securityWarnings.first.layer, 'osv');
  });
}
