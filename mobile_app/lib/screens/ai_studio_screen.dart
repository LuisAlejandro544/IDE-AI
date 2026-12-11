// Pantalla 3 `AiStudioScreen`: Asistente de programación autónomo con herramientas reales
// (ver estructura, leer/crear/editar líneas exactas/eliminar archivos, terminal Alpine Linux,
// consola Preview y servidores dev) + Cápsula del Tiempo para revertir cambios con un toque.

import 'package:material_ui/material_ui.dart';
import '../models/ide_models.dart';
import '../services/ide_controller.dart';
import '../src/rust/api/models.dart';
import '../theme/apothecary_theme.dart';
import '../widgets/security_approval_sheet.dart';
import '../widgets/snapshot_sheet.dart';

class AiStudioScreen extends StatefulWidget {
  final IdeController controller;

  const AiStudioScreen({super.key, required this.controller});

  @override
  State<AiStudioScreen> createState() => _AiStudioScreenState();
}

class _AiStudioScreenState extends State<AiStudioScreen> {
  final TextEditingController _promptController = TextEditingController();
  bool _includeConsole = true;
  String? _handledApprovalId;
  bool _isSecurityModalOpen = false;

  static const List<String> _quickPrompts = [
    'Inspecciona la estructura del proyecto y dime qué mejoras necesita',
    'Crea un servidor Node.js o Python en Linux y pruébalo en Preview',
    'Mejora el diseño CSS con estilo cálido ámbar y esmeralda',
    'Revisa la consola Preview y corrige cualquier error en el código',
  ];

