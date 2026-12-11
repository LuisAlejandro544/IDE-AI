// Diálogo `NewProjectModal`: Permite crear una nueva aplicación web eligiendo nombre
// y una de las 4 plantillas iniciales generadas por Rust.

import 'package:material_ui/material_ui.dart';
import '../src/rust/api/models.dart';
import '../theme/apothecary_theme.dart';

class NewProjectResult {
  final String name;
  final WebTemplateKind template;

  const NewProjectResult({required this.name, required this.template});
}

class NewProjectModal extends StatefulWidget {
  const NewProjectModal({super.key});

  static Future<NewProjectResult?> show(BuildContext context) {
    return showDialog<NewProjectResult>(
      context: context,
      builder: (_) => const NewProjectModal(),
    );
  }

  @override
  State<NewProjectModal> createState() => _NewProjectModalState();
}

class _NewProjectModalState extends State<NewProjectModal> {
  final TextEditingController _nameController = TextEditingController();
  WebTemplateKind _selected = WebTemplateKind.interactiveApp;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: ApothecaryColors.bgPanel,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: ApothecaryColors.borderHairline),
      ),
      title: const Text('Nuevo Proyecto Web'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _nameController,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Nombre del proyecto',
                hintText: 'Ej: Mi Portfolio Web',
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Plantilla inicial',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: ApothecaryColors.textSecondary,
              ),
            ),
            const SizedBox(height: 10),
            _TemplateOption(
              title: 'App Interactiva',
              subtitle: 'HTML + CSS + JS con lista dinámica de tareas',
              selected: _selected == WebTemplateKind.interactiveApp,
              accent: ApothecaryColors.amber,
              onTap: () =>
                  setState(() => _selected = WebTemplateKind.interactiveApp),
            ),
            const SizedBox(height: 8),
            _TemplateOption(
              title: 'Landing Moderna',
              subtitle: 'Portada web responsiva con cabecera y acciones',
              selected: _selected == WebTemplateKind.landingPage,
              accent: ApothecaryColors.emerald,
              onTap: () =>
                  setState(() => _selected = WebTemplateKind.landingPage),
            ),
            const SizedBox(height: 8),
            _TemplateOption(
              title: 'Juego Canvas 2D',
              subtitle: 'Bucle 60fps táctil listo para experimentar',
              selected: _selected == WebTemplateKind.canvasArcade,
              accent: ApothecaryColors.coral,
              onTap: () =>
                  setState(() => _selected = WebTemplateKind.canvasArcade),
            ),
            const SizedBox(height: 8),
            _TemplateOption(
              title: 'Web en Blanco',
              subtitle: 'Estructura limpia HTML5, CSS y JS vacía',
              selected: _selected == WebTemplateKind.blankWeb,
              accent: ApothecaryColors.honey,
              onTap: () => setState(() => _selected = WebTemplateKind.blankWeb),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        ElevatedButton(
          onPressed: () {
            final raw = _nameController.text.trim();
            Navigator.pop(
              context,
              NewProjectResult(
                name: raw.isEmpty ? 'Nueva Web App' : raw,
                template: _selected,
              ),
            );
          },
          child: const Text('Crear Proyecto'),
        ),
      ],
    );
  }
}

class _TemplateOption extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  const _TemplateOption({
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: selected ? ApothecaryColors.bgElevated : ApothecaryColors.bgCanvas,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? accent : ApothecaryColors.borderHairline,
            width: selected ? 1.6 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: selected ? accent : ApothecaryColors.textPrimary,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: const TextStyle(
                fontSize: 12,
                color: ApothecaryColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
