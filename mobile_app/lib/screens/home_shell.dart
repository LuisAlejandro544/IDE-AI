// Shell principal `HomeShell`: Navegación modular de 5 pantallas independientes
// (Proyectos, Editor, AI Studio, Preview, Ajustes) para evitar interfaces amontonadas
// en una sola vista y mantener cada flujo limpio y táctil.

import 'package:material_ui/material_ui.dart';
import '../services/ide_controller.dart';
import '../theme/apothecary_theme.dart';
import 'ai_studio_screen.dart';
import 'editor_screen.dart';
import 'preview_screen.dart';
import 'projects_screen.dart';
import 'settings_screen.dart';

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

        return Scaffold(
          body: IndexedStack(
            index: controller.currentNavIndex,
            children: [
              ProjectsScreen(controller: controller),
              EditorScreen(controller: controller),
              AiStudioScreen(controller: controller),
              PreviewScreen(controller: controller),
              SettingsScreen(controller: controller),
            ],
          ),
          bottomNavigationBar: NavigationBar(
            backgroundColor: ApothecaryColors.bgPanel,
            indicatorColor: ApothecaryColors.bgElevated,
            selectedIndex: controller.currentNavIndex,
            onDestinationSelected: controller.setNavIndex,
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
                icon: Icon(Icons.play_circle_outline_rounded),
                selectedIcon: Icon(
                  Icons.play_circle_rounded,
                  color: ApothecaryColors.emerald,
                ),
                label: 'Preview',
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
        );
      },
    );
  }
}
