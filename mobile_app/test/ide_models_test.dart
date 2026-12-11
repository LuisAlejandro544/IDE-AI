// Pruebas unitarias en Dart para validar los modelos de configuración,
// preferencias del editor y pestañas de AmberCode IDE.

import 'package:flutter_test/flutter_test.dart';
import 'package:ambercode_ide/models/ide_models.dart';
import 'package:ambercode_ide/src/rust/api/models.dart';

void main() {
  test('UserAiSettings inicia sin API Key y permite copiar cambios', () {
    final defaults = UserAiSettings.defaults();
    expect(defaults.hasApiKey, isFalse);

    final configured = defaults.copyWith(apiKey: 'mi-clave-de-prueba');
    expect(configured.hasApiKey, isTrue);
    expect(configured.model, defaults.model);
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

  test('TerminalOutputEntry y AiChatTurn conservan trazas de herramientas y estado de snapshot', () {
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

    final turn = AiChatTurn(
      isUser: false,
      text: 'Listo.',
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
      timestamp: now,
    );
    expect(turn.snapshotRestored, isFalse);
    expect(turn.securityWarnings.length, 1);
    final restored = turn.copyWith(snapshotRestored: true);
    expect(restored.snapshotRestored, isTrue);
    expect(restored.snapshotId, 'snap_123');
    expect(restored.suggestedPreviewUrl, 'http://127.0.0.1:8080');
    expect(restored.securityWarnings.first.layer, 'osv');
  });
}