  @override
  void initState() {
    super.initState();
    _onControllerChanged();
    widget.controller.addListener(_onControllerChanged);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    _promptController.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    final draft = widget.controller.takePendingAiDraftPrompt();
    if (draft != null && draft.isNotEmpty) {
      _promptController.text = draft;
    }

    final pending = widget.controller.pendingSecurityApproval;
    if (pending != null &&
        !_isSecurityModalOpen &&
        _handledApprovalId != pending.approvalId) {
      _handledApprovalId = pending.approvalId;
      _isSecurityModalOpen = true;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) {
          _isSecurityModalOpen = false;
          return;
        }
        try {
          final approved = await SecurityApprovalSheet.showApprovalModal(
            context,
            pending,
          );
          await widget.controller.resolvePendingSecurityApproval(approved);
        } finally {
          _isSecurityModalOpen = false;
        }
        if (mounted) {
          _onControllerChanged();
        }
      });
    }
  }

  Future<void> _submit([String? overridePrompt]) async {
    final text = (overridePrompt ?? _promptController.text).trim();
    if (text.isEmpty ||
        widget.controller.isAiGenerating ||
        widget.controller.pendingSecurityApproval != null) {
      return;
    }
    if (overridePrompt == null) {
      _promptController.clear();
    }
    await widget.controller.sendAiPrompt(
      text,
      includeConsoleLogs: _includeConsole,
    );
  }

  void _showToolLogModal(AiToolCallLog log) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: ApothecaryColors.bgPanel,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => SizedBox(
        height: MediaQuery.of(context).size.height * 0.65,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    log.success ? Icons.check_circle_rounded : Icons.error_rounded,
                    color: log.success
                        ? ApothecaryColors.emerald
                        : ApothecaryColors.coral,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${log.toolName} (${log.durationMs} ms)',
                      style: ApothecaryTheme.monoStyle(
                        fontSize: 14,
                        color: ApothecaryColors.amber,
                      ).copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const Divider(),
              const Text(
                'Argumentos:',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: ApothecaryColors.textSecondary,
                ),
              ),
              const SizedBox(height: 6),
              SelectableText(
                log.argumentsSummary,
                style: ApothecaryTheme.monoStyle(fontSize: 12),
              ),
              const SizedBox(height: 14),
              const Text(
                'Resultado:',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: ApothecaryColors.textSecondary,
                ),
              ),
              const SizedBox(height: 6),
              Expanded(
                child: SingleChildScrollView(
                  child: SelectableText(
                    log.resultSummary,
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
          IconButton(
            tooltip: 'Cápsula del Tiempo (Snapshots)',
            onPressed: () => SnapshotSheet.show(context, c),
            icon: const Icon(
              Icons.history_rounded,
              color: ApothecaryColors.honey,
            ),
          ),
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
                              'Agente Autónomo con Entorno Linux',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                color: ApothecaryColors.amber,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Proyecto: ${c.activeProject?.name ?? "Ninguno"}. '
                              'La AI tiene herramientas reales para explorar tu proyecto, leer archivos, crear/editar líneas exactas, borrar archivos y ejecutar comandos en Alpine Linux (/workspace).',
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
                        onInspectTool: _showToolLogModal,
                        onApplyChanges: () => c.applyAiTurnChanges(idx),
                        onRestoreSnapshot: turn.snapshotId == null
                            ? null
                            : () => c.restoreSnapshotById(
                                  turn.snapshotId!,
                                  turnIndex: idx,
                                ),
                        onOpenSuggestedServer: turn.suggestedPreviewUrl == null
                            ? null
                            : () {
                                c.connectPreviewToUrl(turn.suggestedPreviewUrl);
                                c.setWorkspaceTab(ProjectWorkspaceTab.preview);
                              },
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
          if (c.consoleLogs.isNotEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              color: ApothecaryColors.bgPanel,
              child: Row(
                children: [
                  const Icon(
                    Icons.terminal_rounded,
                    size: 15,
                    color: ApothecaryColors.honey,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Consola Preview (${c.consoleLogs.length} registros)',
                      style: const TextStyle(
                        fontSize: 12,
                        color: ApothecaryColors.textSecondary,
                      ),
                    ),
                  ),
                  Switch(
                    value: _includeConsole,
                    activeThumbColor: ApothecaryColors.emerald,
                    onChanged: (v) => setState(() => _includeConsole = v),
                  ),
                ],
              ),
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
                      hintText:
                          'Pide cambios, depuración o comandos Linux a la AI...',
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
                    onPressed: (c.isAiGenerating ||
                            c.pendingSecurityApproval != null)
                        ? null
                        : () => _submit(),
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
  final ValueChanged<AiToolCallLog> onInspectTool;
  final VoidCallback onApplyChanges;
  final VoidCallback? onRestoreSnapshot;
  final VoidCallback? onOpenSuggestedServer;
  final VoidCallback onOpenPreview;

  const _ChatTurnBubble({
    required this.turn,
    required this.onPreviewFile,
    required this.onInspectTool,
    required this.onApplyChanges,
    required this.onRestoreSnapshot,
    required this.onOpenSuggestedServer,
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
          if (turn.toolLogs.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              'Herramientas ejecutadas (${turn.toolLogs.length}):',
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: ApothecaryColors.honey,
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: turn.toolLogs
                  .map(
                    (log) => OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: log.success
                            ? ApothecaryColors.emerald
                            : ApothecaryColors.coral,
                        side: BorderSide(
                          color: log.success
                              ? ApothecaryColors.borderHairline
                              : ApothecaryColors.coral,
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                      ),
                      onPressed: () => onInspectTool(log),
                      icon: Icon(
                        log.success
                            ? Icons.build_circle_rounded
                            : Icons.error_outline_rounded,
                        size: 15,
                      ),
                      label: Text(
                        log.toolName,
                        style: ApothecaryTheme.monoStyle(fontSize: 11.5),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ],
          const SizedBox(height: 8),
          SelectableText(
            turn.text,
            style: const TextStyle(height: 1.45),
          ),
          if (turn.securityWarnings.isNotEmpty) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: ApothecaryColors.amber,
                side: const BorderSide(color: ApothecaryColors.amber),
              ),
              onPressed: () => SecurityApprovalSheet.showWarningsList(
                context,
                turn.securityWarnings,
              ),
              icon: const Icon(Icons.shield_outlined, size: 17),
              label: Text(
                '${turn.securityWarnings.length} advertencia(s) de descarga',
              ),
            ),
          ],
          if (turn.touchedFiles.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              'Modificados en disco: ${turn.touchedFiles.join(', ')}',
              style: ApothecaryTheme.monoStyle(
                fontSize: 11.5,
                color: ApothecaryColors.emerald,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: ApothecaryColors.emerald,
                    side: const BorderSide(color: ApothecaryColors.emerald),
                  ),
                  onPressed: onOpenPreview,
                  icon: const Icon(Icons.play_arrow_rounded, size: 17),
                  label: const Text('Ver Preview'),
                ),
                if (onOpenSuggestedServer != null)
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: ApothecaryColors.emerald,
                    ),
                    onPressed: onOpenSuggestedServer,
                    icon: const Icon(Icons.dns_rounded, size: 17),
                    label: const Text('Abrir Servidor Linux'),
                  ),
                if (onRestoreSnapshot != null)
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: turn.snapshotRestored
                          ? ApothecaryColors.textMuted
                          : ApothecaryColors.coral,
                      side: BorderSide(
                        color: turn.snapshotRestored
                            ? ApothecaryColors.borderHairline
                            : ApothecaryColors.coral,
                      ),
                    ),
                    onPressed:
                        turn.snapshotRestored ? null : onRestoreSnapshot,
                    icon: const Icon(Icons.undo_rounded, size: 17),
                    label: Text(
                      turn.snapshotRestored
                          ? 'Cambios Revertidos'
                          : 'Revertir Snapshot',
                    ),
                  ),
              ],
            ),
          ],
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
                      turn.applied
                          ? Icons.check_rounded
                          : Icons.download_done_rounded,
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
