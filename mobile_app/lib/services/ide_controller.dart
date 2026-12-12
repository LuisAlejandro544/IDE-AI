// Controlador central `IdeController`: Coordina el estado global de AmberCode IDE.
// Conecta la interfaz Flutter con las funciones nativas de Rust (`ide_api.dart`),
// gestiona proyectos, pestañas de código, diagnósticos, servidor HTTP local de vista previa,
// entorno Linux embebido con terminal interactiva bidireccional (usuario + AI),
// snapshots ("Cápsula del Tiempo"), exportación ZIP y agente AI en streaming en tiempo real.

import 'dart:async';
import 'dart:io';
import 'package:archive/archive.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../models/ide_models.dart';
import '../src/rust/api/ide_api.dart';
import '../src/rust/api/models.dart';
import 'settings_service.dart';

class IdeController extends ChangeNotifier {
  static const MethodChannel _runtimeChannel =
      MethodChannel('com.ambercode.ide/runtime');

  final SettingsService _settingsService = SettingsService();

  late String _workspaceRoot;
  String _androidFilesDir = '';
  bool _androidIs64Bit = true;

  bool isInitialized = false;
  bool isBusy = false;
  bool isAiGenerating = false;
  bool isLinuxInitializing = false;
  bool isTerminalRunning = false;
  bool isSecurityScanning = false;
  String? errorMessage;
  String? pendingAiDraftPrompt;
  SecurityScanReport? pendingSecurityApproval;
  SecurityScanReport? lastProjectSecurityScan;

  List<ProjectSummary> projects = [];
  ProjectSummary? activeProject;
  List<FileNode> projectFiles = [];

  final List<OpenEditorTab> openTabs = [];
  int activeTabIndex = -1;
  List<CodeDiagnostic> currentDiagnostics = [];

  String? previewUrl;
  String? customPreviewUrl;
  int previewReloadNonce = 0;
  final List<ConsoleLogEntry> consoleLogs = [];

  LinuxStatus linuxStatus = const LinuxStatus(
    isRootfsReady: false,
    hasProotBinary: false,
    is64Bit: true,
    rootfsPath: '',
    activeServers: [],
  );
  final List<TerminalOutputEntry> terminalHistory = [];
  final List<String> recentCommands = [];
  LiveTerminalSession? activeTerminalSession;
  List<TerminalSessionStatus> activeBackgroundTerminalSessions = [];
  List<SnapshotSummary> projectSnapshots = [];

  UserAiSettings aiSettings = UserAiSettings.defaults();
  EditorPreferences editorPrefs = const EditorPreferences();
  final Map<String, List<AiChatTurn>> _chatHistoriesByProject = {};

  bool isInsideProject = false;
  HubTab currentHubTab = HubTab.projects;
  ProjectWorkspaceTab currentWorkspaceTab = ProjectWorkspaceTab.editor;

  Timer? _autoSaveTimer;
  Timer? _terminalPollTimer;
  StreamSubscription<TerminalStreamEvent>? _terminalSub;
  StreamSubscription<AiStreamEvent>? _aiSub;

  List<AiChatTurn> get chatHistory {
    final proj = activeProject;
    if (proj == null) return const [];
    return List.unmodifiable(_chatHistoriesByProject[proj.path] ?? const []);
  }

  OpenEditorTab? get activeTab =>
      (activeTabIndex >= 0 && activeTabIndex < openTabs.length)
          ? openTabs[activeTabIndex]
          : null;

  String get effectivePreviewUrl => customPreviewUrl ?? previewUrl ?? '';

  @override
  void dispose() {
    _autoSaveTimer?.cancel();
    _terminalPollTimer?.cancel();
    _terminalSub?.cancel();
    _aiSub?.cancel();
    super.dispose();
  }

