// Widget `SnapshotSheet`: Bottom sheet modal de "Cápsula del Tiempo" para crear,
// explorar y restaurar snapshots locales del proyecto guardados automáticamente por Rust.

import 'package:material_ui/material_ui.dart';
import '../services/ide_controller.dart';
import '../theme/apothecary_theme.dart';

class SnapshotSheet extends StatelessWidget {
  final IdeController controller;

  const SnapshotSheet({super.key, required this.controller});

  static Future<void> show(BuildContext context, IdeController controller) async {
    await controller.refreshSnapshots();
    if (!context.mounted) return;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: ApothecaryColors.bgPanel,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => SizedBox(
        height: MediaQuery.of(context).size.height * 0.68,
        child: SnapshotSheet(controller: controller),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final snaps = controller.projectSnapshots;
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
              padding: const EdgeInsets.fromLTRB(20, 14, 14, 10),
              child: Row(
                children: [
                  const Icon(Icons.history_rounded, color: ApothecaryColors.amber),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Cápsula del Tiempo',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          'Snapshots automáticos antes de cambios AI',
                          style: TextStyle(
                            fontSize: 12,
                            color: ApothecaryColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: ApothecaryColors.emerald,
                      foregroundColor: ApothecaryColors.bgCanvas,
                    ),
                    onPressed: () =>
                        controller.createManualSnapshot('Punto manual'),
                    icon: const Icon(Icons.bookmark_add_rounded, size: 18),
                    label: const Text('Guardar'),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: snaps.isEmpty
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          'Aún no hay snapshots guardados. Se crearán automáticamente cuando la AI modifique el proyecto.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: ApothecaryColors.textSecondary),
                        ),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.all(14),
                      itemCount: snaps.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (ctx, idx) {
                        final s = snaps[idx];
                        return Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: ApothecaryColors.bgElevated,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: ApothecaryColors.borderHairline,
                            ),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      s.label,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      '${s.id} · ${s.fileCount} archivos',
                                      style: ApothecaryTheme.monoStyle(
                                        fontSize: 11,
                                        color: ApothecaryColors.textMuted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: ApothecaryColors.amber,
                                  side: const BorderSide(
                                    color: ApothecaryColors.amber,
                                  ),
                                ),
                                onPressed: () async {
                                  await controller.restoreSnapshotById(s.id);
                                  if (ctx.mounted) {
                                    Navigator.pop(ctx);
                                    ScaffoldMessenger.of(ctx).showSnackBar(
                                      const SnackBar(
                                        backgroundColor:
                                            ApothecaryColors.emerald,
                                        content: Text(
                                          'Proyecto restaurado al snapshot seleccionado.',
                                          style: TextStyle(
                                            color: ApothecaryColors.bgCanvas,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    );
                                  }
                                },
                                child: const Text('Restaurar'),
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
