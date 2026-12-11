// Pantalla `TerminalScreen`: Entorno Linux real (Alpine + PRoot) interactivo y compartido.
// Transmite salida en tiempo real, soporta entrada estándar interactiva (`y/n`, texto,
// Enter, `CTRL+C`, `CTRL+D`) tanto para comandos del usuario como sesiones iniciadas
// por AI Studio, además de instalar paquetes (`apk`) y gestionar servidores dev.

import 'package:material_ui/material_ui.dart';
import '../models/ide_models.dart';
import '../services/ide_controller.dart';
import '../src/rust/api/models.dart';
import '../theme/apothecary_theme.dart';
import '../widgets/security_approval_sheet.dart';

class TerminalScreen extends StatefulWidget {
  final IdeController controller;

  const TerminalScreen({super.key, required this.controller});

  @override
  State<TerminalScreen> createState() => _TerminalScreenState();
}

class _TerminalScreenState extends State<TerminalScreen> {
  final TextEditingController _cmdController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  int _lastOutputLen = 0;

  static const List<String> _shellQuickSymbols = [
    '|',
    '>',
    '&&',
    '/',
    '-',
    '~',
    'ls -la',
    'pwd',
  ];

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onControllerUpdated);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerUpdated);
    _cmdController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onControllerUpdated() {
    final liveLen = (widget.controller.activeTerminalSession?.output.length ?? 0) +
        widget.controller.terminalHistory.length * 1000;
    if (liveLen != _lastOutputLen) {
      _lastOutputLen = liveLen;
      _scrollToBottom();
    }
  }

  void _scrollToBottom() {
    if (!mounted || !_scrollController.hasClients) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
        );
      }
    });
  }

  String? _activeInteractiveTargetId() {
    final c = widget.controller;
    if (c.activeTerminalSession != null &&
        c.activeTerminalSession!.sessionId.isNotEmpty) {
      return c.activeTerminalSession!.sessionId;
    }
    if (c.activeBackgroundTerminalSessions.isNotEmpty) {
      return c.activeBackgroundTerminalSessions.first.sessionId;
    }
    return null;
  }

  Future<void> _submitBar([String? overrideText]) async {
    final c = widget.controller;
    final interactiveTargetId = _activeInteractiveTargetId();
    final raw = overrideText ?? _cmdController.text;

    if (interactiveTargetId != null) {
      if (overrideText == null) {
        _cmdController.clear();
      }
      await c.sendTerminalInput(
        raw,
        targetSessionId: interactiveTargetId,
        appendNewline: true,
      );
      _scrollToBottom();
      return;
    }

    final cmd = raw.trim();
    if (cmd.isEmpty || c.isTerminalRunning) return;
    if (overrideText == null) {
      _cmdController.clear();
    }
    await c.runTerminalCommand(cmd);
    _scrollToBottom();
  }

  Future<void> _sendQuickControl(String value, {String? sessionId}) async {
    final targetId = sessionId ?? _activeInteractiveTargetId();
    if (targetId == null) return;
    await widget.controller.sendTerminalInput(
      value,
      targetSessionId: targetId,
      appendNewline: true,
    );
    _scrollToBottom();
  }

  void _insertSymbol(String sym) {
    final text = _cmdController.text;
    final sel = _cmdController.selection;
    final start = sel.isValid ? sel.start : text.length;
    final end = sel.isValid ? sel.end : text.length;
    final updated = text.replaceRange(start, end, sym);
    _cmdController.value = TextEditingValue(
      text: updated,
      selection: TextSelection.collapsed(offset: start + sym.length),
    );
  }

  Future<void> _runSecurityAudit() async {
    try {
      final report = await widget.controller.runProjectSecurityScan();
      if (!mounted || report == null) return;
      await SecurityApprovalSheet.showAuditReport(context, report);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: ApothecaryColors.coral,
          content: Text('Error al escanear el proyecto: $e'),
        ),
      );
    }
  }

  void _showPackagesSheet() {
    final packs = [
      (
        title: 'Node.js + npm',
        subtitle: 'JavaScript/TypeScript, Vite, Express y paquetes npm',
        cmd: 'apk update && apk add --no-cache nodejs npm',
      ),
      (
        title: 'Python 3 + pip',
        subtitle: 'Scripts Python, FastAPI/Flask y servidor HTTP integrado',
        cmd: 'apk update && apk add --no-cache python3 py3-pip',
      ),
      (
        title: 'Git + cURL',
        subtitle: 'Control de versiones, clonar repositorios y descargas CLI',
        cmd: 'apk update && apk add --no-cache git curl',
      ),
      (
        title: 'Build Base (GCC + Make)',
        subtitle: 'Compilación C/C++ y dependencias nativas en Alpine',
        cmd: 'apk update && apk add --no-cache build-base',
      ),
    ];

    showModalBottomSheet(
      context: context,
      backgroundColor: ApothecaryColors.bgPanel,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Instalar Herramientas en Alpine Linux',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            const Text(
              'Se instalarán dentro del entorno aislado del dispositivo vía apk.',
              style: TextStyle(
                fontSize: 12.5,
                color: ApothecaryColors.textSecondary,
              ),
            ),
            const SizedBox(height: 14),
            ...packs.map(
              (p) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  tileColor: ApothecaryColors.bgElevated,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: const BorderSide(color: ApothecaryColors.borderHairline),
                  ),
                  leading: const Icon(
                    Icons.inventory_2_rounded,
                    color: ApothecaryColors.amber,
                  ),
                  title: Text(
                    p.title,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    p.subtitle,
                    style: const TextStyle(
                      fontSize: 12,
                      color: ApothecaryColors.textSecondary,
                    ),
                  ),
                  trailing: const Icon(
                    Icons.download_rounded,
                    color: ApothecaryColors.emerald,
                  ),
                  onTap: () {
                    Navigator.pop(ctx);
                    widget.controller.runTerminalCommand(p.cmd);
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showServersSheet() {
    final c = widget.controller;
    final cmdCtrl = TextEditingController(text: 'python3 -m http.server 8080');
    final portCtrl = TextEditingController(text: '8080');

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: ApothecaryColors.bgPanel,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => AnimatedBuilder(
        animation: c,
        builder: (ctx, _) => Padding(
          padding: EdgeInsets.fromLTRB(
            18,
            18,
            18,
            18 + MediaQuery.of(ctx).viewInsets.bottom,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Servidores Linux en Segundo Plano',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Lanza Node, Python o Vite dentro de /workspace y conéctalo directo a Preview.',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: ApothecaryColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: cmdCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Comando del servidor',
                    hintText: 'node server.js',
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    SizedBox(
                      width: 110,
                      child: TextField(
                        controller: portCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Puerto'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () async {
                          final port = int.tryParse(portCtrl.text.trim()) ?? 8080;
                          try {
                            await c.startBackgroundServer(
                              cmdCtrl.text.trim(),
                              port,
                            );
                          } catch (e) {
                            if (ctx.mounted) {
                              ScaffoldMessenger.of(ctx).showSnackBar(
                                SnackBar(
                                  backgroundColor: ApothecaryColors.coral,
                                  content: Text('$e'),
                                ),
                              );
                            }
                          }
                        },
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: const Text('Iniciar Servidor'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                const Divider(),
                const SizedBox(height: 8),
                if (c.linuxStatus.activeServers.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      'No hay servidores Linux activos ahora mismo.',
                      style: TextStyle(color: ApothecaryColors.textMuted),
                    ),
                  )
                else
                  ...c.linuxStatus.activeServers.map(
                    (srv) => Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: ApothecaryColors.bgElevated,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: srv.isRunning
                              ? ApothecaryColors.emerald
                              : ApothecaryColors.borderHairline,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  srv.url,
                                  style: ApothecaryTheme.monoStyle(
                                    fontSize: 13,
                                    color: ApothecaryColors.amber,
                                  ).copyWith(fontWeight: FontWeight.w700),
                                ),
                              ),
                              Text(
                                srv.isRunning ? 'ACTIVO' : 'DETENIDO',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: srv.isRunning
                                      ? ApothecaryColors.emerald
                                      : ApothecaryColors.coral,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            srv.command,
                            style: ApothecaryTheme.monoStyle(
                              fontSize: 11.5,
                              color: ApothecaryColors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              if (srv.isRunning)
                                OutlinedButton(
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: ApothecaryColors.emerald,
                                    side: const BorderSide(
                                      color: ApothecaryColors.emerald,
                                    ),
                                  ),
                                  onPressed: () {
                                    c.connectPreviewToUrl(srv.url);
                                    Navigator.pop(ctx);
                                    c.setWorkspaceTab(
                                        ProjectWorkspaceTab.preview);
                                  },
                                  child: const Text('Ver en Preview'),
                                ),
                              const SizedBox(width: 8),
                              TextButton(
                                onPressed: () => c.stopBackgroundServer(srv.id),
                                child: const Text(
                                  'Detener',
                                  style: TextStyle(color: ApothecaryColors.coral),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final status = c.linuxStatus;
    final archLabel = status.is64Bit ? 'ARM64' : 'ARM32';
    final serverCount =
        status.activeServers.where((s) => s.isRunning).length;

    final liveSession = c.activeTerminalSession;
    final sharedAiSessions = c.activeBackgroundTerminalSessions
        .where((s) => s.isRunning && s.sessionId != liveSession?.sessionId)
        .toList();
    final hasInteractiveSession =
        (liveSession != null && liveSession.sessionId.isNotEmpty) ||
            sharedAiSessions.isNotEmpty;

    final totalEntries = c.terminalHistory.length +
        (liveSession != null ? 1 : 0) +
        sharedAiSessions.length;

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
              'Terminal Linux',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            Text(
              'Alpine $archLabel · /workspace · Interactiva',
              style: const TextStyle(
                fontSize: 11,
                color: ApothecaryColors.textSecondary,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Escáner YARA-X + OSV.dev',
            onPressed: c.isSecurityScanning ? null : _runSecurityAudit,
            icon: const Icon(
              Icons.shield_rounded,
              color: ApothecaryColors.honey,
            ),
          ),
          IconButton(
            tooltip: 'Servidores en segundo plano',
            onPressed: _showServersSheet,
            icon: Badge(
              isLabelVisible: serverCount > 0,
              label: Text('$serverCount'),
              backgroundColor: ApothecaryColors.emerald,
              child: const Icon(
                Icons.dns_rounded,
                color: ApothecaryColors.amber,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Instalar paquetes Alpine',
            onPressed: _showPackagesSheet,
            icon: const Icon(
              Icons.extension_rounded,
              color: ApothecaryColors.emerald,
            ),
          ),
          IconButton(
            tooltip: 'Limpiar consola',
            onPressed: c.clearTerminalHistory,
            icon: const Icon(
              Icons.delete_sweep_rounded,
              color: ApothecaryColors.textSecondary,
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            color: ApothecaryColors.bgPanel,
            child: Row(
              children: [
                Icon(
                  status.isRootfsReady
                      ? Icons.check_circle_rounded
                      : (c.isLinuxInitializing
                          ? Icons.downloading_rounded
                          : Icons.warning_amber_rounded),
                  size: 16,
                  color: status.isRootfsReady
                      ? ApothecaryColors.emerald
                      : (status.hasProotBinary
                          ? ApothecaryColors.amber
                          : ApothecaryColors.coral),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    c.isLinuxInitializing
                        ? 'Extrayendo Alpine Linux ($archLabel) por primera vez...'
                        : (status.isRootfsReady
                            ? 'PRoot + Alpine interactivo · ${c.activeProject?.name ?? ""}'
                            : (status.hasProotBinary
                                ? 'Alpine listo para extraer en el primer comando.'
                                : 'PRoot requiere compilación APK completa desde Android CI.')),
                    style: ApothecaryTheme.monoStyle(
                      fontSize: 11.5,
                      color: ApothecaryColors.textSecondary,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (!status.isRootfsReady &&
                    status.hasProotBinary &&
                    !c.isLinuxInitializing)
                  TextButton(
                    onPressed: c.ensureLinuxInitialized,
                    child: const Text(
                      'Preparar',
                      style: TextStyle(color: ApothecaryColors.amber),
                    ),
                  ),
              ],
            ),
          ),
          if (c.isLinuxInitializing || c.isTerminalRunning || c.isSecurityScanning)
            const LinearProgressIndicator(
              color: ApothecaryColors.emerald,
              backgroundColor: ApothecaryColors.bgPanel,
            ),
          Expanded(
            child: totalEntries == 0
                ? ListView(
                    padding: const EdgeInsets.all(18),
                    children: [
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: ApothecaryColors.bgPanel,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: ApothecaryColors.borderHairline,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Shell Alpine Linux Interactiva',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: ApothecaryColors.amber,
                              ),
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'Tu proyecto está montado en /workspace. Tanto tú como la AI pueden ejecutar comandos interactivos, responder y/n, enviar texto a stdin o cancelar con Ctrl+C.',
                              style: TextStyle(
                                color: ApothecaryColors.textSecondary,
                                height: 1.45,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                'uname -a && ls -la',
                                'cat /etc/os-release',
                                'apk update',
                              ]
                                  .map(
                                    (cmd) => ActionChip(
                                      backgroundColor:
                                          ApothecaryColors.bgElevated,
                                      side: const BorderSide(
                                        color: ApothecaryColors.borderHairline,
                                      ),
                                      label: Text(
                                        cmd,
                                        style: ApothecaryTheme.monoStyle(
                                          fontSize: 12,
                                          color: ApothecaryColors.emerald,
                                        ),
                                      ),
                                      onPressed: () => _submitBar(cmd),
                                    ),
                                  )
                                  .toList(),
                            ),
                          ],
                        ),
                      ),
                    ],
                  )
                : ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.all(14),
                    itemCount: totalEntries,
                    itemBuilder: (_, idx) {
                      if (idx < c.terminalHistory.length) {
                        final entry = c.terminalHistory[idx];
                        final ok = entry.exitCode == 0 && !entry.timedOut;
                        return _CompletedTerminalCard(entry: entry, ok: ok);
                      }

                      final liveOffset = idx - c.terminalHistory.length;
                      if (liveSession != null && liveOffset == 0) {
                        return _LiveTerminalCard(
                          session: liveSession,
                          onQuickInput: (val) => _sendQuickControl(
                            val,
                            sessionId: liveSession.sessionId,
                          ),
                          onStop: () => c.stopActiveTerminalSession(
                            targetSessionId: liveSession.sessionId,
                          ),
                        );
                      }

                      final sharedIdx = liveOffset - (liveSession != null ? 1 : 0);
                      final shared = sharedAiSessions[sharedIdx];
                      return _SharedAiSessionCard(
                        session: shared,
                        onQuickInput: (val) => _sendQuickControl(
                          val,
                          sessionId: shared.sessionId,
                        ),
                        onStop: () => c.stopActiveTerminalSession(
                          targetSessionId: shared.sessionId,
                        ),
                      );
                    },
                  ),
          ),
          Container(
            height: 42,
            color: ApothecaryColors.bgPanel,
            child: hasInteractiveSession
                ? ListView(
                    scrollDirection: Axis.horizontal,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    children: [
                      _InteractiveChip(
                        label: 'Sí (y)',
                        color: ApothecaryColors.emerald,
                        onTap: () => _sendQuickControl('y'),
                      ),
                      const SizedBox(width: 6),
                      _InteractiveChip(
                        label: 'No (n)',
                        color: ApothecaryColors.coral,
                        onTap: () => _sendQuickControl('n'),
                      ),
                      const SizedBox(width: 6),
                      _InteractiveChip(
                        label: 'Enter',
                        color: ApothecaryColors.amber,
                        onTap: () => _sendQuickControl(''),
                      ),
                      const SizedBox(width: 6),
                      _InteractiveChip(
                        label: 'CTRL+C',
                        color: ApothecaryColors.coral,
                        onTap: () => _sendQuickControl('CTRL+C'),
                      ),
                      const SizedBox(width: 6),
                      _InteractiveChip(
                        label: 'CTRL+D',
                        color: ApothecaryColors.honey,
                        onTap: () => _sendQuickControl('CTRL+D'),
                      ),
                    ],
                  )
                : ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    itemCount: _shellQuickSymbols.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 6),
                    itemBuilder: (_, idx) {
                      final sym = _shellQuickSymbols[idx];
                      return InkWell(
                        onTap: () => _insertSymbol(sym),
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: ApothecaryColors.bgElevated,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: ApothecaryColors.borderHairline,
                            ),
                          ),
                          child: Text(
                            sym,
                            style: ApothecaryTheme.monoStyle(
                              fontSize: 12,
                              color: ApothecaryColors.honey,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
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
                    controller: _cmdController,
                    style: ApothecaryTheme.monoStyle(fontSize: 13),
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _submitBar(),
                    decoration: InputDecoration(
                      hintText: hasInteractiveSession
                          ? 'Responder a la sesión activa (y, n, texto)...'
                          : 'Comando Linux en /workspace...',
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
                      backgroundColor: hasInteractiveSession
                          ? ApothecaryColors.amber
                          : ApothecaryColors.emerald,
                    ),
                    onPressed: () => _submitBar(),
                    child: Icon(
                      hasInteractiveSession
                          ? Icons.send_rounded
                          : Icons.play_arrow_rounded,
                    ),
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

class _CompletedTerminalCard extends StatelessWidget {
  final TerminalOutputEntry entry;
  final bool ok;

  const _CompletedTerminalCard({
    required this.entry,
    required this.ok,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: ApothecaryColors.bgPanel,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: ok ? ApothecaryColors.borderHairline : ApothecaryColors.coral,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: SelectableText(
                  '\$ ${entry.command}',
                  style: ApothecaryTheme.monoStyle(
                    fontSize: 12.5,
                    color: ApothecaryColors.amber,
                  ).copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              Text(
                entry.timedOut
                    ? 'TIMEOUT'
                    : 'exit ${entry.exitCode} · ${entry.durationMs}ms',
                style: ApothecaryTheme.monoStyle(
                  fontSize: 10.5,
                  color: ok ? ApothecaryColors.emerald : ApothecaryColors.coral,
                ),
              ),
            ],
          ),
          if (entry.stdout.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            SelectableText(
              entry.stdout.trimRight(),
              style: ApothecaryTheme.monoStyle(fontSize: 12),
            ),
          ],
          if (entry.stderr.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            SelectableText(
              entry.stderr.trimRight(),
              style: ApothecaryTheme.monoStyle(
                fontSize: 12,
                color: ApothecaryColors.coral,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _LiveTerminalCard extends StatelessWidget {
  final LiveTerminalSession session;
  final ValueChanged<String> onQuickInput;
  final VoidCallback onStop;

  const _LiveTerminalCard({
    required this.session,
    required this.onQuickInput,
    required this.onStop,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: ApothecaryColors.bgElevated,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: session.waitingForInput
              ? ApothecaryColors.amber
              : ApothecaryColors.emerald,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const SizedBox(
                width: 12,
                height: 12,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: ApothecaryColors.emerald,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SelectableText(
                  '\$ ${session.command}',
                  style: ApothecaryTheme.monoStyle(
                    fontSize: 12.5,
                    color: ApothecaryColors.amber,
                  ).copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              TextButton(
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 30),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                onPressed: onStop,
                child: const Text(
                  'Detener',
                  style: TextStyle(color: ApothecaryColors.coral, fontSize: 11.5),
                ),
              ),
            ],
          ),
          if (session.waitingForInput) ...[
            const SizedBox(height: 6),
            Text(
              'Esperando entrada interactiva (y/n o texto)...',
              style: ApothecaryTheme.monoStyle(
                fontSize: 11,
                color: ApothecaryColors.amber,
              ).copyWith(fontWeight: FontWeight.w700),
            ),
          ],
          const SizedBox(height: 8),
          SelectableText(
            session.output.trim().isEmpty
                ? 'Iniciando proceso en Alpine Linux...'
                : session.output.trimRight(),
            style: ApothecaryTheme.monoStyle(fontSize: 12),
          ),
          if (session.waitingForInput && session.sessionId.isNotEmpty) ...[
            const SizedBox(height: 10),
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
                  onPressed: () => onQuickInput('y'),
                  child: const Text('Sí (y)'),
                ),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 34),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    foregroundColor: ApothecaryColors.coral,
                    side: const BorderSide(color: ApothecaryColors.coral),
                  ),
                  onPressed: () => onQuickInput('n'),
                  child: const Text('No (n)'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _SharedAiSessionCard extends StatelessWidget {
  final TerminalSessionStatus session;
  final ValueChanged<String> onQuickInput;
  final VoidCallback onStop;

  const _SharedAiSessionCard({
    required this.session,
    required this.onQuickInput,
    required this.onStop,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: ApothecaryColors.bgElevated,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: ApothecaryColors.honey),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.smart_toy_rounded,
                size: 16,
                color: ApothecaryColors.honey,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Sesión compartida AI: ${session.command}',
                  style: ApothecaryTheme.monoStyle(
                    fontSize: 12,
                    color: ApothecaryColors.honey,
                  ).copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              TextButton(
                onPressed: onStop,
                child: const Text(
                  'Ctrl+C',
                  style: TextStyle(color: ApothecaryColors.coral, fontSize: 11.5),
                ),
              ),
            ],
          ),
          if (session.outputTail.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            SelectableText(
              session.outputTail.trimRight(),
              style: ApothecaryTheme.monoStyle(fontSize: 12),
            ),
          ],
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
                onPressed: () => onQuickInput('y'),
                child: const Text('Sí (y)'),
              ),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 34),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  foregroundColor: ApothecaryColors.coral,
                  side: const BorderSide(color: ApothecaryColors.coral),
                ),
                onPressed: () => onQuickInput('n'),
                child: const Text('No (n)'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _InteractiveChip extends StatelessWidget {
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _InteractiveChip({
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: ApothecaryColors.bgElevated,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color),
        ),
        child: Text(
          label,
          style: ApothecaryTheme.monoStyle(
            fontSize: 12,
            color: color,
          ).copyWith(fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}
