// Pantalla 4 `PreviewScreen`: Vista previa en vivo del proyecto web ejecutándose en
// `webview_flutter` contra el servidor HTTP local de Rust (`http://127.0.0.1:<puerto>`).
// Incluye selector de ancho (Móvil / Tablet / Completo) y un panel emergente/desplegable
// para inspeccionar la consola JavaScript (`console.log`, `warn`, `error`).

import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../services/ide_controller.dart';
import '../theme/apothecary_theme.dart';

enum PreviewViewport { mobile, tablet, full }

class PreviewScreen extends StatefulWidget {
  final IdeController controller;

  const PreviewScreen({super.key, required this.controller});

  @override
  State<PreviewScreen> createState() => _PreviewScreenState();
}

class _PreviewScreenState extends State<PreviewScreen> {
  late final WebViewController _webController;
  PreviewViewport _viewport = PreviewViewport.full;
  bool _showConsole = false;
  int _lastLoadedNonce = -1;
  String _lastLoadedUrl = '';
  bool _isLoadingPage = false;

  @override
  void initState() {
    super.initState();
    _webController = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(ApothecaryColors.bgCanvas)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (_) {
            if (mounted) setState(() => _isLoadingPage = true);
          },
          onPageFinished: (_) {
            if (mounted) setState(() => _isLoadingPage = false);
          },
        ),
      )
      ..addJavaScriptChannel(
        'AmberConsole',
        onMessageReceived: (JavaScriptMessage msg) {
          try {
            final map = jsonDecode(msg.message) as Map<String, dynamic>;
            widget.controller.addConsoleLog(
              (map['level'] ?? 'log').toString(),
              (map['message'] ?? '').toString(),
            );
          } catch (_) {
            widget.controller.addConsoleLog('log', msg.message);
          }
        },
      );

    widget.controller.addListener(_syncPreviewUrl);
    _syncPreviewUrl();
  }

  @override
  void dispose() {
    widget.controller.removeListener(_syncPreviewUrl);
    super.dispose();
  }

  void _syncPreviewUrl() {
    final url = widget.controller.effectivePreviewUrl;
    final nonce = widget.controller.previewReloadNonce;
    if (url.isNotEmpty &&
        (nonce != _lastLoadedNonce || url != _lastLoadedUrl)) {
      _lastLoadedNonce = nonce;
      _lastLoadedUrl = url;
      final sep = url.contains('?') ? '&' : '?';
      _webController.loadRequest(Uri.parse('$url/${sep}t=$nonce'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final url = c.effectivePreviewUrl;
    final isCustomLinux = c.customPreviewUrl != null;
    final runningLinuxServers =
        c.linuxStatus.activeServers.where((s) => s.isRunning).toList();
    final errCount =
        c.consoleLogs.where((l) => l.level == 'error').length;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Volver a Proyectos',
          onPressed: () => c.exitProjectWorkspace(),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        titleSpacing: 0,
        title: const Text(
          'Preview',
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          SegmentedButton<PreviewViewport>(
            showSelectedIcon: false,
            style: ButtonStyle(
              backgroundColor: WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.selected)) {
                  return ApothecaryColors.amber;
                }
                return ApothecaryColors.bgElevated;
              }),
              foregroundColor: WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.selected)) {
                  return ApothecaryColors.bgCanvas;
                }
                return ApothecaryColors.textPrimary;
              }),
            ),
            segments: const [
              ButtonSegment(
                value: PreviewViewport.full,
                icon: Icon(Icons.smartphone_rounded, size: 16),
              ),
              ButtonSegment(
                value: PreviewViewport.mobile,
                icon: Icon(Icons.crop_portrait_rounded, size: 16),
              ),
              ButtonSegment(
                value: PreviewViewport.tablet,
                icon: Icon(Icons.tablet_android_rounded, size: 16),
              ),
            ],
            selected: {_viewport},
            onSelectionChanged: (s) => setState(() => _viewport = s.first),
          ),
          IconButton(
            tooltip: 'Consola JavaScript',
            onPressed: () => setState(() => _showConsole = !_showConsole),
            icon: Badge(
              isLabelVisible: c.consoleLogs.isNotEmpty,
              label: Text('${c.consoleLogs.length}'),
              backgroundColor:
                  errCount > 0 ? ApothecaryColors.coral : ApothecaryColors.emerald,
              child: Icon(
                Icons.terminal_rounded,
                color: _showConsole
                    ? ApothecaryColors.amber
                    : ApothecaryColors.textPrimary,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Recargar proyecto',
            onPressed: () {
              if (isCustomLinux) {
                c.connectPreviewToUrl(c.customPreviewUrl);
              } else {
                c.startOrRefreshPreview();
              }
            },
            icon: const Icon(
              Icons.refresh_rounded,
              color: ApothecaryColors.emerald,
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          if (_isLoadingPage)
            const LinearProgressIndicator(
              color: ApothecaryColors.emerald,
              backgroundColor: ApothecaryColors.bgPanel,
            ),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            color: ApothecaryColors.bgPanel,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    url.isNotEmpty
                        ? '${isCustomLinux ? "Servidor Linux" : "Servidor Rust"} · $url'
                        : 'Inicia o abre un proyecto para previsualizar',
                    style: ApothecaryTheme.monoStyle(
                      fontSize: 11.5,
                      color: isCustomLinux
                          ? ApothecaryColors.amber
                          : ApothecaryColors.textSecondary,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (isCustomLinux)
                  TextButton(
                    onPressed: () => c.connectPreviewToUrl(null),
                    child: const Text(
                      'Usar Estático',
                      style: TextStyle(
                        fontSize: 12,
                        color: ApothecaryColors.emerald,
                      ),
                    ),
                  )
                else if (runningLinuxServers.isNotEmpty)
                  TextButton(
                    onPressed: () =>
                        c.connectPreviewToUrl(runningLinuxServers.first.url),
                    child: Text(
                      'Linux :${runningLinuxServers.first.port}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: ApothecaryColors.amber,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: url.isEmpty
                ? Center(
                    child: ElevatedButton(
                      onPressed: () => c.startOrRefreshPreview(),
                      child: const Text('Iniciar Servidor Local'),
                    ),
                  )
                : LayoutBuilder(
                    builder: (context, constraints) {
                      double? targetWidth;
                      if (_viewport == PreviewViewport.mobile) {
                        targetWidth = 360;
                      } else if (_viewport == PreviewViewport.tablet) {
                        targetWidth = 600;
                      }

                      final child = WebViewWidget(controller: _webController);
                      if (targetWidth == null ||
                          targetWidth >= constraints.maxWidth) {
                        return child;
                      }
                      return Center(
                        child: Container(
                          width: targetWidth,
                          decoration: BoxDecoration(
                            border: Border.all(
                              color: ApothecaryColors.borderHairline,
                              width: 2,
                            ),
                          ),
                          child: child,
                        ),
                      );
                    },
                  ),
          ),
          if (_showConsole)
            Container(
              height: 220,
              decoration: const BoxDecoration(
                color: ApothecaryColors.bgPanel,
                border: Border(
                  top: BorderSide(color: ApothecaryColors.amber, width: 1.5),
                ),
              ),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 4,
                    ),
                    child: Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Consola JS',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                        if (c.consoleLogs.isNotEmpty)
                          TextButton.icon(
                            onPressed: c.sendConsoleErrorsToAi,
                            icon: const Icon(
                              Icons.auto_fix_high_rounded,
                              size: 16,
                              color: ApothecaryColors.emerald,
                            ),
                            label: const Text(
                              'Enviar a AI',
                              style: TextStyle(color: ApothecaryColors.emerald),
                            ),
                          ),
                        TextButton(
                          onPressed: c.clearConsoleLogs,
                          child: const Text(
                            'Limpiar',
                            style: TextStyle(color: ApothecaryColors.coral),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  Expanded(
                    child: c.consoleLogs.isEmpty
                        ? const Center(
                            child: Text(
                              'Sin mensajes de consola todavía.',
                              style: TextStyle(
                                color: ApothecaryColors.textMuted,
                              ),
                            ),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.all(10),
                            itemCount: c.consoleLogs.length,
                            separatorBuilder: (_, _) =>
                                const Divider(height: 8),
                            itemBuilder: (_, idx) {
                              final entry = c.consoleLogs[idx];
                              final color = entry.level == 'error'
                                  ? ApothecaryColors.coral
                                  : (entry.level == 'warn'
                                      ? ApothecaryColors.amber
                                      : ApothecaryColors.emerald);
                              return Text(
                                '[${entry.level.toUpperCase()}] ${entry.message}',
                                style: ApothecaryTheme.monoStyle(
                                  fontSize: 12,
                                  color: color,
                                ),
                              );
                            },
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
