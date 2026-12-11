// Pantalla 3 `AiStudioScreen`: Asistente de programación web con AI usando la API Key
// propia del usuario. Muestra el historial de conversación, archivos generados por la AI,
// vista previa emergente de código propuesto y botón directo para aplicar los cambios al proyecto.

import 'package:material_ui/material_ui.dart';
import '../models/ide_models.dart';
import '../services/ide_controller.dart';
import '../src/rust/api/models.dart';
import '../theme/apothecary_theme.dart';

class AiStudioScreen extends StatefulWidget {
  final IdeController controller;

  const AiStudioScreen({super.key, required this.controller});

  @override
  State<AiStudioScreen> createState() => _AiStudioScreenState();
}

class _AiStudioScreenState extends State<AiStudioScreen> {
  final TextEditingController _promptController = TextEditingController();

  static const List<String> _quickPrompts = [
    'Crea una calculadora moderna con botones grandes para móvil',
    'Mejora el diseño CSS con estilo cálido ámbar y esmeralda',
    'Agrega animaciones suaves y almacenamiento en localStorage',
    'Revisa errores de JavaScript en el proyecto actual',
  ];

  @override
  void dispose() {
    _promptController.dispose();
    super.dispose();
  }

  Future<void> _submit([String? overridePrompt]) async {
    final text = (overridePrompt ?? _promptController.text).trim();
    if (text.isEmpty || widget.controller.isAiGenerating) return;
    if (overridePrompt == null) {
      _promptController.clear();
    }
    await widget.controller.sendAiPrompt(text);
  }

