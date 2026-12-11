// Controlador central `IdeController`: Coordina el estado global de AmberCode IDE.
// Conecta la interfaz Flutter con las funciones nativas de Rust (`ide_api.dart`),
// gestiona proyectos, pestañas de código, diagnósticos, servidor HTTP local de vista previa,
// consola JavaScript, exportación a ZIP y flujo de trabajo con AI.

import 'dart:async';
import 'dart:io';
import 'package:archive/archive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../models/ide_models.dart';
import '../src/rust/api/ide_api.dart';
import '../src/rust/api/models.dart';
import 'settings_service.dart';

class IdeController extends ChangeNotifier {
  final SettingsService _settingsService = SettingsService();

  late String _workspaceRoot;
  bool isInitialized = false;
  bool isBusy = false;
  bool isAiGenerating = false;
  String? errorMessage;

  List<ProjectSummary> projects = [];
  ProjectSummary? activeProject;
  List<FileNode> projectFiles = [];

  final List<OpenEditorTab> openTabs = [];
  int activeTabIndex = -1;
  List<CodeDiagnostic> currentDiagnostics = [];

  String? previewUrl;
  int previewReloadNonce = 0;
  final List<ConsoleLogEntry> consoleLogs = [];

  UserAiSettings aiSettings = UserAiSettings.defaults();
  EditorPreferences editorPrefs = const EditorPreferences();
  final Map<String, List<AiChatTurn>> _chatHistoriesByProject = {};

  bool isInsideProject = false;
  HubTab currentHubTab = HubTab.projects;
  ProjectWorkspaceTab currentWorkspaceTab = ProjectWorkspaceTab.editor;
  Timer? _autoSaveTimer;

  List<AiChatTurn> get chatHistory {
    final proj = activeProject;
    if (proj == null) return const [];
    return List.unmodifiable(_chatHistoriesByProject[proj.path] ?? const []);
  }

  OpenEditorTab? get activeTab =>
      (activeTabIndex >= 0 && activeTabIndex < openTabs.length)
          ? openTabs[activeTabIndex]
          : null;

  Future<void> initialize() async {
    try {
      final docsDir = await getApplicationDocumentsDirectory();
      _workspaceRoot = '${docsDir.path}/ambercode_workspaces';

      aiSettings = await _settingsService.loadAiSettings();
      editorPrefs = await _settingsService.loadEditorPreferences();

      await refreshProjects();
      if (projects.isNotEmpty) {
        await openProject(projects.first, enterWorkspace: false);
      }
      isInitialized = true;
      notifyListeners();
    } catch (e) {
      errorMessage = 'Error al inicializar el entorno: $e';
      isInitialized = true;
      notifyListeners();
    }
  }

  void setHubTab(HubTab tab) {
    currentHubTab = tab;
    notifyListeners();
  }

  void setWorkspaceTab(ProjectWorkspaceTab tab) {
    currentWorkspaceTab = tab;
    notifyListeners();
  }

  void enterProjectWorkspace({
    ProjectWorkspaceTab tab = ProjectWorkspaceTab.editor,
  }) {
    if (activeProject == null) return;
    isInsideProject = true;
    currentWorkspaceTab = tab;
    notifyListeners();
  }

  Future<void> exitProjectWorkspace() async {
    _autoSaveTimer?.cancel();
    await saveAllTabs();
    isInsideProject = false;
    currentHubTab = HubTab.projects;
    notifyListeners();
  }

  Future<void> openSettingsFromProject() async {
    _autoSaveTimer?.cancel();
    await saveAllTabs();
    isInsideProject = false;
    currentHubTab = HubTab.settings;
    notifyListeners();
  }

  Future<void> openActiveProjectInAiStudio() async {
    if (activeProject != null) {
      enterProjectWorkspace(tab: ProjectWorkspaceTab.aiStudio);
    } else if (projects.isNotEmpty) {
      await openProject(
        projects.first,
        enterWorkspace: true,
        initialTab: ProjectWorkspaceTab.aiStudio,
      );
    }
  }

  Future<void> refreshProjects() async {
    projects = await listProjectsCmd(workspaceRoot: _workspaceRoot);
    notifyListeners();
  }

