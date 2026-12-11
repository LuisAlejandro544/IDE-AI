// Pruebas unitarias en Dart para validar los modelos de configuración,
// preferencias del editor y pestañas de AmberCode IDE.

import 'package:flutter_test/flutter_test.dart';
import 'package:ambercode_ide/models/ide_models.dart';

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
        ProjectWorkspaceTab.preview,
      ],
    );
  });
}
