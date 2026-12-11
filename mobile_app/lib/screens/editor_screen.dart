// Pantalla 2 `EditorScreen`: Editor de código móvil impulsado por `re_editor` y `re_highlight`.
// Ofrece pestañas horizontales, numeración de líneas profesional, plegado de bloques (code folding),
// coloreado de sintaxis *Apothecary Forge* sin bloquear el hilo UI, deshacer/rehacer,
// buscador con reemplazo (incluyendo Regex y Aa), diagnósticos Rust y barra táctil de símbolos.

import 'package:material_ui/material_ui.dart';
import 'package:re_editor/re_editor.dart';

import '../models/ide_models.dart';
import '../services/ide_controller.dart';
import '../theme/apothecary_code_theme.dart';
import '../theme/apothecary_theme.dart';
import '../widgets/file_explorer_sheet.dart';
import '../widgets/quick_symbol_bar.dart';
import '../widgets/snapshot_sheet.dart';

class EditorScreen extends StatefulWidget {
  final IdeController controller;

  const EditorScreen({super.key, required this.controller});

  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends State<EditorScreen> {
  late CodeLineEditingController _codeController;
  late CodeFindController _findController;
  String? _boundTabPath;
  int _boundTabSize = 2;
  bool _isApplyingProgrammaticSync = false;

  @override
  void initState() {
    super.initState();
    _boundTabSize = widget.controller.editorPrefs.tabSize;
    _initEditorControllers();
    _syncFromActiveTab();
    widget.controller.addListener(_onControllerChanged);
  }

  void _initEditorControllers() {
    _codeController = CodeLineEditingController.fromText(
      '',
      CodeLineOptions(indentSize: _boundTabSize),
    );
    _codeController.addListener(_onCodeControllerChanged);
    _findController = CodeFindController(_codeController);
    _findController.addListener(_onFindChanged);
  }

  void _disposeEditorControllers() {
    _findController.removeListener(_onFindChanged);
    _findController.dispose();
    _codeController.removeListener(_onCodeControllerChanged);
    _codeController.dispose();
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    _disposeEditorControllers();
    super.dispose();
  }

  void _onCodeControllerChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  void _onFindChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  void _onControllerChanged() {
    _syncFromActiveTab();
  }

  void _syncFromActiveTab() {
    final tab = widget.controller.activeTab;
    final prefs = widget.controller.editorPrefs;

    if (prefs.tabSize != _boundTabSize) {
      final currentText = _codeController.text;
      _boundTabSize = prefs.tabSize;
      _disposeEditorControllers();
      _initEditorControllers();
      _isApplyingProgrammaticSync = true;
      _codeController.text = tab?.content ?? currentText;
      _isApplyingProgrammaticSync = false;
    }

    if (tab == null) {
      if (_boundTabPath != null) {
        _boundTabPath = null;
        _isApplyingProgrammaticSync = true;
        _codeController.text = '';
        _isApplyingProgrammaticSync = false;
      }
      return;
    }

    if (_boundTabPath != tab.relativePath || _codeController.text != tab.content) {
      _boundTabPath = tab.relativePath;
      _isApplyingProgrammaticSync = true;
      _codeController.text = tab.content;
      _isApplyingProgrammaticSync = false;
    }
  }

  void _insertTextAtCursor(String snippet) {
    _codeController.replaceSelection(snippet);
    widget.controller.updateActiveTabContent(_codeController.text);
  }

  void _applyIndent() {
    _codeController.applyIndent();
    widget.controller.updateActiveTabContent(_codeController.text);
  }

  void _showDiagnosticsModal() {
    final diags = widget.controller.currentDiagnostics;
    showModalBottomSheet(
      context: context,
      backgroundColor: ApothecaryColors.bgPanel,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Diagnósticos de Código (${diags.length})',
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            if (diags.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Row(
                  children: [
                    Icon(Icons.check_circle_rounded, color: ApothecaryColors.emerald),
                    SizedBox(width: 10),
                    Text('Sin errores de sintaxis detectados por Rust.'),
                  ],
                ),
              )
            else
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: diags.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (_, i) {
                    final d = diags[i];
                    final isErr = d.severity == 'error';
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        isErr ? Icons.error_rounded : Icons.warning_rounded,
                        color: isErr
                            ? ApothecaryColors.coral
                            : ApothecaryColors.amber,
                      ),
                      title: Text(d.message),
                      subtitle: Text('Línea ${d.line}, Columna ${d.column}'),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final tab = c.activeTab;
    final diagCount = c.currentDiagnostics.length;
    final baseMono = ApothecaryTheme.monoStyle(fontSize: c.editorPrefs.fontSize);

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
            Text(
              c.activeProject?.name ?? 'Editor',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              overflow: TextOverflow.ellipsis,
            ),
            if (tab != null)
              Text(
                '${tab.relativePath}${tab.isDirty ? " · sin guardar" : ""}',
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
              color: ApothecaryColors.textSecondary,
            ),
          ),
          IconButton(
            tooltip: 'Explorador de archivos',
            onPressed: () => FileExplorerSheet.show(context, c),
            icon: const Icon(
              Icons.folder_open_rounded,
              color: ApothecaryColors.honey,
            ),
          ),
          IconButton(
            tooltip: 'Diagnósticos',
            onPressed: _showDiagnosticsModal,
            icon: Badge(
              isLabelVisible: diagCount > 0,
              label: Text('$diagCount'),
              backgroundColor: ApothecaryColors.coral,
              child: Icon(
                Icons.rule_rounded,
                color: diagCount > 0
                    ? ApothecaryColors.coral
                    : ApothecaryColors.emerald,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Guardar archivo',
            onPressed: tab == null ? null : () => c.saveActiveTab(),
            icon: Icon(
              Icons.save_rounded,
              color: tab?.isDirty == true
                  ? ApothecaryColors.amber
                  : ApothecaryColors.textSecondary,
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: IconButton(
              tooltip: 'Ejecutar en Vista Previa',
              style: IconButton.styleFrom(
                backgroundColor: ApothecaryColors.emerald,
                foregroundColor: ApothecaryColors.bgCanvas,
              ),
              onPressed: () async {
                await c.startOrRefreshPreview();
                c.setWorkspaceTab(ProjectWorkspaceTab.preview);
              },
              icon: const Icon(Icons.play_arrow_rounded),
            ),
          ),
        ],
      ),
      body: c.activeProject == null
          ? Center(
              child: ElevatedButton(
                onPressed: () => c.exitProjectWorkspace(),
                child: const Text('Seleccionar un proyecto'),
              ),
            )
          : Column(
              children: [
                // Tira horizontal de pestañas + controles rápidos de edición
                Container(
                  height: 44,
                  color: ApothecaryColors.bgPanel,
                  child: Row(
                    children: [
                      Expanded(
                        child: ListView.builder(
                          scrollDirection: Axis.horizontal,
                          itemCount: c.openTabs.length,
                          itemBuilder: (context, idx) {
                            final t = c.openTabs[idx];
                            final selected = idx == c.activeTabIndex;
                            return InkWell(
                              onTap: () => c.selectTab(idx),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12),
                                decoration: BoxDecoration(
                                  color: selected
                                      ? ApothecaryColors.bgCanvas
                                      : ApothecaryColors.bgPanel,
                                  border: Border(
                                    right: const BorderSide(
                                      color: ApothecaryColors.borderHairline,
                                    ),
                                    top: BorderSide(
                                      color: selected
                                          ? ApothecaryColors.amber
                                          : Colors.transparent,
                                      width: 2.5,
                                    ),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      t.fileName,
                                      style: ApothecaryTheme.monoStyle(
                                        fontSize: 12,
                                        color: selected
                                            ? ApothecaryColors.textPrimary
                                            : ApothecaryColors.textSecondary,
                                      ),
                                    ),
                                    if (t.isDirty) ...[
                                      const SizedBox(width: 6),
                                      const Text(
                                        '*',
                                        style: TextStyle(
                                          color: ApothecaryColors.amber,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ],
                                    const SizedBox(width: 6),
                                    GestureDetector(
                                      onTap: () => c.closeTab(idx),
                                      child: const Icon(
                                        Icons.close_rounded,
                                        size: 16,
                                        color: ApothecaryColors.textMuted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      if (tab != null) ...[
                        IconButton(
                          tooltip: 'Deshacer',
                          constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                          padding: EdgeInsets.zero,
                          onPressed: _codeController.canUndo
                              ? () {
                                  _codeController.undo();
                                  c.updateActiveTabContent(_codeController.text);
                                }
                              : null,
                          icon: Icon(
                            Icons.undo_rounded,
                            size: 19,
                            color: _codeController.canUndo
                                ? ApothecaryColors.textPrimary
                                : ApothecaryColors.textMuted,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Rehacer',
                          constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                          padding: EdgeInsets.zero,
                          onPressed: _codeController.canRedo
                              ? () {
                                  _codeController.redo();
                                  c.updateActiveTabContent(_codeController.text);
                                }
                              : null,
                          icon: Icon(
                            Icons.redo_rounded,
                            size: 19,
                            color: _codeController.canRedo
                                ? ApothecaryColors.textPrimary
                                : ApothecaryColors.textMuted,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Buscar y reemplazar',
                          constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                          padding: EdgeInsets.zero,
                          onPressed: () {
                            if (_findController.value == null) {
                              _findController.findMode();
                            } else {
                              _findController.close();
                            }
                          },
                          icon: Icon(
                            Icons.search_rounded,
                            size: 19,
                            color: _findController.value != null
                                ? ApothecaryColors.amber
                                : ApothecaryColors.textSecondary,
                          ),
                        ),
                      ],
                      IconButton(
                        tooltip: 'Abrir o crear archivo',
                        constraints: const BoxConstraints(minWidth: 38, minHeight: 38),
                        padding: EdgeInsets.zero,
                        onPressed: () => FileExplorerSheet.show(context, c),
                        icon: const Icon(
                          Icons.add_rounded,
                          color: ApothecaryColors.amber,
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: tab == null
                      ? Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Text(
                                'No hay archivos abiertos',
                                style: TextStyle(
                                  color: ApothecaryColors.textSecondary,
                                ),
                              ),
                              const SizedBox(height: 12),
                              ElevatedButton.icon(
                                onPressed: () =>
                                    FileExplorerSheet.show(context, c),
                                icon: const Icon(Icons.folder_open_rounded),
                                label: const Text('Abrir Explorador'),
                              ),
                            ],
                          ),
                        )
                      : CodeEditor(
                          key: ValueKey('editor_${tab.relativePath}'),
                          controller: _codeController,
                          findController: _findController,
                          wordWrap: c.editorPrefs.wordWrap,
                          autocompleteSymbols: true,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 12,
                          ),
                          onChanged: (_) {
                            if (_isApplyingProgrammaticSync) return;
                            c.updateActiveTabContent(_codeController.text);
                          },
                          style: CodeEditorStyle(
                            fontSize: c.editorPrefs.fontSize,
                            fontFamily: baseMono.fontFamily,
                            fontFamilyFallback: baseMono.fontFamilyFallback,
                            fontHeight: 1.55,
                            textColor: ApothecaryColors.textPrimary,
                            backgroundColor: ApothecaryColors.bgCanvas,
                            selectionColor:
                                ApothecaryColors.amber.withValues(alpha: 0.28),
                            highlightColor:
                                ApothecaryColors.emerald.withValues(alpha: 0.24),
                            cursorColor: ApothecaryColors.amber,
                            cursorLineColor: ApothecaryColors.bgPanel,
                            chunkIndicatorColor: ApothecaryColors.textMuted,
                            codeTheme:
                                ApothecaryCodeTheme.themeForLanguage(tab.language),
                          ),
                          leadingDivider: Container(
                            width: 1,
                            color: ApothecaryColors.borderHairline,
                          ),
                          indicatorBuilder: (
                            context,
                            editingController,
                            chunkController,
                            notifier,
                          ) {
                            return Container(
                              color: ApothecaryColors.bgPanel,
                              padding: const EdgeInsets.only(left: 6, right: 4),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  DefaultCodeLineNumber(
                                    controller: editingController,
                                    notifier: notifier,
                                    minNumberCount: 3,
                                    textStyle: baseMono.copyWith(
                                      fontSize: c.editorPrefs.fontSize * 0.88,
                                      color: ApothecaryColors.textMuted,
                                    ),
                                    focusedTextStyle: baseMono.copyWith(
                                      fontSize: c.editorPrefs.fontSize * 0.88,
                                      color: ApothecaryColors.amber,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  DefaultCodeChunkIndicator(
                                    width: 18,
                                    controller: chunkController,
                                    notifier: notifier,
                                    painter: DefaultCodeChunkIndicatorPainter(
                                      color: ApothecaryColors.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                          findBuilder: (context, findCtrl, readOnly) {
                            return _ApothecaryCodeFindBar(
                              controller: findCtrl,
                              readOnly: readOnly,
                            );
                          },
                        ),
                ),
                if (tab != null)
                  QuickSymbolBar(
                    onInsert: _insertTextAtCursor,
                    onIndent: _applyIndent,
                  ),
              ],
            ),
    );
  }
}

class _ApothecaryCodeFindBar extends StatelessWidget
    implements PreferredSizeWidget {
  final CodeFindController controller;
  final bool readOnly;

  const _ApothecaryCodeFindBar({
    required this.controller,
    required this.readOnly,
  });

  @override
  Size get preferredSize {
    final value = controller.value;
    if (value == null) return Size.zero;
    return Size.fromHeight(value.replaceMode && !readOnly ? 104 : 54);
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<CodeFindValue?>(
      valueListenable: controller,
      builder: (context, value, _) {
        if (value == null) {
          return const SizedBox.shrink();
        }
        final result = value.result;
        final matchCountText = (result == null || result.matches.isEmpty)
            ? '0/0'
            : '${result.index + 1}/${result.matches.length}';

        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: const BoxDecoration(
            color: ApothecaryColors.bgPanel,
            border: Border(
              bottom: BorderSide(color: ApothecaryColors.borderHairline),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 38,
                      child: TextField(
                        controller: controller.findInputController,
                        style: ApothecaryTheme.monoStyle(fontSize: 12.5),
                        decoration: const InputDecoration(
                          hintText: 'Buscar en el archivo...',
                          contentPadding: EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    matchCountText,
                    style: ApothecaryTheme.monoStyle(
                      fontSize: 11,
                      color: ApothecaryColors.textSecondary,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Mayúsculas/minúsculas',
                    constraints: const BoxConstraints(minWidth: 30, minHeight: 34),
                    padding: EdgeInsets.zero,
                    onPressed: controller.toggleCaseSensitive,
                    icon: Text(
                      'Aa',
                      style: ApothecaryTheme.monoStyle(
                        fontSize: 12,
                        color: value.option.caseSensitive
                            ? ApothecaryColors.amber
                            : ApothecaryColors.textMuted,
                      ).copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Expresión regular',
                    constraints: const BoxConstraints(minWidth: 30, minHeight: 34),
                    padding: EdgeInsets.zero,
                    onPressed: controller.toggleRegex,
                    icon: Text(
                      '.*',
                      style: ApothecaryTheme.monoStyle(
                        fontSize: 12,
                        color: value.option.regex
                            ? ApothecaryColors.amber
                            : ApothecaryColors.textMuted,
                      ).copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Anterior',
                    constraints: const BoxConstraints(minWidth: 30, minHeight: 34),
                    padding: EdgeInsets.zero,
                    onPressed: controller.previousMatch,
                    icon: const Icon(Icons.keyboard_arrow_up_rounded, size: 20),
                  ),
                  IconButton(
                    tooltip: 'Siguiente',
                    constraints: const BoxConstraints(minWidth: 30, minHeight: 34),
                    padding: EdgeInsets.zero,
                    onPressed: controller.nextMatch,
                    icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 20),
                  ),
                  if (!readOnly)
                    IconButton(
                      tooltip: 'Mostrar/ocultar reemplazo',
                      constraints: const BoxConstraints(minWidth: 30, minHeight: 34),
                      padding: EdgeInsets.zero,
                      onPressed: value.replaceMode
                          ? controller.findMode
                          : controller.replaceMode,
                      icon: Icon(
                        Icons.find_replace_rounded,
                        size: 18,
                        color: value.replaceMode
                            ? ApothecaryColors.emerald
                            : ApothecaryColors.textSecondary,
                      ),
                    ),
                  IconButton(
                    tooltip: 'Cerrar buscador',
                    constraints: const BoxConstraints(minWidth: 30, minHeight: 34),
                    padding: EdgeInsets.zero,
                    onPressed: controller.close,
                    icon: const Icon(Icons.close_rounded, size: 18),
                  ),
                ],
              ),
              if (value.replaceMode && !readOnly) ...[
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 38,
                        child: TextField(
                          controller: controller.replaceInputController,
                          style: ApothecaryTheme.monoStyle(fontSize: 12.5),
                          decoration: const InputDecoration(
                            hintText: 'Reemplazar por...',
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 36),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        foregroundColor: ApothecaryColors.amber,
                        side: const BorderSide(color: ApothecaryColors.amber),
                      ),
                      onPressed: controller.replaceMatch,
                      child: const Text('Uno', style: TextStyle(fontSize: 12)),
                    ),
                    const SizedBox(width: 6),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size(0, 36),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        backgroundColor: ApothecaryColors.emerald,
                      ),
                      onPressed: controller.replaceAllMatches,
                      child: const Text('Todos', style: TextStyle(fontSize: 12)),
                    ),
                  ],
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
