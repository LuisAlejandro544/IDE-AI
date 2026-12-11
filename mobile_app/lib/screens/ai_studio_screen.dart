// Pantalla 3 `AiStudioScreen`: Asistente de programación autónomo en streaming en tiempo real.
// Muestra texto token por token (SSE), ejecución en vivo de sus 10 herramientas reales
// (estructura, leer/crear/editar líneas/eliminar archivos, terminal Alpine interactiva,
// consola Preview y servidores dev), controles compartidos y/n + Cápsula del Tiempo.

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
  final ScrollController _scrollController = ScrollController();
  bool _includeConsole = true;
  String? _handledApprovalId;
  bool _isSecurityModalOpen = false;
  int _lastScrollSignature = 0;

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
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottomIfNeeded() {
    if (!mounted || !_scrollController.hasClients) return;
    final history = widget.controller.chatHistory;
    if (history.isEmpty) return;
    final last = history.last;
    final sig = history.length * 100000 +
        last.text.length +
        last.reasoningText.length +
        last.toolLogs.length * 50 +
        (last.activeToolName?.length ?? 0);
    if (sig != _lastScrollSignature && widget.controller.isAiGenerating) {
      _lastScrollSignature = sig;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _scrollController.hasClients) {
          _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
        }
      });
    }
  }

  void _onControllerChanged() {
    final draft = widget.controller.takePendingAiDraftPrompt();
    if (draft != null && draft.isNotEmpty) {
      _promptController.text = draft;
    }

    _scrollToBottomIfNeeded();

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
    final waitingSessions = c.activeBackgroundTerminalSessions
        .where((s) => s.isRunning && s.waitingForInput)
        .toList();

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
              child: InkWell(
                onTap: () => c.openSettingsFromProject(),
                borderRadius: BorderRadius.circular(10),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 145),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: ApothecaryColors.bgElevated,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: ApothecaryColors.borderHairline,
                      ),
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
                        Flexible(
                          child: Text(
                            c.aiSettings.model,
                            overflow: TextOverflow.ellipsis,
                            maxLines: 1,
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: ApothecaryColors.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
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
                              'Agente Autónomo en Tiempo Real',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                color: ApothecaryColors.amber,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Proyecto: ${c.activeProject?.name ?? "Ninguno"}. '
                              'Transmite texto y herramientas en vivo mientras explora archivos, edita líneas exactas e interactúa con prompts (y/n) en Alpine Linux.',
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
                    controller: _scrollController,
                    padding: const EdgeInsets.all(16),
                    itemCount: c.chatHistory.length,
                    itemBuilder: (context, idx) {
                      final turn = c.chatHistory[idx];
                      return _ChatTurnBubble(
                        key: ValueKey(turn.timestamp.microsecondsSinceEpoch),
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
          if (waitingSessions.isNotEmpty)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: ApothecaryColors.bgElevated,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: ApothecaryColors.amber),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.terminal_rounded,
                        size: 16,
                        color: ApothecaryColors.amber,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Terminal esperando respuesta: ${waitingSessions.first.command}',
                          style: ApothecaryTheme.monoStyle(
                            fontSize: 11.5,
                            color: ApothecaryColors.amber,
                          ).copyWith(fontWeight: FontWeight.w700),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          minimumSize: const Size(0, 34),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          backgroundColor: ApothecaryColors.emerald,
                        ),
                        onPressed: () => c.sendTerminalInput(
                          'y',
                          targetSessionId: waitingSessions.first.sessionId,
                        ),
                        child: const Text('Sí (y)'),
                      ),
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 34),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          foregroundColor: ApothecaryColors.coral,
                          side: const BorderSide(color: ApothecaryColors.coral),
                        ),
                        onPressed: () => c.sendTerminalInput(
                          'n',
                          targetSessionId: waitingSessions.first.sessionId,
                        ),
                        child: const Text('No (n)'),
                      ),
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 34),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          foregroundColor: ApothecaryColors.honey,
                          side: const BorderSide(color: ApothecaryColors.honey),
                        ),
                        onPressed: () => c.setWorkspaceTab(
                          ProjectWorkspaceTab.terminal,
                        ),
                        child: const Text('Ir a Terminal'),
                      ),
                    ],
                  ),
                ],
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
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            decoration: const BoxDecoration(
              color: ApothecaryColors.bgPanel,
              border: Border(
                top: BorderSide(color: ApothecaryColors.borderHairline),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.psychology_rounded,
                      size: 15,
                      color: ApothecaryColors.amber,
                    ),
                    const SizedBox(width: 6),
                    const Text(
                      'Razonamiento',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: ApothecaryColors.textSecondary,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        (c.aiSettings.isMinimaxM3Model &&
                                c.aiSettings.reasoningEffort ==
                                    AiReasoningEffort.off)
                            ? 'M3.1 Flash usa mínimo (low) al desactivar'
                            : UserAiSettings.reasoningLabel(
                                c.aiSettings.reasoningEffort,
                              ),
                        textAlign: TextAlign.right,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: (c.aiSettings.isMinimaxM3Model &&
                                  c.aiSettings.reasoningEffort ==
                                      AiReasoningEffort.off)
                              ? ApothecaryColors.honey
                              : ApothecaryColors.amber,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: AiReasoningEffort.values.map((level) {
                      final selected = c.aiSettings.reasoningEffort == level;
                      return Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: InkWell(
                          onTap: c.isAiGenerating
                              ? null
                              : () => c.setAiReasoningEffort(level),
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: selected
                                  ? ApothecaryColors.bgElevated
                                  : ApothecaryColors.bgCanvas,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: selected
                                    ? ApothecaryColors.amber
                                    : ApothecaryColors.borderHairline,
                                width: selected ? 1.4 : 1,
                              ),
                            ),
                            child: Text(
                              UserAiSettings.reasoningLabel(level),
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: selected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: selected
                                    ? ApothecaryColors.amber
                                    : ApothecaryColors.textSecondary,
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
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
    super.key,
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
        : (turn.isStreaming
            ? ApothecaryColors.amber
            : (turn.isUser
                ? ApothecaryColors.amber
                : ApothecaryColors.borderHairline));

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
          Row(
            children: [
              Text(
                turn.isUser
                    ? 'Tú'
                    : (turn.isError
                        ? 'Error de AI'
                        : (turn.isStreaming
                            ? 'AmberCode AI · En vivo'
                            : 'AmberCode AI')),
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
              if (turn.isStreaming) ...[
                const SizedBox(width: 8),
                const SizedBox(
                  width: 11,
                  height: 11,
                  child: CircularProgressIndicator(
                    strokeWidth: 1.8,
                    color: ApothecaryColors.amber,
                  ),
                ),
              ],
            ],
          ),
          if (turn.activeToolName != null) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: ApothecaryColors.bgElevated,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: ApothecaryColors.amber),
              ),
              child: Row(
                children: [
                  const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: ApothecaryColors.amber,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Ejecutando ${turn.activeToolName}...',
                          style: ApothecaryTheme.monoStyle(
                            fontSize: 12,
                            color: ApothecaryColors.amber,
                          ).copyWith(fontWeight: FontWeight.w700),
                        ),
                        if (turn.activeToolArgs != null &&
                            turn.activeToolArgs!.isNotEmpty)
                          Text(
                            turn.activeToolArgs!,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: ApothecaryTheme.monoStyle(
                              fontSize: 11,
                              color: ApothecaryColors.textSecondary,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ] else if (turn.isStreaming &&
              turn.statusText != null &&
              turn.statusText!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              turn.statusText!,
              style: const TextStyle(
                fontSize: 12,
                fontStyle: FontStyle.italic,
                color: ApothecaryColors.honey,
              ),
            ),
          ],
          if (!turn.isUser && turn.hasReasoning) ...[
            const SizedBox(height: 10),
            _CollapsibleReasoningPill(
              reasoningText: turn.reasoningText,
              isStreamingThinking: turn.isStreaming && turn.text.isEmpty,
            ),
          ],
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
                        '${log.toolName} · ${log.durationMs}ms',
                        style: ApothecaryTheme.monoStyle(fontSize: 11.5),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ],
          if (turn.text.isNotEmpty || !turn.isStreaming) ...[
            const SizedBox(height: 8),
            SelectableText(
              turn.text.isEmpty && turn.isStreaming
                  ? 'Esperando respuesta del modelo...'
                  : turn.text,
              style: const TextStyle(height: 1.45),
            ),
          ],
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
            if (!turn.isStreaming) ...[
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

/// Pastilla colapsable para inspeccionar el razonamiento interno emitido por el modelo AI.
class _CollapsibleReasoningPill extends StatefulWidget {
  final String reasoningText;
  final bool isStreamingThinking;

  const _CollapsibleReasoningPill({
    required this.reasoningText,
    required this.isStreamingThinking,
  });

  @override
  State<_CollapsibleReasoningPill> createState() =>
      _CollapsibleReasoningPillState();
}

class _CollapsibleReasoningPillState extends State<_CollapsibleReasoningPill> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final trimmed = widget.reasoningText.trim();
    final accent = widget.isStreamingThinking
        ? ApothecaryColors.amber
        : ApothecaryColors.honey;
    final label = widget.isStreamingThinking
        ? 'Pensando · ${trimmed.length} car.'
        : 'Razonamiento · ${trimmed.length} car.';

    if (!_expanded) {
      return InkWell(
        onTap: () => setState(() => _expanded = true),
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: ApothecaryColors.bgElevated,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: widget.isStreamingThinking
                  ? ApothecaryColors.amber
                  : ApothecaryColors.borderHairline,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.psychology_rounded, size: 15, color: accent),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: accent,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 16,
                color: accent,
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: ApothecaryColors.bgCanvas,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: () => setState(() => _expanded = false),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  Icon(Icons.psychology_rounded, size: 15, color: accent),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      label,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: accent,
                      ),
                    ),
                  ),
                  Icon(
                    Icons.keyboard_arrow_up_rounded,
                    size: 18,
                    color: accent,
                  ),
                ],
              ),
            ),
          ),
          const Divider(height: 1),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 240),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(12),
              child: SelectableText(
                trimmed,
                style: ApothecaryTheme.monoStyle(
                  fontSize: 11.5,
                  color: ApothecaryColors.textSecondary,
                ).copyWith(height: 1.45),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