  void _showCodePreviewModal(ProposedFileChange file) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: ApothecaryColors.bgPanel,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => SizedBox(
        height: MediaQuery.of(context).size.height * 0.72,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    file.relativePath,
                    style: ApothecaryTheme.monoStyle(
                      fontSize: 14,
                      color: ApothecaryColors.amber,
                    ).copyWith(fontWeight: FontWeight.w700),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const Divider(),
              Expanded(
                child: SingleChildScrollView(
                  child: SelectableText(
                    file.content,
                    style: ApothecaryTheme.monoStyle(fontSize: 12.5),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final hasKey = c.aiSettings.hasApiKey;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Volver a Proyectos',
          onPressed: () => c.exitProjectWorkspace(),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'AI Studio',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            if (c.activeProject != null)
              Text(
                c.activeProject!.name,
                style: const TextStyle(
                  fontSize: 11,
                  color: ApothecaryColors.textSecondary,
                ),
                overflow: TextOverflow.ellipsis,
              ),
          ],
        ),
        actions: [
          if (hasKey)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: ApothecaryColors.bgElevated,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: ApothecaryColors.borderHairline),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.verified_user_rounded,
                      size: 15,
                      color: ApothecaryColors.emerald,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      c.aiSettings.model,
                      style: const TextStyle(
                        fontSize: 12,
                        color: ApothecaryColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            TextButton.icon(
              onPressed: () => c.openSettingsFromProject(),
              icon: const Icon(
                Icons.vpn_key_rounded,
                size: 18,
                color: ApothecaryColors.coral,
              ),
              label: const Text(
                'Sin API Key',
                style: TextStyle(color: ApothecaryColors.coral),
              ),
            ),
        ],
      ),
      body: Column(
        children: [
          if (!hasKey)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: ApothecaryColors.bgElevated,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: ApothecaryColors.coral),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.key_rounded,
                    color: ApothecaryColors.coral,
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text(
                      'Agrega tu propia API Key en Ajustes para programar con AI.',
                      style: TextStyle(fontSize: 13),
                    ),
                  ),
                  TextButton(
                    onPressed: () => c.openSettingsFromProject(),
                    child: const Text(
                      'Ir a Ajustes',
                      style: TextStyle(
                        color: ApothecaryColors.amber,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          Expanded(
            child: c.chatHistory.isEmpty
                ? ListView(
                    padding: const EdgeInsets.all(18),
                    children: [
                      Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: ApothecaryColors.bgPanel,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: ApothecaryColors.borderHairline,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Co-programador Web en tu Móvil',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                color: ApothecaryColors.amber,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Proyecto actual: ${c.activeProject?.name ?? "Ninguno"}. '
                              'La AI lee tus archivos HTML/CSS/JS y genera cambios completos listos para aplicar y probar.',
                              style: const TextStyle(
                                color: ApothecaryColors.textSecondary,
                                height: 1.45,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      const Text(
                        'Ideas rápidas para empezar',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: ApothecaryColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 10),
                      ..._quickPrompts.map(
                        (prompt) => Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: InkWell(
                            onTap: hasKey ? () => _submit(prompt) : null,
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: ApothecaryColors.bgPanel,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: ApothecaryColors.borderHairline,
                                ),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.bolt_rounded,
                                    color: ApothecaryColors.emerald,
                                    size: 18,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(child: Text(prompt)),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: c.chatHistory.length,
                    itemBuilder: (context, idx) {
                      final turn = c.chatHistory[idx];
                      return _ChatTurnBubble(
                        turn: turn,
                        onPreviewFile: _showCodePreviewModal,
                        onApplyChanges: () => c.applyAiTurnChanges(idx),
                        onOpenPreview: () =>
                            c.setWorkspaceTab(ProjectWorkspaceTab.preview),
                      );
                    },
                  ),
          ),
          if (c.isAiGenerating)
            const LinearProgressIndicator(
              color: ApothecaryColors.amber,
              backgroundColor: ApothecaryColors.bgPanel,
            ),
          Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
            decoration: const BoxDecoration(
              color: ApothecaryColors.bgPanel,
              border: Border(
                top: BorderSide(color: ApothecaryColors.borderHairline),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _promptController,
                    minLines: 1,
                    maxLines: 4,
                    decoration: const InputDecoration(
                      hintText: 'Describe qué app web o cambio quieres crear...',
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                SizedBox(
                  height: 48,
                  width: 48,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      padding: EdgeInsets.zero,
                    ),
                    onPressed: c.isAiGenerating ? null : () => _submit(),
                    child: const Icon(Icons.send_rounded),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ChatTurnBubble extends StatelessWidget {
  final AiChatTurn turn;
  final ValueChanged<ProposedFileChange> onPreviewFile;
  final VoidCallback onApplyChanges;
  final VoidCallback onOpenPreview;

  const _ChatTurnBubble({
    required this.turn,
    required this.onPreviewFile,
    required this.onApplyChanges,
    required this.onOpenPreview,
  });

  @override
  Widget build(BuildContext context) {
    final borderColor = turn.isError
        ? ApothecaryColors.coral
        : (turn.isUser
            ? ApothecaryColors.amber
            : ApothecaryColors.borderHairline);

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: turn.isUser
            ? ApothecaryColors.bgElevated
            : ApothecaryColors.bgPanel,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            turn.isUser ? 'Tú' : (turn.isError ? 'Error de AI' : 'AmberCode AI'),
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: turn.isError
                  ? ApothecaryColors.coral
                  : (turn.isUser
                      ? ApothecaryColors.amber
                      : ApothecaryColors.emerald),
            ),
          ),
          const SizedBox(height: 6),
          SelectableText(
            turn.text,
            style: const TextStyle(height: 1.45),
          ),
          if (turn.proposedFiles.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Text(
              'Archivos generados:',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: ApothecaryColors.honey,
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: turn.proposedFiles
                  .map(
                    (f) => OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: ApothecaryColors.textPrimary,
                        side: const BorderSide(
                          color: ApothecaryColors.borderHairline,
                        ),
                      ),
                      onPressed: () => onPreviewFile(f),
                      icon: const Icon(Icons.visibility_rounded, size: 16),
                      label: Text(
                        f.relativePath,
                        style: ApothecaryTheme.monoStyle(fontSize: 12),
                      ),
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: turn.applied
                          ? ApothecaryColors.emerald
                          : ApothecaryColors.amber,
                    ),
                    onPressed: turn.applied ? null : onApplyChanges,
                    icon: Icon(
                      turn.applied ? Icons.check_rounded : Icons.download_done_rounded,
                    ),
                    label: Text(
                      turn.applied ? 'Cambios Aplicados' : 'Aplicar al Proyecto',
                    ),
                  ),
                ),
                if (turn.applied) ...[
                  const SizedBox(width: 10),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: ApothecaryColors.emerald,
                      side: const BorderSide(color: ApothecaryColors.emerald),
                      minimumSize: const Size(0, 48),
                    ),
                    onPressed: onOpenPreview,
                    child: const Text('Ver App'),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }
}
