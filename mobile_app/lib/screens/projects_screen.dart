// Pantalla 1 `ProjectsScreen`: Centro de proyectos web de AmberCode.
// Muestra estadísticas rápidas, acceso directo a Ajustes/AI Key, búsqueda por nombre,
// tarjetas detalladas de cada proyecto y acciones para abrir en el editor, exportar a ZIP o eliminar.

import 'package:material_ui/material_ui.dart';
import '../models/ide_models.dart';
import '../services/ide_controller.dart';
import '../src/rust/api/models.dart';
import '../theme/apothecary_theme.dart';
import '../widgets/new_project_modal.dart';

class ProjectsScreen extends StatefulWidget {
  final IdeController controller;

  const ProjectsScreen({super.key, required this.controller});

  @override
  State<ProjectsScreen> createState() => _ProjectsScreenState();
}

class _ProjectsScreenState extends State<ProjectsScreen> {
  String _searchQuery = '';

  Future<void> _handleCreateProject() async {
    final res = await NewProjectModal.show(context);
    if (res != null) {
      await widget.controller.createNewProject(res.name, res.template);
    }
  }

  Future<void> _confirmDelete(ProjectSummary project) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: ApothecaryColors.bgPanel,
        title: const Text('Eliminar proyecto'),
        content: Text(
          '¿Seguro que deseas eliminar "${project.name}"? Esta acción no se puede deshacer.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: ApothecaryColors.coral,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await widget.controller.removeProject(project);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final filtered = c.projects.where((p) {
      if (_searchQuery.trim().isEmpty) return true;
      return p.name.toLowerCase().contains(_searchQuery.trim().toLowerCase());
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('AmberCode'),
        actions: [
          IconButton(
            tooltip: 'Configurar API Key',
            onPressed: () => c.setHubTab(HubTab.settings),
            icon: Icon(
              c.aiSettings.hasApiKey
                  ? Icons.vpn_key_rounded
                  : Icons.key_off_rounded,
              color: c.aiSettings.hasApiKey
                  ? ApothecaryColors.emerald
                  : ApothecaryColors.coral,
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: ApothecaryColors.amber,
                foregroundColor: ApothecaryColors.bgCanvas,
              ),
              onPressed: _handleCreateProject,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Nuevo'),
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        color: ApothecaryColors.amber,
        onRefresh: c.refreshProjects,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _WorkspaceOverviewCard(
              projectCount: c.projects.length,
              activeProjectName: c.activeProject?.name ?? 'Ninguno',
              hasApiKey: c.aiSettings.hasApiKey,
              onOpenAi: () => c.openActiveProjectInAiStudio(),
              onOpenSettings: () => c.setHubTab(HubTab.settings),
            ),
            const SizedBox(height: 16),
            TextField(
              onChanged: (v) => setState(() => _searchQuery = v),
              decoration: const InputDecoration(
                prefixIcon: Icon(
                  Icons.search_rounded,
                  color: ApothecaryColors.amber,
                ),
                hintText: 'Buscar proyecto web...',
              ),
            ),
            const SizedBox(height: 18),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Tus Proyectos Web',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                ),
                Text(
                  '${filtered.length} proyectos',
                  style: const TextStyle(
                    fontSize: 13,
                    color: ApothecaryColors.textSecondary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (filtered.isEmpty)
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: ApothecaryColors.bgPanel,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: ApothecaryColors.borderHairline),
                ),
                child: Column(
                  children: [
                    const Icon(
                      Icons.web_asset_rounded,
                      size: 40,
                      color: ApothecaryColors.amber,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'No se encontraron proyectos',
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Crea un nuevo proyecto web con HTML, CSS y JavaScript o pídele a la AI que lo genere.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: ApothecaryColors.textSecondary),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton.icon(
                      onPressed: _handleCreateProject,
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('Crear Proyecto Web'),
                    ),
                  ],
                ),
              )
            else
              ...filtered.map(
                (proj) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _ProjectCard(
                    project: proj,
                    isActive: c.activeProject?.path == proj.path,
                    onOpenEditor: () => c.openProject(
                      proj,
                      enterWorkspace: true,
                      initialTab: ProjectWorkspaceTab.editor,
                    ),
                    onOpenPreview: () => c.openProject(
                      proj,
                      enterWorkspace: true,
                      initialTab: ProjectWorkspaceTab.preview,
                    ),
                    onExportZip: () => c.exportProjectAsZip(proj),
                    onDelete: () => _confirmDelete(proj),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _WorkspaceOverviewCard extends StatelessWidget {
  final int projectCount;
  final String activeProjectName;
  final bool hasApiKey;
  final VoidCallback onOpenAi;
  final VoidCallback onOpenSettings;

  const _WorkspaceOverviewCard({
    required this.projectCount,
    required this.activeProjectName,
    required this.hasApiKey,
    required this.onOpenAi,
    required this.onOpenSettings,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: ApothecaryColors.bgPanel,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: ApothecaryColors.borderHairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: ApothecaryColors.bgElevated,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: ApothecaryColors.amber),
                ),
                child: const Icon(
                  Icons.terminal_rounded,
                  color: ApothecaryColors.amber,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Entorno Web Móvil + Rust',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'Activo: $activeProjectName · $projectCount proyectos',
                      style: const TextStyle(
                        fontSize: 12,
                        color: ApothecaryColors.textSecondary,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: ApothecaryColors.emerald,
                    side: const BorderSide(color: ApothecaryColors.emerald),
                    minimumSize: const Size(0, 44),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: onOpenAi,
                  icon: const Icon(Icons.auto_fix_high_rounded, size: 18),
                  label: const Text('Programar con AI'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: hasApiKey
                        ? ApothecaryColors.textPrimary
                        : ApothecaryColors.coral,
                    side: BorderSide(
                      color: hasApiKey
                          ? ApothecaryColors.borderHairline
                          : ApothecaryColors.coral,
                    ),
                    minimumSize: const Size(0, 44),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: onOpenSettings,
                  icon: const Icon(Icons.key_rounded, size: 18),
                  label: Text(hasApiKey ? 'API Key Lista' : 'Poner API Key'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ProjectCard extends StatelessWidget {
  final ProjectSummary project;
  final bool isActive;
  final VoidCallback onOpenEditor;
  final VoidCallback onOpenPreview;
  final VoidCallback onExportZip;
  final VoidCallback onDelete;

  const _ProjectCard({
    required this.project,
    required this.isActive,
    required this.onOpenEditor,
    required this.onOpenPreview,
    required this.onExportZip,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isActive ? ApothecaryColors.bgElevated : ApothecaryColors.bgPanel,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isActive
              ? ApothecaryColors.amber
              : ApothecaryColors.borderHairline,
          width: isActive ? 1.5 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  project.name,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              PopupMenuButton<String>(
                color: ApothecaryColors.bgElevated,
                onSelected: (value) {
                  if (value == 'zip') onExportZip();
                  if (value == 'delete') onDelete();
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(
                    value: 'zip',
                    child: Text('Exportar proyecto (.zip)'),
                  ),
                  PopupMenuItem(
                    value: 'delete',
                    child: Text(
                      'Eliminar proyecto',
                      style: TextStyle(color: ApothecaryColors.coral),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${project.template} · ${project.fileCount} archivos',
            style: const TextStyle(
              fontSize: 13,
              color: ApothecaryColors.textSecondary,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: onOpenEditor,
                  icon: const Icon(Icons.code_rounded, size: 18),
                  label: const Text('Abrir Código'),
                ),
              ),
              const SizedBox(width: 10),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: ApothecaryColors.emerald,
                  side: const BorderSide(color: ApothecaryColors.emerald),
                  minimumSize: const Size(0, 48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: onOpenPreview,
                icon: const Icon(Icons.play_arrow_rounded, size: 20),
                label: const Text('Ejecutar'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
