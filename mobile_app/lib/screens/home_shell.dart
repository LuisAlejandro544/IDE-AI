// Shell principal `HomeShell`: Gestiona dos niveles de navegación independientes:
// 1. Pantalla principal (Hub): solo `Proyectos` y `Ajustes`.
// 2. Dentro de un proyecto: `Editor`, `AI Studio`, `Linux` (Terminal) y `Preview` (con botón atrás).

import 'package:material_ui/material_ui.dart';
import '../models/ide_models.dart';
import '../services/ide_controller.dart';
import '../theme/apothecary_theme.dart';
import 'ai_studio_screen.dart';
import 'editor_screen.dart';
import 'preview_screen.dart';
import 'projects_screen.dart';
import 'settings_screen.dart';
import 'terminal_screen.dart';

class HomeShell extends StatelessWidget {
  final IdeController controller;

  const HomeShell({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        if (!controller.isInitialized) {
          return const Scaffold(
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(color: ApothecaryColors.amber),
                  SizedBox(height: 14),
                  Text(
                    'Iniciando motor Rust de AmberCode...',
                    style: TextStyle(color: ApothecaryColors.textSecondary),
                  ),
                ],
              ),
            ),
          );
        }

        final insideProject = controller.isInsideProject;

        return PopScope(
          canPop: !insideProject,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop && insideProject) {
              controller.exitProjectWorkspace();
            }
          },
          child: insideProject
              ? Scaffold(
                  body: IndexedStack(
                    index: controller.currentWorkspaceTab.index,
                    children: [
                      EditorScreen(controller: controller),
                      AiStudioScreen(controller: controller),
                      TerminalScreen(controller: controller),
                      PreviewScreen(controller: controller),
                    ],
                  ),
                  bottomNavigationBar: NavigationBar(
                    backgroundColor: ApothecaryColors.bgPanel,
                    indicatorColor: ApothecaryColors.bgElevated,
                    selectedIndex: controller.currentWorkspaceTab.index,
                    onDestinationSelected: (idx) => controller.setWorkspaceTab(
                      ProjectWorkspaceTab.values[idx],
                    ),
                    destinations: const [
                      NavigationDestination(
                        icon: Icon(Icons.code_rounded),
                        selectedIcon: Icon(
                          Icons.code_rounded,
                          color: ApothecaryColors.amber,
                        ),
                        label: 'Editor',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.auto_fix_high_outlined),
                        selectedIcon: Icon(
                          Icons.auto_fix_high_rounded,
                          color: ApothecaryColors.emerald,
                        ),
                        label: 'AI Studio',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.terminal_rounded),
                        selectedIcon: Icon(
                          Icons.terminal_rounded,
                          color: ApothecaryColors.amber,
                        ),
                        label: 'Linux',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.play_circle_outline_rounded),
                        selectedIcon: Icon(
                          Icons.play_circle_rounded,
                          color: ApothecaryColors.emerald,
                        ),
                        label: 'Preview',
                      ),
                    ],
                  ),
                )
              : Scaffold(
                  body: IndexedStack(
                    index: controller.currentHubTab.index,
                    children: [
                      ProjectsScreen(controller: controller),
                      SettingsScreen(controller: controller),
                    ],
                  ),
                  bottomNavigationBar: NavigationBar(
                    backgroundColor: ApothecaryColors.bgPanel,
                    indicatorColor: ApothecaryColors.bgElevated,
                    selectedIndex: controller.currentHubTab.index,
                    onDestinationSelected: (idx) =>
                        controller.setHubTab(HubTab.values[idx]),
                    destinations: const [
                      NavigationDestination(
                        icon: Icon(Icons.folder_copy_outlined),
                        selectedIcon: Icon(
                          Icons.folder_copy_rounded,
                          color: ApothecaryColors.amber,
                        ),
                        label: 'Proyectos',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.tune_rounded),
                        selectedIcon: Icon(
                          Icons.tune_rounded,
                          color: ApothecaryColors.coral,
                        ),
                        label: 'Ajustes',
                      ),
                    ],
                  ),
                ),
        );
      },
    );
  }
}