  Future<void> createNewProject(String name, WebTemplateKind template) async {
    isBusy = true;
    errorMessage = null;
    notifyListeners();
    try {
      final created = await createProjectCmd(
        workspaceRoot: _workspaceRoot,
        projectName: name,
        template: template,
      );
      await refreshProjects();
      await openProject(
        created,
        enterWorkspace: true,
        initialTab: ProjectWorkspaceTab.editor,
      );
    } catch (e) {
      errorMessage = 'No se pudo crear el proyecto: $e';
    } finally {
      isBusy = false;
      notifyListeners();
    }
  }

  Future<void> removeProject(ProjectSummary project) async {
    await deleteProjectCmd(projectDir: project.path);
    _chatHistoriesByProject.remove(project.path);
    if (activeProject?.path == project.path) {
      activeProject = null;
      openTabs.clear();
      activeTabIndex = -1;
      projectFiles = [];
      isInsideProject = false;
    }
    await refreshProjects();
    if (activeProject == null && projects.isNotEmpty) {
      await openProject(projects.first, enterWorkspace: false);
    }
    notifyListeners();
  }

  Future<void> openProject(
    ProjectSummary project, {
    bool enterWorkspace = true,
    ProjectWorkspaceTab initialTab = ProjectWorkspaceTab.editor,
  }) async {
    final sameProjectAlreadyLoaded =
        activeProject?.path == project.path && projectFiles.isNotEmpty;

    if (!sameProjectAlreadyLoaded) {
      _autoSaveTimer?.cancel();
      await saveAllTabs();

      activeProject = project;
      openTabs.clear();
      activeTabIndex = -1;
      consoleLogs.clear();

      await refreshProjectFiles();

      // Abre index.html por defecto si existe, o el primer archivo disponible.
      final defaultFile = projectFiles.firstWhere(
        (f) => !f.isDir && f.relativePath == 'index.html',
        orElse: () => projectFiles.firstWhere(
          (f) => !f.isDir,
          orElse: () => const FileNode(
            relativePath: '',
            name: '',
            isDir: true,
            sizeBytes: 0,
            language: 'plaintext',
          ),
        ),
      );

      if (!defaultFile.isDir && defaultFile.relativePath.isNotEmpty) {
        await openFileTab(defaultFile);
      }

      await startOrRefreshPreview();
    } else if (initialTab == ProjectWorkspaceTab.preview) {
      await startOrRefreshPreview();
    }

    if (enterWorkspace) {
      isInsideProject = true;
      currentWorkspaceTab = initialTab;
    }
    notifyListeners();
  }

  Future<void> refreshProjectFiles() async {
    final proj = activeProject;
    if (proj == null) return;
    projectFiles = await listProjectFilesCmd(projectDir: proj.path);
    notifyListeners();
  }

  Future<void> openFileTab(FileNode node) async {
    if (node.isDir || activeProject == null) return;
    final existingIdx =
        openTabs.indexWhere((t) => t.relativePath == node.relativePath);
    if (existingIdx != -1) {
      activeTabIndex = existingIdx;
      _runDiagnosticsForActiveTab();
      notifyListeners();
      return;
    }

    final content = await readProjectFileCmd(
      projectDir: activeProject!.path,
      relativePath: node.relativePath,
    );

    openTabs.add(
      OpenEditorTab(
        relativePath: node.relativePath,
        language: node.language,
        content: content,
      ),
    );
    activeTabIndex = openTabs.length - 1;
    _runDiagnosticsForActiveTab();
    notifyListeners();
  }

  void selectTab(int index) {
    if (index < 0 || index >= openTabs.length) return;
    activeTabIndex = index;
    _runDiagnosticsForActiveTab();
    notifyListeners();
  }

  void closeTab(int index) {
    if (index < 0 || index >= openTabs.length) return;
    openTabs.removeAt(index);
    if (openTabs.isEmpty) {
      activeTabIndex = -1;
      currentDiagnostics = [];
    } else if (activeTabIndex >= openTabs.length) {
      activeTabIndex = openTabs.length - 1;
      _runDiagnosticsForActiveTab();
    } else {
      _runDiagnosticsForActiveTab();
    }
    notifyListeners();
  }

