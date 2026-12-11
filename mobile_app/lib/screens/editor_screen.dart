// Pantalla 2 `EditorScreen`: Editor de código móvil con pestañas horizontales,
// numeración de líneas sincronizada, coloreado de sintaxis impulsado por Rust,
// barra de símbolos táctiles sobre el teclado y acceso por popups al explorador y diagnósticos.

import 'package:material_ui/material_ui.dart';
import '../models/ide_models.dart';
import '../services/ide_controller.dart';
import '../theme/apothecary_theme.dart';
import '../widgets/file_explorer_sheet.dart';
import '../widgets/quick_symbol_bar.dart';
import '../widgets/snapshot_sheet.dart';
import '../widgets/syntax_code_controller.dart';

class EditorScreen extends StatefulWidget {
  final IdeController controller;

  const EditorScreen({super.key, required this.controller});

  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends State<EditorScreen> {
  late final SyntaxCodeController _codeController;
  final ScrollController _editorScroll = ScrollController();
  String? _boundTabPath;

  @override
  void initState() {
    super.initState();
    _codeController = SyntaxCodeController();
    _syncFromActiveTab();
    widget.controller.addListener(_onControllerChanged);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    _codeController.dispose();
    _editorScroll.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    _syncFromActiveTab();
  }

  void _syncFromActiveTab() {
    final tab = widget.controller.activeTab;
    final prefs = widget.controller.editorPrefs;
    _codeController.editorFontSize = prefs.fontSize;

    if (tab == null) {
      if (_boundTabPath != null) {
        _boundTabPath = null;
        _codeController.text = '';
      }
      return;
    }

    _codeController.language = tab.language;
    if (_boundTabPath != tab.relativePath || _codeController.text != tab.content) {
      final prevSelection = _codeController.selection;
      _boundTabPath = tab.relativePath;
      _codeController.text = tab.content;
      if (prevSelection.isValid && prevSelection.end <= tab.content.length) {
        _codeController.selection = prevSelection;
      }
    }
  }

  void _insertTextAtCursor(String snippet) {
    final text = _codeController.text;
    final sel = _codeController.selection;
    final start = sel.isValid ? sel.start : text.length;
    final end = sel.isValid ? sel.end : text.length;
    final updated = text.replaceRange(start, end, snippet);
    _codeController.value = TextEditingValue(
      text: updated,
      selection: TextSelection.collapsed(offset: start + snippet.length),
    );
    widget.controller.updateActiveTabContent(updated);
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
                // Tira horizontal de pestañas abiertas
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
                      IconButton(
                        tooltip: 'Abrir o crear archivo',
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
                      : _LineNumberedEditor(
                          controller: _codeController,
                          scrollController: _editorScroll,
                          fontSize: c.editorPrefs.fontSize,
                          wordWrap: c.editorPrefs.wordWrap,
                          onChanged: c.updateActiveTabContent,
                        ),
                ),
                if (tab != null)
                  QuickSymbolBar(
                    onInsert: _insertTextAtCursor,
                    onIndent: () => _insertTextAtCursor(
                      ' ' * c.editorPrefs.tabSize,
                    ),
                  ),
              ],
            ),
    );
  }
}

class _LineNumberedEditor extends StatelessWidget {
  final SyntaxCodeController controller;
  final ScrollController scrollController;
  final double fontSize;
  final bool wordWrap;
  final ValueChanged<String> onChanged;

  const _LineNumberedEditor({
    required this.controller,
    required this.scrollController,
    required this.fontSize,
    required this.wordWrap,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, value, _) {
        final lineCount = '\n'.allMatches(value.text).length + 1;
        final gutterText = List.generate(lineCount, (i) => '${i + 1}').join('\n');

        return SingleChildScrollView(
          controller: scrollController,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 46,
                padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
                color: ApothecaryColors.bgPanel,
                child: Text(
                  gutterText,
                  textAlign: TextAlign.right,
                  style: ApothecaryTheme.monoStyle(
                    fontSize: fontSize,
                    color: ApothecaryColors.textMuted,
                  ),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 14,
                  ),
                  child: TextField(
                    controller: controller,
                    onChanged: onChanged,
                    maxLines: null,
                    keyboardType: TextInputType.multiline,
                    autocorrect: false,
                    enableSuggestions: false,
                    style: ApothecaryTheme.monoStyle(fontSize: fontSize),
                    decoration: const InputDecoration(
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      filled: false,
                      isDense: true,
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