  Future<void> initialize() async {
    try {
      final docsDir = await getApplicationDocumentsDirectory();
      _workspaceRoot = '${docsDir.path}/ambercode_workspaces';

      await _initAndroidLinuxRuntime();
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

  Future<void> _initAndroidLinuxRuntime() async {
    try {
      final info =
          await _runtimeChannel.invokeMapMethod<String, dynamic>('getRuntimeInfo');
      if (info != null) {
        final nativeLibDir = (info['nativeLibraryDir'] ?? '').toString();
        _androidFilesDir = (info['filesDir'] ?? '').toString();
        _androidIs64Bit = info['is64Bit'] == true;
        if (nativeLibDir.isNotEmpty && _androidFilesDir.isNotEmpty) {
          linuxStatus = await configureLinuxRuntimeCmd(
            nativeLibDir: nativeLibDir,
            filesDir: _androidFilesDir,
            is64Bit: _androidIs64Bit,
          );
        }
      }
    } catch (_) {
      // En plataformas sin MethodChannel Android (ej. tests) continúa sin bloquear.
    }
  }

  Future<void> refreshLinuxStatus() async {
    try {
      linuxStatus = await getLinuxStatusCmd();
      await refreshActiveTerminalSessions(notify: false);
      notifyListeners();
    } catch (_) {}
  }

  Future<void> refreshActiveTerminalSessions({bool notify = true}) async {
    try {
      final sessions = await listActiveTerminalSessionsCmd();
      activeBackgroundTerminalSessions = sessions;
      if (notify) {
        notifyListeners();
      }
    } catch (_) {}
  }

  /// Extrae la imagen `alpine-minirootfs` acorde a 32 o 64 bits la primera vez que se usa Linux.
  Future<bool> ensureLinuxInitialized() async {
    await refreshLinuxStatus();
    if (linuxStatus.isRootfsReady) return true;
    if (!linuxStatus.hasProotBinary || _androidFilesDir.isEmpty) {
      return false;
    }
    if (isLinuxInitializing) return false;

    isLinuxInitializing = true;
    notifyListeners();

    try {
      final assetName = _androidIs64Bit
          ? 'assets/linux/alpine-minirootfs-arm64.tar.gz'
          : 'assets/linux/alpine-minirootfs-arm32.tar.gz';

      final data = await rootBundle.load(assetName);
      final bytes = data.buffer.asUint8List();

      final tmpDir = Directory('$_androidFilesDir/proot_tmp');
      if (!await tmpDir.exists()) {
        await tmpDir.create(recursive: true);
      }
      final tarballFile = File('${tmpDir.path}/alpine-minirootfs.tar.gz');
      await tarballFile.writeAsBytes(bytes, flush: true);

      linuxStatus = await installLinuxRootfsCmd(
        filesDir: _androidFilesDir,
        tarballPath: tarballFile.path,
      );

      if (await tarballFile.exists()) {
        await tarballFile.delete();
      }
      return linuxStatus.isRootfsReady;
    } catch (e) {
      terminalHistory.add(
        TerminalOutputEntry(
          command: 'bootstrap alpine',
          stdout: '',
          stderr: 'No se pudo inicializar Alpine Linux: $e',
          exitCode: 1,
          timedOut: false,
          durationMs: 0,
          timestamp: DateTime.now(),
        ),
      );
      return false;
    } finally {
      isLinuxInitializing = false;
      notifyListeners();
    }
  }

  void setHubTab(HubTab tab) {
    currentHubTab = tab;
    notifyListeners();
  }

  void setWorkspaceTab(ProjectWorkspaceTab tab) {
    currentWorkspaceTab = tab;
    if (tab == ProjectWorkspaceTab.terminal) {
      if (!linuxStatus.isRootfsReady) {
        ensureLinuxInitialized();
      } else {
        refreshActiveTerminalSessions();
      }
    }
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

  void sendConsoleErrorsToAi() {
    final errors = consoleLogs
        .where((l) => l.level == 'error' || l.level == 'warn')
        .toList();
    final recent = errors.isEmpty ? consoleLogs : errors;
    final lines = recent
        .reversed
        .take(12)
        .toList()
        .reversed
        .map((e) => '[${e.level.toUpperCase()}] ${e.message}')
        .join('\n');
    pendingAiDraftPrompt =
        'Revisa y corrige estos errores detectados en la consola de Preview:\n$lines';
    setWorkspaceTab(ProjectWorkspaceTab.aiStudio);
  }

  String? takePendingAiDraftPrompt() {
    final draft = pendingAiDraftPrompt;
    pendingAiDraftPrompt = null;
    return draft;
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
      customPreviewUrl = null;
      terminalHistory.clear();
      activeTerminalSession = null;

      await refreshProjectFiles();
      await refreshSnapshots();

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

  Future<void> reloadOpenTabsFromDisk() async {
    final proj = activeProject;
    if (proj == null) return;
    final toRemove = <String>[];
    for (final tab in openTabs) {
      try {
        final fresh = await readProjectFileCmd(
          projectDir: proj.path,
          relativePath: tab.relativePath,
        );
        tab.content = fresh;
        tab.isDirty = false;
      } catch (_) {
        toRemove.add(tab.relativePath);
      }
    }
    openTabs.removeWhere((t) => toRemove.contains(t.relativePath));
    if (openTabs.isEmpty) {
      activeTabIndex = -1;
    } else if (activeTabIndex >= openTabs.length) {
      activeTabIndex = openTabs.length - 1;
    }
    _runDiagnosticsForActiveTab();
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
      (t) =>
          t.relativePath == relativePath ||
          t.relativePath.startsWith('$relativePath/'),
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

  void connectPreviewToUrl(String? url) {
    customPreviewUrl = (url == null || url.trim().isEmpty) ? null : url.trim();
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

  Future<void> setAiReasoningEffort(AiReasoningEffort effort) async {
    if (aiSettings.reasoningEffort == effort) return;
    aiSettings = aiSettings.copyWith(reasoningEffort: effort);
    notifyListeners();
    await _settingsService.saveAiSettings(aiSettings);
  }

  Future<void> saveEditorPreferences(EditorPreferences updated) async {
    editorPrefs = updated;
    await _settingsService.saveEditorPreferences(updated);
    notifyListeners();
  }

  /// Ejecuta un comando en Alpine Linux con streaming de salida en tiempo real e interacción stdin (`y/n`).
  Future<void> runTerminalCommand(String command) async {
    final proj = activeProject;
    final trimmed = command.trim();
    if (proj == null || trimmed.isEmpty || isTerminalRunning) return;

    await saveAllTabs();
    final ready = await ensureLinuxInitialized();
    if (!ready) {
      terminalHistory.add(
        TerminalOutputEntry(
          command: trimmed,
          stdout: '',
          stderr:
              'Entorno Linux no disponible todavía (se requieren los binarios PRoot en el APK Android).',
          exitCode: 127,
          timedOut: false,
          durationMs: 0,
          timestamp: DateTime.now(),
        ),
      );
      notifyListeners();
      return;
    }

    recentCommands.remove(trimmed);
    recentCommands.insert(0, trimmed);
    if (recentCommands.length > 15) {
      recentCommands.removeLast();
    }

    await _terminalSub?.cancel();
    isTerminalRunning = true;
    activeTerminalSession = LiveTerminalSession(
      sessionId: '',
      command: trimmed,
      startedAt: DateTime.now(),
    );
    notifyListeners();

    final completer = Completer<void>();

    try {
      final stream = startTerminalSessionCmd(
        projectDir: proj.path,
        command: trimmed,
      );

      _terminalSub = stream.listen(
        (ev) async {
          final current = activeTerminalSession;
          if (current == null) return;

          var nextOutput = current.output;
          if (ev.chunk.isNotEmpty) {
            nextOutput = nextOutput + ev.chunk;
            if (nextOutput.length > 64000) {
              nextOutput = nextOutput.substring(nextOutput.length - 64000);
            }
          }

          activeTerminalSession = current.copyWith(
            sessionId: ev.sessionId.isNotEmpty ? ev.sessionId : current.sessionId,
            output: nextOutput,
            waitingForInput: ev.waitingForInput,
            isRunning: !ev.isFinished,
            exitCode: ev.exitCode,
            durationMs: ev.durationMs,
          );

          if (ev.isFinished) {
            terminalHistory.add(
              TerminalOutputEntry(
                command: current.command,
                stdout: nextOutput,
                stderr: '',
                exitCode: ev.exitCode ?? 0,
                timedOut: false,
                durationMs: ev.durationMs,
                timestamp: DateTime.now(),
              ),
            );
            activeTerminalSession = null;
            isTerminalRunning = false;
            notifyListeners();
            await refreshProjectFiles();
            await reloadOpenTabsFromDisk();
            await refreshLinuxStatus();
            if (!completer.isCompleted) {
              completer.complete();
            }
          } else {
            notifyListeners();
          }
        },
        onError: (Object err) {
          final current = activeTerminalSession;
          terminalHistory.add(
            TerminalOutputEntry(
              command: current?.command ?? trimmed,
              stdout: current?.output ?? '',
              stderr: err.toString(),
              exitCode: 1,
              timedOut: false,
              durationMs: current?.durationMs ?? 0,
              timestamp: DateTime.now(),
            ),
          );
          activeTerminalSession = null;
          isTerminalRunning = false;
          notifyListeners();
          if (!completer.isCompleted) {
            completer.complete();
          }
        },
        onDone: () {
          if (isTerminalRunning) {
            final current = activeTerminalSession;
            if (current != null) {
              terminalHistory.add(
                TerminalOutputEntry(
                  command: current.command,
                  stdout: current.output,
                  stderr: '',
                  exitCode: current.exitCode ?? 0,
                  timedOut: false,
                  durationMs: current.durationMs,
                  timestamp: DateTime.now(),
                ),
              );
            }
            activeTerminalSession = null;
            isTerminalRunning = false;
            notifyListeners();
          }
          if (!completer.isCompleted) {
            completer.complete();
          }
        },
      );

      await completer.future;
    } catch (e) {
      terminalHistory.add(
        TerminalOutputEntry(
          command: trimmed,
          stdout: '',
          stderr: e.toString(),
          exitCode: 1,
          timedOut: false,
          durationMs: 0,
          timestamp: DateTime.now(),
        ),
      );
      activeTerminalSession = null;
      isTerminalRunning = false;
      notifyListeners();
    }
  }

  /// Envía texto, `y`, `n`, `CTRL+C` o `CTRL+D` a la sesión activa (usuario o AI).
  Future<void> sendTerminalInput(
    String input, {
    String? targetSessionId,
    bool appendNewline = true,
  }) async {
    final sid = (targetSessionId ?? activeTerminalSession?.sessionId ?? '').trim();
    if (sid.isEmpty) return;
    try {
      final status = await sendTerminalInputCmd(
        sessionId: sid,
        input: input,
        appendNewline: appendNewline,
      );
      if (activeTerminalSession?.sessionId == sid) {
        activeTerminalSession = activeTerminalSession?.copyWith(
          waitingForInput: status.waitingForInput,
          isRunning: status.isRunning,
          exitCode: status.exitCode,
          durationMs: status.durationMs,
        );
      }
      await refreshActiveTerminalSessions();
    } catch (e) {
      errorMessage = 'No se pudo enviar entrada a la terminal: $e';
      notifyListeners();
    }
  }

  /// Detiene por la fuerza una sesión interactiva activa.
  Future<void> stopActiveTerminalSession({String? targetSessionId}) async {
    final sid = (targetSessionId ?? activeTerminalSession?.sessionId ?? '').trim();
    if (sid.isEmpty) return;
    try {
      await stopTerminalSessionCmd(sessionId: sid);
      await refreshActiveTerminalSessions();
    } catch (_) {}
  }

  void clearTerminalHistory() {
    terminalHistory.clear();
    notifyListeners();
  }

  Future<LinuxBackgroundServer?> startBackgroundServer(
    String command,
    int port,
  ) async {
    final proj = activeProject;
    if (proj == null) return null;
    await saveAllTabs();
    final ready = await ensureLinuxInitialized();
    if (!ready) return null;

    final srv = await startLinuxServerCmd(
      projectDir: proj.path,
      command: command,
      port: port,
    );
    await refreshLinuxStatus();
    return srv;
  }

  Future<void> stopBackgroundServer(String serverId) async {
    LinuxBackgroundServer? target;
    for (final s in linuxStatus.activeServers) {
      if (s.id == serverId) {
        target = s;
        break;
      }
    }
    await stopLinuxServerCmd(serverId: serverId);
    if (target != null && customPreviewUrl == target.url) {
      customPreviewUrl = null;
      previewReloadNonce += 1;
    }
    await refreshLinuxStatus();
  }

  Future<String> readServerLogs(String serverId) async {
    return readLinuxServerLogsCmd(serverId: serverId);
  }

  Future<void> refreshSnapshots() async {
    final proj = activeProject;
    if (proj == null) return;
    try {
      projectSnapshots = await listSnapshotsCmd(projectDir: proj.path);
      notifyListeners();
    } catch (_) {}
  }

  Future<void> createManualSnapshot(String label) async {
    final proj = activeProject;
    if (proj == null) return;
    await saveAllTabs();
    await createSnapshotCmd(projectDir: proj.path, label: label);
    await refreshSnapshots();
  }

  Future<void> restoreSnapshotById(String snapshotId, {int? turnIndex}) async {
    final proj = activeProject;
    if (proj == null) return;
    await restoreSnapshotCmd(projectDir: proj.path, snapshotId: snapshotId);
    if (turnIndex != null) {
      final historyList = _chatHistoriesByProject[proj.path];
      if (historyList != null &&
          turnIndex >= 0 &&
          turnIndex < historyList.length) {
        historyList[turnIndex] =
            historyList[turnIndex].copyWith(snapshotRestored: true);
      }
    }
    await refreshProjectFiles();
    await reloadOpenTabsFromDisk();
    await startOrRefreshPreview();
    await refreshSnapshots();
  }

  String _formatTurnForAiHistory(AiChatTurn turn) {
    final text = turn.text.trim();
    if (turn.isUser) return text;
    final summaryParts = <String>[];
    if (text.isNotEmpty) summaryParts.add(text);
    if (turn.touchedFiles.isNotEmpty) {
      summaryParts.add(
          '[Archivos modificados con herramientas: ${turn.touchedFiles.join(', ')}]');
    } else if (turn.proposedFiles.isNotEmpty) {
      final fileNames = turn.proposedFiles.map((f) => f.relativePath).join(', ');
      final status = turn.applied ? 'aplicados' : 'propuestos';
      summaryParts.add('[Archivos $status: $fileNames]');
    }
    return summaryParts.join('\n');
  }

  String _buildConsoleContextString() {
    if (consoleLogs.isEmpty) return '';
    return consoleLogs
        .reversed
        .take(25)
        .toList()
        .reversed
        .map((e) => '[${e.level.toUpperCase()}] ${e.message}')
        .join('\n');
  }

  Future<void> _consumeAiStream(
    Stream<AiStreamEvent> stream,
    List<AiChatTurn> historyList,
    int turnIdx,
  ) async {
    await _aiSub?.cancel();
    _terminalPollTimer?.cancel();
    _terminalPollTimer = Timer.periodic(
      const Duration(milliseconds: 900),
      (_) => refreshActiveTerminalSessions(),
    );

    final completer = Completer<void>();

    _aiSub = stream.listen(
      (ev) async {
        if (turnIdx < 0 || turnIdx >= historyList.length) return;
        final current = historyList[turnIdx];

        switch (ev.kind) {
          case AiStreamEventKind.status:
            historyList[turnIdx] = current.copyWith(statusText: ev.text);
            notifyListeners();
            break;

          case AiStreamEventKind.reasoningDelta:
            historyList[turnIdx] = current.copyWith(
              reasoningText: current.reasoningText + ev.text,
            );
            notifyListeners();
            break;

          case AiStreamEventKind.textDelta:
            historyList[turnIdx] = current.copyWith(
              text: current.text + ev.text,
              clearStatusText: true,
            );
            notifyListeners();
            break;

          case AiStreamEventKind.toolStarted:
            historyList[turnIdx] = current.copyWith(
              activeToolName: ev.toolName,
              activeToolArgs: ev.toolArgsSummary,
              statusText: ev.text,
            );
            notifyListeners();
            if (ev.toolName == 'run_terminal') {
              refreshActiveTerminalSessions();
            }
            break;

          case AiStreamEventKind.toolFinished:
            final nextLogs = List<AiToolCallLog>.from(current.toolLogs);
            if (ev.toolLog != null) {
              nextLogs.add(ev.toolLog!);
            }
            historyList[turnIdx] = current.copyWith(
              toolLogs: nextLogs,
              touchedFiles: ev.touchedFiles.isNotEmpty
                  ? ev.touchedFiles
                  : current.touchedFiles,
              clearActiveTool: true,
            );
            notifyListeners();
            refreshActiveTerminalSessions();
            break;

          case AiStreamEventKind.filesTouched:
            historyList[turnIdx] = current.copyWith(
              touchedFiles: ev.touchedFiles,
            );
            notifyListeners();
            await refreshProjectFiles();
            await reloadOpenTabsFromDisk();
            break;

          case AiStreamEventKind.completed:
            final resp = ev.finalResponse;
            if (resp != null) {
              if (resp.touchedFiles.isNotEmpty) {
                await refreshProjectFiles();
                await reloadOpenTabsFromDisk();
                await startOrRefreshPreview();
                await refreshSnapshots();
              }
              await refreshLinuxStatus();

              final finalReasoning = resp.reasoningText.trim().isNotEmpty
                  ? resp.reasoningText.trim()
                  : current.reasoningText.trim();

              if (resp.pendingSecurityApproval != null) {
                if (current.text.trim().isEmpty &&
                    finalReasoning.isEmpty &&
                    current.toolLogs.isEmpty) {
                  historyList.removeAt(turnIdx);
                } else {
                  historyList[turnIdx] = current.copyWith(
                    reasoningText: finalReasoning,
                    isStreaming: false,
                    clearActiveTool: true,
                    clearStatusText: true,
                  );
                }
                pendingSecurityApproval = resp.pendingSecurityApproval;
              } else {
                pendingSecurityApproval = null;
                historyList[turnIdx] = AiChatTurn(
                  isUser: false,
                  text: resp.explanation,
                  reasoningText: finalReasoning,
                  proposedFiles: resp.proposedFiles,
                  toolLogs: resp.toolLogs,
                  touchedFiles: resp.touchedFiles,
                  securityWarnings: resp.securityWarnings,
                  snapshotId: resp.snapshotId,
                  suggestedPreviewUrl: resp.suggestedPreviewUrl,
                  applied: resp.touchedFiles.isNotEmpty,
                  isStreaming: false,
                  timestamp: current.timestamp,
                );
              }
            } else {
              historyList[turnIdx] = current.copyWith(
                isStreaming: false,
                clearActiveTool: true,
                clearStatusText: true,
              );
            }
            notifyListeners();
            if (!completer.isCompleted) {
              completer.complete();
            }
            break;

          case AiStreamEventKind.error:
            pendingSecurityApproval = null;
            historyList[turnIdx] = current.copyWith(
              text: current.text.trim().isEmpty
                  ? ev.text
                  : '${current.text}\n\n[Error]: ${ev.text}',
              isError: true,
              isStreaming: false,
              clearActiveTool: true,
              clearStatusText: true,
            );
            notifyListeners();
            if (!completer.isCompleted) {
              completer.complete();
            }
            break;
        }
      },
      onError: (Object err) {
        pendingSecurityApproval = null;
        if (turnIdx >= 0 && turnIdx < historyList.length) {
          historyList[turnIdx] = historyList[turnIdx].copyWith(
            text: err.toString(),
            isError: true,
            isStreaming: false,
            clearActiveTool: true,
            clearStatusText: true,
          );
        }
        notifyListeners();
        if (!completer.isCompleted) {
          completer.complete();
        }
      },
      onDone: () {
        if (turnIdx >= 0 && turnIdx < historyList.length) {
          final cur = historyList[turnIdx];
          if (cur.isStreaming) {
            final emptyEnd = cur.text.trim().isEmpty &&
                cur.reasoningText.trim().isEmpty &&
                cur.toolLogs.isEmpty &&
                !cur.isError;
            historyList[turnIdx] = cur.copyWith(
              text: emptyEnd
                  ? 'La conexión con la AI terminó sin respuesta. Verifica tu conexión, API Key o modelo e intenta de nuevo.'
                  : cur.text,
              isError: emptyEnd ? true : cur.isError,
              isStreaming: false,
              clearActiveTool: true,
              clearStatusText: true,
            );
            notifyListeners();
          }
        }
        if (!completer.isCompleted) {
          completer.complete();
        }
      },
    );

    try {
      await completer.future;
    } finally {
      _terminalPollTimer?.cancel();
      _terminalPollTimer = null;
      await refreshActiveTerminalSessions();
    }
  }

  Future<void> sendAiPrompt(
    String prompt, {
    bool includeConsoleLogs = true,
  }) async {
    final proj = activeProject;
    if (proj == null ||
        isAiGenerating ||
        pendingSecurityApproval != null) {
      return;
    }
    await saveAllTabs();

    if (!linuxStatus.isRootfsReady && linuxStatus.hasProotBinary) {
      await ensureLinuxInitialized();
    }

    final historyList = _chatHistoriesByProject.putIfAbsent(
      proj.path,
      () => [],
    );

    final priorHistory = historyList
        .where((turn) => !turn.isError && !turn.isStreaming)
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
    historyList.add(
      AiChatTurn(
        isUser: false,
        text: '',
        isStreaming: true,
        statusText: 'Conectando con el modelo AI...',
        timestamp: DateTime.now(),
      ),
    );
    final assistantTurnIdx = historyList.length - 1;
    isAiGenerating = true;
    notifyListeners();

    try {
      final stream = streamAiCodingRequestCmd(
        request: AiCodingRequest(
          provider: aiSettings.provider,
          apiKey: aiSettings.apiKey,
          model: aiSettings.model,
          baseUrl: aiSettings.baseUrl,
          reasoningEffort: aiSettings.reasoningEffort,
          userPrompt: prompt,
          projectDir: proj.path,
          activeFilePath: activeTab?.relativePath ?? '',
          chatHistory: priorHistory,
          consoleLogsContext:
              includeConsoleLogs ? _buildConsoleContextString() : '',
        ),
      );
      await _consumeAiStream(stream, historyList, assistantTurnIdx);
    } catch (e) {
      pendingSecurityApproval = null;
      if (assistantTurnIdx >= 0 && assistantTurnIdx < historyList.length) {
        historyList[assistantTurnIdx] = historyList[assistantTurnIdx].copyWith(
          text: e.toString(),
          isError: true,
          isStreaming: false,
          clearActiveTool: true,
          clearStatusText: true,
        );
      }
    } finally {
      isAiGenerating = false;
      notifyListeners();
    }
  }

  Future<void> resolvePendingSecurityApproval(bool approved) async {
    final proj = activeProject;
    final pending = pendingSecurityApproval;
    if (proj == null || pending == null || isAiGenerating) return;

    final historyList = _chatHistoriesByProject.putIfAbsent(
      proj.path,
      () => [],
    );

    pendingSecurityApproval = null;
    historyList.add(
      AiChatTurn(
        isUser: false,
        text: '',
        isStreaming: true,
        statusText: approved
            ? 'Ejecutando acción autorizada...'
            : 'Bloqueando acción y reanudando AI...',
        timestamp: DateTime.now(),
      ),
    );
    final turnIdx = historyList.length - 1;
    isAiGenerating = true;
    notifyListeners();

    try {
      final stream = resolveAiSecurityApprovalStreamCmd(
        approvalId: pending.approvalId,
        approved: approved,
      );
      await _consumeAiStream(stream, historyList, turnIdx);
    } catch (e) {
      pendingSecurityApproval = null;
      if (turnIdx >= 0 && turnIdx < historyList.length) {
        historyList[turnIdx] = historyList[turnIdx].copyWith(
          text: e.toString(),
          isError: true,
          isStreaming: false,
          clearActiveTool: true,
          clearStatusText: true,
        );
      }
    } finally {
      isAiGenerating = false;
      notifyListeners();
    }
  }

  Future<SecurityScanReport?> runProjectSecurityScan() async {
    final proj = activeProject;
    if (proj == null || isSecurityScanning) return null;
    await saveAllTabs();

    isSecurityScanning = true;
    notifyListeners();

    try {
      final report = await scanProjectSecurityCmd(projectDir: proj.path);
      lastProjectSecurityScan = report;
      return report;
    } finally {
      isSecurityScanning = false;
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
        text: 'Proyecto ${project.name} exportado desde AmberCode IDE',
        files: [XFile(zipPath)],
      ),
    );
  }
}