  void updateActiveTabContent(String newContent) {
    final tab = activeTab;
    if (tab == null || tab.content == newContent) return;
    tab.content = newContent;
    tab.isDirty = true;
    _runDiagnosticsForActiveTab();
    notifyListeners();

    if (editorPrefs.autoSave) {
      _autoSaveTimer?.cancel();
      _autoSaveTimer = Timer(const Duration(milliseconds: 650), () {
        saveActiveTab();
      });
    }
  }

  void _runDiagnosticsForActiveTab() {
    final tab = activeTab;
    if (tab == null) {
      currentDiagnostics = [];
      return;
    }
    currentDiagnostics = diagnoseSourceCode(
      source: tab.content,
      language: tab.language,
    );
  }

  Future<void> saveActiveTab() async {
    final proj = activeProject;
    final tab = activeTab;
    if (proj == null || tab == null) return;

    await writeProjectFileCmd(
      projectDir: proj.path,
      relativePath: tab.relativePath,
      content: tab.content,
    );
    tab.isDirty = false;
    await refreshProjectFiles();
    notifyListeners();
  }

  Future<void> saveAllTabs() async {
    final proj = activeProject;
    if (proj == null) return;
    for (final tab in openTabs) {
      if (tab.isDirty) {
        await writeProjectFileCmd(
          projectDir: proj.path,
          relativePath: tab.relativePath,
          content: tab.content,
        );
        tab.isDirty = false;
      }
    }
    await refreshProjectFiles();
    notifyListeners();
  }

  Future<void> createFile(String relativePath) async {
    final proj = activeProject;
    if (proj == null) return;
    await writeProjectFileCmd(
      projectDir: proj.path,
      relativePath: relativePath,
      content: '',
    );
    await refreshProjectFiles();
    final created = projectFiles.firstWhere(
      (f) => !f.isDir && f.relativePath == relativePath,
      orElse: () => FileNode(
        relativePath: relativePath,
        name: relativePath.split('/').last,
        isDir: false,
        sizeBytes: 0,
        language: 'plaintext',
      ),
    );
    await openFileTab(created);
  }

  Future<void> createFolder(String relativePath) async {
    final proj = activeProject;
    if (proj == null) return;
    await createProjectFolderCmd(
      projectDir: proj.path,
      relativePath: relativePath,
    );
    await refreshProjectFiles();
  }

  Future<void> renameEntry(String oldPath, String newPath) async {
    final proj = activeProject;
    if (proj == null) return;
    await renameProjectEntryCmd(
      projectDir: proj.path,
      oldPath: oldPath,
      newPath: newPath,
    );
    openTabs.removeWhere((t) => t.relativePath == oldPath);
    if (activeTabIndex >= openTabs.length) {
      activeTabIndex = openTabs.length - 1;
    }
    await refreshProjectFiles();
  }

  Future<void> deleteEntry(String relativePath) async {
    final proj = activeProject;
    if (proj == null) return;
    await deleteProjectEntryCmd(
      projectDir: proj.path,
      relativePath: relativePath,
    );
    openTabs.removeWhere(
      (t) => t.relativePath == relativePath || t.relativePath.startsWith('$relativePath/'),
    );
    if (activeTabIndex >= openTabs.length) {
      activeTabIndex = openTabs.length - 1;
    }
    await refreshProjectFiles();
  }

  Future<void> startOrRefreshPreview() async {
    final proj = activeProject;
    if (proj == null) return;
    await saveAllTabs();
    previewUrl = await startPreviewServerCmd(projectDir: proj.path);
    previewReloadNonce += 1;
    notifyListeners();
  }

  void addConsoleLog(String level, String message) {
    consoleLogs.add(
      ConsoleLogEntry(
        level: level,
        message: message,
        timestamp: DateTime.now(),
      ),
    );
    if (consoleLogs.length > 250) {
      consoleLogs.removeAt(0);
    }
    notifyListeners();
  }

  void clearConsoleLogs() {
    consoleLogs.clear();
    notifyListeners();
  }

  Future<void> saveAiSettings(UserAiSettings updated) async {
    aiSettings = updated;
    await _settingsService.saveAiSettings(updated);
    notifyListeners();
  }

  Future<void> saveEditorPreferences(EditorPreferences updated) async {
    editorPrefs = updated;
    await _settingsService.saveEditorPreferences(updated);
    notifyListeners();
  }

