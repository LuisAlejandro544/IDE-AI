// Widget `FileExplorerSheet`: Bottom sheet modal para explorar, crear, renombrar
// y eliminar archivos o carpetas dentro del proyecto web activo.

import 'package:material_ui/material_ui.dart';
import '../services/ide_controller.dart';
import '../src/rust/api/models.dart';
import '../theme/apothecary_theme.dart';

class FileExplorerSheet extends StatelessWidget {
  final IdeController controller;

  const FileExplorerSheet({super.key, required this.controller});

  static Future<void> show(BuildContext context, IdeController controller) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: ApothecaryColors.bgPanel,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => SizedBox(
        height: MediaQuery.of(context).size.height * 0.72,
        child: FileExplorerSheet(controller: controller),
      ),
    );
  }

  Future<void> _promptNewEntry(
    BuildContext context, {
    required bool isFolder,
  }) async {
    final textCtrl = TextEditingController();
    final created = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: ApothecaryColors.bgPanel,
        title: Text(isFolder ? 'Nueva carpeta' : 'Nuevo archivo'),
        content: TextField(
          controller: textCtrl,
          autofocus: true,
          decoration: InputDecoration(
            hintText: isFolder ? 'ej: components' : 'ej: components/card.js',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, textCtrl.text.trim()),
            child: const Text('Crear'),
          ),
        ],
      ),
    );

    if (created != null && created.isNotEmpty) {
      if (isFolder) {
        await controller.createFolder(created);
      } else {
        await controller.createFile(created);
        if (context.mounted) Navigator.pop(context);
      }
    }
  }

  Future<void> _promptRename(BuildContext context, FileNode node) async {
    final textCtrl = TextEditingController(text: node.relativePath);
    final newPath = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: ApothecaryColors.bgPanel,
        title: const Text('Renombrar ruta'),
        content: TextField(
          controller: textCtrl,
          autofocus: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, textCtrl.text.trim()),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );

    if (newPath != null &&
        newPath.isNotEmpty &&
        newPath != node.relativePath) {
      await controller.renameEntry(node.relativePath, newPath);
    }
  }

  IconData _iconForNode(FileNode node) {
    if (node.isDir) return Icons.folder_rounded;
    switch (node.language) {
      case 'html':
        return Icons.html_rounded;
      case 'css':
        return Icons.style_rounded;
      case 'javascript':
      case 'typescript':
        return Icons.javascript_rounded;
      case 'json':
        return Icons.data_object_rounded;
      default:
        return Icons.description_rounded;
    }
  }

  Color _colorForNode(FileNode node) {
    if (node.isDir) return ApothecaryColors.honey;
    switch (node.language) {
      case 'html':
        return ApothecaryColors.coral;
      case 'css':
        return ApothecaryColors.emerald;
      case 'javascript':
      case 'typescript':
        return ApothecaryColors.amber;
      default:
        return ApothecaryColors.textSecondary;
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final files = controller.projectFiles;
        return Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 42,
              height: 4,
              decoration: BoxDecoration(
                color: ApothecaryColors.borderHairline,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 12, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Explorador de Archivos',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          controller.activeProject?.name ?? 'Sin proyecto',
                          style: const TextStyle(
                            fontSize: 12,
                            color: ApothecaryColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Nuevo archivo',
                    onPressed: () => _promptNewEntry(context, isFolder: false),
                    icon: const Icon(
                      Icons.note_add_rounded,
                      color: ApothecaryColors.amber,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Nueva carpeta',
                    onPressed: () => _promptNewEntry(context, isFolder: true),
                    icon: const Icon(
                      Icons.create_new_folder_rounded,
                      color: ApothecaryColors.emerald,
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: files.isEmpty
                  ? const Center(
                      child: Text(
                        'No hay archivos en este proyecto.',
                        style: TextStyle(color: ApothecaryColors.textSecondary),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      itemCount: files.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final node = files[index];
                        final isSelected =
                            controller.activeTab?.relativePath ==
                                node.relativePath;
                        return ListTile(
                          minVerticalPadding: 12,
                          selected: isSelected,
                          selectedTileColor: ApothecaryColors.bgElevated,
                          leading: Icon(
                            _iconForNode(node),
                            color: _colorForNode(node),
                          ),
                          title: Text(
                            node.relativePath,
                            style: ApothecaryTheme.monoStyle(fontSize: 13),
                          ),
                          subtitle: Text(
                            node.isDir
                                ? 'Carpeta'
                                : '${node.language.toUpperCase()} · ${node.sizeBytes} B',
                            style: const TextStyle(
                              fontSize: 11,
                              color: ApothecaryColors.textMuted,
                            ),
                          ),
                          onTap: node.isDir
                              ? null
                              : () async {
                                  await controller.openFileTab(node);
                                  if (context.mounted) Navigator.pop(context);
                                },
                          trailing: PopupMenuButton<String>(
                            color: ApothecaryColors.bgElevated,
                            onSelected: (action) async {
                              if (action == 'rename') {
                                await _promptRename(context, node);
                              } else if (action == 'delete') {
                                await controller.deleteEntry(node.relativePath);
                              }
                            },
                            itemBuilder: (_) => const [
                              PopupMenuItem(
                                value: 'rename',
                                child: Text('Renombrar'),
                              ),
                              PopupMenuItem(
                                value: 'delete',
                                child: Text(
                                  'Eliminar',
                                  style: TextStyle(color: ApothecaryColors.coral),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}