  String _formatTurnForAiHistory(AiChatTurn turn) {
    final text = turn.text.trim();
    if (turn.isUser || turn.proposedFiles.isEmpty) {
      return text;
    }
    final fileNames = turn.proposedFiles.map((f) => f.relativePath).join(', ');
    final status = turn.applied ? 'aplicados' : 'propuestos';
    if (text.isEmpty) {
      return '[Archivos $status: $fileNames]';
    }
    return '$text\n[Archivos $status en este turno: $fileNames]';
  }

  Future<void> sendAiPrompt(String prompt) async {
    final proj = activeProject;
    if (proj == null) return;
    await saveAllTabs();

    final historyList = _chatHistoriesByProject.putIfAbsent(
      proj.path,
      () => [],
    );

    final priorHistory = historyList
        .where((turn) => !turn.isError)
        .map(
          (turn) => AiChatHistoryMessage(
            isUser: turn.isUser,
            content: _formatTurnForAiHistory(turn),
          ),
        )
        .where((m) => m.content.trim().isNotEmpty)
        .toList();

    historyList.add(
      AiChatTurn(
        isUser: true,
        text: prompt,
        timestamp: DateTime.now(),
      ),
    );
    isAiGenerating = true;
    notifyListeners();

    try {
      final response = await runAiCodingRequestCmd(
        request: AiCodingRequest(
          provider: aiSettings.provider,
          apiKey: aiSettings.apiKey,
          model: aiSettings.model,
          baseUrl: aiSettings.baseUrl,
          userPrompt: prompt,
          projectDir: proj.path,
          activeFilePath: activeTab?.relativePath ?? '',
          chatHistory: priorHistory,
        ),
      );

      historyList.add(
        AiChatTurn(
          isUser: false,
          text: response.explanation,
          proposedFiles: response.proposedFiles,
          timestamp: DateTime.now(),
        ),
      );
    } catch (e) {
      historyList.add(
        AiChatTurn(
          isUser: false,
          text: e.toString(),
          isError: true,
          timestamp: DateTime.now(),
        ),
      );
    } finally {
      isAiGenerating = false;
      notifyListeners();
    }
  }

  Future<void> applyAiTurnChanges(int turnIndex) async {
    final proj = activeProject;
    if (proj == null) return;
    final historyList = _chatHistoriesByProject[proj.path];
    if (historyList == null ||
        turnIndex < 0 ||
        turnIndex >= historyList.length) {
      return;
    }
    final turn = historyList[turnIndex];
    if (turn.proposedFiles.isEmpty) return;

    await applyAiFileChangesCmd(
      projectDir: proj.path,
      changes: turn.proposedFiles,
    );

    historyList[turnIndex] = turn.copyWith(applied: true);

    // Actualiza pestañas abiertas que hayan sido modificadas por la AI.
    for (final change in turn.proposedFiles) {
      final tabIdx =
          openTabs.indexWhere((t) => t.relativePath == change.relativePath);
      if (tabIdx != -1) {
        openTabs[tabIdx].content = change.content;
        openTabs[tabIdx].isDirty = false;
      }
    }

    await refreshProjectFiles();
    await startOrRefreshPreview();
    _runDiagnosticsForActiveTab();
    notifyListeners();
  }

  /// Empaqueta todos los archivos del proyecto en un archivo .zip y abre el menú nativo para compartir.
  Future<void> exportProjectAsZip(ProjectSummary project) async {
    final files = await listProjectFilesCmd(projectDir: project.path);
    final archive = Archive();

    for (final node in files) {
      if (node.isDir) continue;
      final fullFile = File('${project.path}/${node.relativePath}');
      if (await fullFile.exists()) {
        final bytes = await fullFile.readAsBytes();
        archive.addFile(ArchiveFile(node.relativePath, bytes.length, bytes));
      }
    }

    final zipData = ZipEncoder().encode(archive);
    final tempDir = await getTemporaryDirectory();
    final zipPath = '${tempDir.path}/${project.id}.zip';
    await File(zipPath).writeAsBytes(zipData);

    await SharePlus.instance.share(
      ShareParams(
        text: 'Proyecto web ${project.name} exportado desde AmberCode IDE',
        files: [XFile(zipPath)],
      ),
    );
  }
}
