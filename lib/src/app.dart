// The app shell: the kit's AgentWorkbench on a backend the HostController
// owns, with settings and failure notices around it.

import 'dart:async';
import 'dart:ui' show AppExitResponse;

import 'package:bb_mascots/bb_mascots.dart' show MascotPose;
import 'package:bb_ui/chat.dart';
import 'package:bb_ui/bb_ui.dart';
import 'package:bb_ui/code.dart' show CodeLanguages;
import 'package:flutter/foundation.dart' show LicenseEntry;
import 'package:flutter/services.dart'
    show HardwareKeyboard, KeyDownEvent, KeyEvent, LogicalKeyboardKey;
import 'package:flutter/widgets.dart';

import 'app_tokens.dart';
import 'code_languages.dart';
import 'config.dart' show sameWorkspace;
import 'feedback/feedback_controller.dart';
import 'feedback/feedback_sheet.dart';
import 'files/files_back.dart';
import 'files/files_controller.dart';
import 'files/files_kind.dart';
import 'files/files_pane.dart';
import 'files/host_files.dart';
import 'files/host_path.dart' show isAbsolute, join, nameOf;
import 'guarded_backend.dart';
import 'host_controller.dart';
import 'search/chat_search.dart' show ChatSearchController, ChatSearcher;
import 'search/search_widgets.dart';
import 'remote/host_links.dart';
import 'remote/hosts_controller.dart';
import 'remote/project_groups.dart';
import 'remote/remote_chats.dart';
import 'remote/remote_workbench.dart';
import 'platform/releases.dart';
import 'platform/safe_link.dart';
import 'preferences.dart';
import 'screens/cat.dart';
import 'screens/diff_review.dart';
import 'screens/host_open_notice.dart';
import 'screens/needs_setup_notice.dart';
import 'screens/notice.dart';
import 'screens/phone_home.dart';
import 'screens/saved_notice.dart';
import 'screens/screen_intents.dart';
import 'screens/tray_notice.dart';
import 'screens/trust_notice.dart';
import 'screens/update_dialog.dart';
import 'screens/workspace_menu.dart';
import 'settings/licences_page.dart';
import 'settings/settings_shell.dart';

class BubblePawApp extends StatefulWidget {
  const BubblePawApp({
    super.key,
    required this.controller,
    required this.feedback,
    this.brightness,
    this.density = Density.pointer,
    this.services = const PlatformServices(),
    this.licenceSource = LicencesPage.defaultSource,
    this.shakes,
  });

  /// Each event opens the feedback sheet, like Ctrl+Shift+F. The phone passes
  /// the device's shakes; null (Desktop) does nothing.
  final Stream<void>? shakes;

  final HostController controller;

  /// Saved feedback, and what the feedback sheet writes to.
  final FeedbackController feedback;

  /// The network and the operating system, for About.
  final PlatformServices services;

  /// Where the Licences page reads its entries.
  final Stream<LicenseEntry> Function() licenceSource;

  /// Forces light or dark; follows the platform when null.
  final Brightness? brightness;

  /// How the user points: control heights, icon sizes and the type ramp.
  /// Pointer on the desktop; the phone passes touch. Layout follows the
  /// size class of each pane, not this.
  final Density density;

  @override
  State<BubblePawApp> createState() => _BubblePawAppState();
}

class _BubblePawAppState extends State<BubblePawApp> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onStateChange: (state) {
        if (state != AppLifecycleState.resumed) {
          unawaited(widget.controller.flushDrafts());
        }
      },
      onExitRequested: () async {
        await widget.controller.flushDrafts();
        await widget.controller.close();
        return AppExitResponse.exit;
      },
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => WidgetsApp(
    title: 'BubblePaw',
    color: AppColors.light.desk,
    debugShowCheckedModeBanner: false,
    pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
      settings: settings,
      pageBuilder: (context, animation, secondary) => builder(context),
    ),
    // The theme sits above the navigator, so overlays (selection handles,
    // menus) read it too.
    builder: (context, child) => ListenableBuilder(
      listenable: widget.controller,
      // Follows the system text size up to double.
      builder: (context, _) => MediaQuery.withClampedTextScaling(
        maxScaleFactor: 2,
        child: BbThemeScope(
          brightness:
              widget.brightness ??
              switch (widget.controller.prefs.theme) {
                ThemeSetting.light => Brightness.light,
                ThemeSetting.dark => Brightness.dark,
                ThemeSetting.system => MediaQuery.platformBrightnessOf(context),
              },
          density: widget.density,
          child: CodeLanguages(languages: appCodeLanguages, child: child!),
        ),
      ),
    ),
    home: AppShell(
      controller: widget.controller,
      feedback: widget.feedback,
      services: widget.services,
      licenceSource: widget.licenceSource,
      shakes: widget.shakes,
    ),
  );
}

/// Draws the state of [controller]: settings, a notice, or the workbench.
/// Ctrl+Shift+F opens the feedback sheet over any of them.
class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    required this.controller,
    required this.feedback,
    this.services = const PlatformServices(),
    this.licenceSource = LicencesPage.defaultSource,
    this.shakes,
  });

  final HostController controller;
  final FeedbackController feedback;
  final Stream<void>? shakes;
  final PlatformServices services;
  final Stream<LicenseEntry> Function() licenceSource;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  // The root the screenshot is taken from.
  final _root = GlobalKey();
  StreamSubscription<void>? _shakes;

  // What the chat list or chat under the system bars reports.
  final _bars = ValueNotifier<Color?>(null);

  HostController get controller => widget.controller;
  FeedbackController get feedback => widget.feedback;

  /// Takes the screenshot of the window as it is, then opens the sheet.
  Future<void> _sendFeedback() async {
    if (feedback.sheetOpen) return;
    final shot = await captureWindow(_root)
        .timeout(const Duration(seconds: 3), onTimeout: () => null);
    if (!mounted) return;
    await showFeedbackSheet(context, controller: feedback, shot: shot);
  }

  @override
  void initState() {
    super.initState();
    // Not a focus shortcut: it must work whatever has the focus, and the
    // update dialog and the sheet take the focus for their own Escape.
    HardwareKeyboard.instance.addHandler(_onKey);
    _shakes = widget.shakes?.listen((_) => unawaited(_sendFeedback()));
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    unawaited(_shakes?.cancel());
    _bars.dispose();
    super.dispose();
  }

  bool _onKey(KeyEvent event) {
    if (event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.keyF ||
        !HardwareKeyboard.instance.isControlPressed ||
        !HardwareKeyboard.instance.isShiftPressed) {
      return false;
    }
    unawaited(_sendFeedback());
    return true;
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    key: _root,
    child: ListenableBuilder(
      listenable: Listenable.merge([controller, feedback]),
      builder: (context, _) => Actions(
        actions: _actions(),
        child: _insets(
          context,
          Stack(
            children: [
              Positioned.fill(child: _screen(context)),
              // The notices stack up from the bottom right, newest kind on top,
              // each as tall as its text needs. Bounded on both sides, so a long
              // message wraps on a phone.
              if (controller.trayNoticePending ||
                  controller.trust?.pending != null ||
                  controller.needsSetupPending ||
                  feedback.savedId != null ||
                  controller.openError != null)
                Positioned(
                  left: Space.lg,
                  right: Space.lg,
                  bottom: Space.lg,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    spacing: Space.sm,
                    children: [
                      if (controller.openError != null)
                        HostOpenNotice(message: controller.openError!),
                      if (feedback.savedId != null)
                        SavedNotice(
                          id: feedback.savedId!,
                          canOpen: feedback.openFolderAt != null,
                        ),
                      if (controller.needsSetupPending)
                        const NeedsSetupNotice(),
                      if (controller.trust?.pending case final pending?)
                        TrustNotice(
                          workspace: pending,
                          busy: controller.trust!.busy(pending.path),
                          error: controller.trust!.error,
                          onTrust: () =>
                              unawaited(controller.trust!.trustPending()),
                        ),
                      if (controller.trayNoticePending) const TrayNotice(),
                    ],
                  ),
                ),
              if (controller.updates.dialogOpen)
                Positioned.fill(
                  child: UpdateDialog(
                    updates: controller.updates,
                    services: widget.services,
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );

  /// The phone draws between the status bar and the gesture bar, and above
  /// the keyboard; the bars are painted in the screen's own colour.
  Widget _insets(BuildContext context, Widget child) {
    if (controller.localHost) return child;
    final theme = context.bb;
    // Each bar takes the colour of the surface next to it.
    return ValueListenableBuilder<Color?>(
      valueListenable: _bars,
      builder: (context, color, _) => SystemInsets(
        color: controller.settingsOpen || controller.backend == null
            ? theme.canvas
            : color ?? theme.rail,
        child: child,
      ),
    );
  }

  /// The commands of the shell and its notices, answered where their state
  /// lives. Made in `build`, so the guards are asked again on every change.
  Map<Type, Action<Intent>> _actions() => {
    RestartHostIntent: IntentAction<RestartHostIntent>(
      (_, _) => unawaited(controller.restart()),
    ),
    OpenSettingsIntent: IntentAction<OpenSettingsIntent>(
      (_, _) => controller.openSettings(),
    ),
    DismissHostOpenNoticeIntent: IntentAction<DismissHostOpenNoticeIntent>(
      (_, _) => controller.dismissOpenError(),
    ),
    OpenSavedFeedbackIntent: IntentAction<OpenSavedFeedbackIntent>(
      (_, _) => unawaited(feedback.open(feedback.savedId)),
    ),
    DismissSavedFeedbackIntent: IntentAction<DismissSavedFeedbackIntent>(
      (_, _) => feedback.dismissSaved(),
    ),
    OpenModelsIntent: IntentAction<OpenModelsIntent>(
      (_, _) => controller.openModelsFromNotice(),
    ),
    DismissNeedsSetupIntent: IntentAction<DismissNeedsSetupIntent>(
      (_, _) => controller.dismissNeedsSetup(),
    ),
    DismissTrustPromptIntent: IntentAction<DismissTrustPromptIntent>(
      (_, _) => controller.trust?.dismiss(),
    ),
    DismissTrayNoticeIntent: IntentAction<DismissTrayNoticeIntent>(
      (_, _) => controller.dismissTrayNotice(),
    ),
  };

  /// The hosts in the switcher; null when this app has no saved hosts side.
  HostMenu? _hostMenu() {
    final hosts = controller.hosts;
    if (hosts == null) return null;
    return HostMenu(
      listenable: Listenable.merge([controller, hosts]),
      choices: () => hostChoices(controller, hosts),
      onPick: (id) {
        if (id == null) {
          unawaited(controller.openLocalHost());
        } else {
          unawaited(controller.openRemoteHost(id));
        }
      },
      onAdd: controller.requestAddHost,
    );
  }

  /// The phone: the open host's chats, or the empty home without one.
  Widget _phone() {
    final backend = controller.backend;
    final hosts = controller.hosts;
    if (backend == null) {
      return ListenableBuilder(
        listenable: hosts ?? controller,
        builder: (context, _) => PhoneHome(
          hostMenu: _hostMenu(),
          onSettings: controller.openSettings,
          onAddHost: controller.requestAddHost,
          hasHosts: hosts != null && hosts.hosts.isNotEmpty,
          opening: controller.opening,
          mascot: controller.prefs.mascot,
        ),
      );
    }
    return Workbench(
      // A new host is a new workbench.
      key: ObjectKey(backend),
      backend: backend,
      createdChats: controller.createdChats,
      now: controller.now,
      workspaceName: '',
      initials: '',
      onSettings: controller.openSettings,
      hostMenu: _hostMenu(),
      remoteRows: controller.remoteRows,
      remoteRail: controller.remoteRail,
      remoteSearch: controller.remoteSearch,
      remoteName: controller.openHost?.label ?? 'Host',
      files: controller.files,
      drafts: controller.drafts,
      finishedTurnsOpen: controller.prefs.turnLayout == TurnLayoutSetting.open,
      mascot: controller.prefs.mascot,
      openLink: widget.services.open,
      phone: true,
      barColor: _bars,
    );
  }

  Widget _screen(BuildContext context) {
    final services = widget.services;
    final pickFolder = services.files?.pickFolder;
    final licenceSource = widget.licenceSource;
    if (controller.settingsOpen) {
      return SettingsShell(
        // A fresh page each time it opens.
        key: ValueKey(('settings', controller.config)),
        controller: controller,
        services: services,
        feedback: feedback,
        onSendFeedback: () => unawaited(_sendFeedback()),
        licenceSource: licenceSource,
        onClose: controller.closeSettings,
        phone: !controller.localHost,
      );
    }
    if (!controller.localHost) return _phone();
    return switch (controller.phase) {
      HostPhase.stopped => Notice(
        title: 'The host is not running',
        message:
            'BubblePaw starts without the host while "Start the host when '
            'BubblePaw starts" is off. Chats are unavailable until it runs.',
        actions: [
          Button.primary(
            key: const ValueKey('notice-start'),
            label: 'Start',
            semanticLabel: 'Start the host',
            icon: Ico.turnInto,
            intent: const RestartHostIntent(),
          ),
          Button.secondary(
            key: const ValueKey('notice-settings'),
            label: 'Settings',
            intent: const OpenSettingsIntent(),
          ),
        ],
      ),
      HostPhase.starting => Notice(
        title: controller.usingScripted
            ? 'Starting the scripted backend'
            : 'Starting BubblePaw',
        message: 'Connecting to the host. Chats appear when it answers.',
      ),
      HostPhase.failed => Notice(
        title: controller.failure!.title,
        message: controller.failure!.message,
        picture: Cat(
          setting: controller.prefs.mascot,
          pose: MascotPose.confused,
          size: MascotSizes.notice,
        ),
        actions: [
          Button.primary(
            key: const ValueKey('notice-restart'),
            label: 'Restart',
            icon: Ico.turnInto,
            intent: const RestartHostIntent(),
          ),
          Button.secondary(
            key: const ValueKey('notice-settings'),
            label: 'Settings',
            intent: const OpenSettingsIntent(),
          ),
        ],
      ),
      HostPhase.running => Workbench(
        // A new host is a new workbench.
        key: ObjectKey(controller.backend),
        backend: controller.backend!,
        createdChats: controller.createdChats,
        now: controller.now,
        workspaceName: controller.workspaceLabel,
        initials: controller.workspaceInitials,
        onSettings: controller.openSettings,
        workspace: controller.config?.workspaceDirectory ?? '',
        workspaces: controller.recentWorkspaces,
        onSwitchWorkspace: (path) =>
            unawaited(controller.switchWorkspace(path)),
        onOpenChatIn: (path, chatId) =>
            unawaited(controller.switchWorkspace(path, openChat: chatId)),
        initialChatId: controller.openChat,
        localSearch: controller.localSearch,
        localWorkspaceOf: controller.localWorkspaceOf,
        pickFolder: pickFolder == null
            ? null
            : () => pickFolder(confirm: 'Open'),
        hostMenu: _hostMenu(),
        remoteRows: controller.remoteRows,
        remoteRail: controller.remoteRail,
        remoteSearch: controller.remoteSearch,
        remoteName: controller.openHost?.label ?? 'Host',
        files: controller.files,
        drafts: controller.drafts,
        finishedTurnsOpen:
            controller.prefs.turnLayout == TurnLayoutSetting.open,
        mascot: controller.prefs.mascot,
        openLink: widget.services.open,
      ),
    };
  }
}

/// The kit's workbench plus the diff overlay and rewind navigation.
class Workbench extends StatefulWidget {
  const Workbench({
    super.key,
    required this.backend,
    required this.workspaceName,
    required this.initials,
    required this.onSettings,
    required this.openLink,
    this.workspace = '',
    this.workspaces = const [],
    this.hostMenu,
    this.onSwitchWorkspace,
    this.pickFolder,
    this.createdChats,
    this.now,
    this.remoteRows,
    this.remoteRail,
    this.remoteSearch,
    this.remoteName = 'Host',
    this.files,
    required this.drafts,
    this.localSearch,
    this.localWorkspaceOf,
    this.onOpenChatIn,
    this.initialChatId,
    this.phone = false,
    this.finishedTurnsOpen = false,
    this.mascot = MascotSetting.automatic,
    this.barColor,
  });

  /// How this computer's host searches chat titles; null when it cannot, and
  /// the rail then keeps its plain Search row.
  final ChatSearcher? localSearch;

  /// A chat's project path on this computer's host, to group search results
  /// and to tell a chat of another project.
  final String? Function(String chatId)? localWorkspaceOf;

  /// Picks a search result of another project: switches to the project at
  /// the path and opens the chat there.
  final void Function(String path, String chatId)? onOpenChatIn;

  /// The chat to open first.
  final String? initialChatId;

  /// Whether the steps of a finished turn start open (Settings, General, Turn
  /// layout).
  final bool finishedTurnsOpen;

  /// The cat of the chats and of an empty chat list.
  final MascotSetting mascot;

  /// A phone: the chat list is home, a chat opens over it, and the host menu
  /// is a sheet from the bottom.
  final bool phone;

  /// Where the phone's chat list or chat reports the colour its status and
  /// gesture bars take.
  final ValueNotifier<Color?>? barColor;

  final GuardedBackend backend;
  final Stream<ChatSummary>? createdChats;
  final DateTime? now;
  final String workspaceName;
  final String initials;
  final VoidCallback onSettings;

  /// Opens a link of a message outside the app.
  final Future<void> Function(Uri url) openLink;

  /// The open workspace's path and the recent ones the rail menu lists.
  final String workspace;
  final List<String> workspaces;

  /// Switches to a workspace; the host restarts with it.
  final ValueChanged<String>? onSwitchWorkspace;

  /// Asks for a folder for "Open folder…".
  final Future<String?> Function()? pickFolder;

  /// The hosts group of the rail menu; null for none.
  final HostMenu? hostMenu;

  /// Set for an open saved host: its chat rows, which project groups are
  /// open and its name. The rail then groups the chats by project.
  final RemoteChatRows? remoteRows;
  final ProjectRailState? remoteRail;

  /// How the open saved host searches chat titles; null when it cannot, and
  /// the rail then has no search box.
  final ChatSearcher? remoteSearch;
  final String remoteName;

  /// The open host's files calls; null for a backend that has none (the
  /// scripted one).
  final HostFiles? files;

  /// The open host's unsaved drafts, kept in memory and on disk.
  final Drafts drafts;

  @override
  State<Workbench> createState() => _WorkbenchState();
}

class _WorkbenchState extends State<Workbench> {
  StreamSubscription<ChatSummary>? _created;
  String? _openChatId;
  FileDiff? _review;
  final RailController _rail = RailController();

  // Chat search in the rail of this computer's host; a saved host's
  // RemoteWorkbench has its own.
  late final ChatSearchController? _search =
      widget.remoteRows == null && !widget.phone && widget.localSearch != null
      ? ChatSearchController(searcher: widget.localSearch!)
      : null;

  final FilesBack _filesBack = FilesBack();
  final Map<String, FilesController> _files = {};
  final Map<String, String?> _fileSessions = {};
  bool _pruneScheduled = false;

  // The workspace holds the Context pane when the backend has it, and the
  // Files panes the person opens when the backend has files. On a compact
  // screen the kit shows it as a full-screen sheet, closed at the start.
  late final WorkspaceController? _workspace =
      widget.files == null &&
          !widget.backend.capabilities.has(KitCapability.context)
      ? null
      : _makeWorkspace();

  WorkspaceController _makeWorkspace() {
    final controller = WorkspaceController();
    if (widget.backend.capabilities.has(KitCapability.context)) {
      controller.addPane(WorkspaceKind.context.id);
    }
    return controller;
  }

  @override
  void initState() {
    super.initState();
    _openChatId = widget.initialChatId;
    _workspace?.addListener(_workspaceChanged);
    // Not a focus shortcut: Ctrl+K works from the chat as well.
    if (_search != null) HardwareKeyboard.instance.addHandler(_onSearchKey);
    // A rewind makes a new chat; open it. The key also refreshes the rail.
    _created = widget.createdChats?.listen((chat) {
      if (mounted) setState(() => _openChatId = chat.id);
    });
  }

  @override
  void dispose() {
    unawaited(_created?.cancel());
    HardwareKeyboard.instance.removeHandler(_onSearchKey);
    _search?.dispose();
    _rail.dispose();
    _workspace?.removeListener(_workspaceChanged);
    for (final controller in _files.values) {
      controller.dispose();
    }
    _files.clear();
    unawaited(widget.drafts.flush());
    _filesBack.dispose();
    _workspace?.dispose();
    super.dispose();
  }

  /// Drops the controllers of Files tabs that were closed, after the tree
  /// has stopped drawing them.
  void _workspaceChanged() {
    if (_pruneScheduled) return;
    _pruneScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _pruneScheduled = false;
      if (!mounted || _workspace == null) return;
      final active = {for (final tab in _workspace.layout.tabs) tab.id};
      final gone = [
        for (final id in _files.keys)
          if (!active.contains(id)) id,
      ];
      for (final id in gone) {
        _files.remove(id)?.dispose();
        _fileSessions.remove(id);
      }
    });
  }

  FilesController _makeFilesController(
    String tabId, {
    String? sessionId,
    String? openPath,
    int? openLine,
  }) {
    final controller = FilesController(widget.files!, drafts: widget.drafts);
    _files[tabId] = controller;
    _fileSessions[tabId] = sessionId;
    controller.addListener(() => _syncTabTitle(tabId, controller));
    unawaited(_startFiles(controller, tabId, sessionId, openPath, openLine));
    return controller;
  }

  Future<void> _startFiles(
    FilesController controller,
    String tabId,
    String? sessionId,
    String? openPath,
    int? openLine,
  ) async {
    await controller.start(sessionId: sessionId);
    if (!identical(_files[tabId], controller)) return;
    if (openPath != null) await controller.openFile(openPath, line: openLine);
  }

  /// Keeps the tab's title and unsaved mark in step with its file.
  void _syncTabTitle(String tabId, FilesController controller) {
    final workspace = _workspace;
    if (workspace == null) return;
    final tab = workspace.layout.tabs
        .where((t) => t.id == tabId)
        .firstOrNull;
    if (tab == null) return;
    final path = controller.filePath;
    final title = path == null ? filesKind.label : nameOf(path);
    final unsaved = controller.hasDraft;
    if (path == null && tab.title == null && !unsaved) return;
    if (tab.title == title && tab.unsaved == unsaved) return;
    workspace.updateTab(tabId, title: title, unsaved: unsaved);
  }

  Widget _filesForTab(BuildContext context, WorkspaceTab tab) {
    if (tab.kind != filesKind.id) return const SizedBox.shrink();
    if (widget.files == null) {
      return Center(
        child: Text(
          'Files are not available from this host.',
          style: ts(context.type.ui, context.colors.textSecondary),
        ),
      );
    }
    final controller =
        _files[tab.id] ??
        _makeFilesController(
          tab.id,
          sessionId: widget.backend.currentChat.value,
        );
    return FilesPane(
      key: ValueKey('files-pane-${tab.id}'),
      controller: controller,
      back: widget.remoteRows != null ? _filesBack : null,
    );
  }

  String? _basePath(String? chatId) {
    final id = chatId ?? widget.backend.currentChat.value;
    if (widget.remoteRows != null) {
      return id == null ? null : widget.remoteRows!.workspaceOf(id);
    }
    final local = id == null ? null : widget.localWorkspaceOf?.call(id);
    if (local != null && local.isNotEmpty) return local;
    return widget.workspace.isEmpty ? null : widget.workspace;
  }

  String? _resolveFileTarget(String target, {String? chatId}) {
    final raw = target.trim();
    if (raw.isEmpty || raw.startsWith('#')) return null;
    if (isAbsolute(raw)) return raw;
    final uri = Uri.tryParse(raw);
    if (uri != null && uri.scheme == 'file') {
      var path = Uri.decodeComponent(uri.path);
      if (RegExp(r'^/[A-Za-z]:[\\/]').hasMatch(path)) {
        path = path.substring(1);
      }
      return path.isEmpty ? null : path;
    }
    if (uri != null && uri.hasScheme) return null;
    final base = _basePath(chatId);
    if (base == null || base.isEmpty) return null;
    return join(base, raw);
  }

  String? _fileTab(String? path, {required bool first}) {
    final workspace = _workspace;
    if (workspace == null) return null;
    for (final tab in workspace.layout.tabs) {
      if (tab.kind != filesKind.id) continue;
      if (!first) {
        final controller = _files[tab.id];
        if (controller == null || controller.filePath != path) continue;
      }
      return tab.id;
    }
    return null;
  }

  void _openPathInFiles(String path, {String? chatId, int? line}) {
    final workspace = _workspace;
    if (workspace == null || widget.files == null) return;
    final sessionId = chatId ?? widget.backend.currentChat.value;
    final matching = _fileTab(path, first: false);
    if (matching != null) {
      workspace.activate(matching);
      if (line != null) _files[matching]?.goToLine(line);
      _showWorkspace();
      return;
    }
    final existing = _fileTab(null, first: true);
    if (existing != null) {
      final controller =
          _files[existing] ??
          _makeFilesController(
            existing,
            sessionId: _fileSessions[existing] ?? sessionId,
      );
      workspace.activate(existing);
      unawaited(controller.openFile(path, line: line));
      _showWorkspace();
      return;
    }
    final before = {for (final tab in workspace.layout.tabs) tab.id};
    workspace.addPane(filesKind.id);
    final added = workspace.layout.tabs
        .where((tab) => !before.contains(tab.id))
        .firstOrNull;
    if (added == null) return;
    _makeFilesController(
      added.id,
      sessionId: sessionId,
      openPath: path,
      openLine: line,
    );
    _showWorkspace();
  }

  /// Opens a Files pane on the host's home folder, without a chat.
  void _openFilesAtHome() {
    final workspace = _workspace;
    if (workspace == null || widget.files == null) return;
    final existing = _fileTab(null, first: true);
    if (existing != null) {
      workspace.activate(existing);
      _showWorkspace();
      return;
    }
    final before = {for (final tab in workspace.layout.tabs) tab.id};
    workspace.addPane(filesKind.id);
    final added = workspace.layout.tabs
        .where((tab) => !before.contains(tab.id))
        .firstOrNull;
    if (added == null) return;
    _makeFilesController(added.id, sessionId: null);
    _showWorkspace();
  }

  /// Shows the workspace beside the chat.
  void _showWorkspace() => _workspace?.show();

  void _openFromChat(String target) {
    final path = _resolveFileTarget(target);
    if (path != null) _openPathInFiles(path);
  }

  void _openPathFromChat(String path, int? line) {
    final resolved = _resolveFileTarget(path);
    if (resolved != null) _openPathInFiles(resolved, line: line);
  }

  /// Ctrl+K (Cmd+K) puts the cursor in the search box, showing the rail
  /// first when it is hidden.
  bool _onSearchKey(KeyEvent event) {
    if (_search == null ||
        event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.keyK ||
        !(HardwareKeyboard.instance.isControlPressed ||
            HardwareKeyboard.instance.isMetaPressed)) {
      return false;
    }
    // The room this page has, as the kit's rail measures it.
    _rail.show(SizeClass.forWidth(context.size!.width));
    _focusSearch();
    return true;
  }

  // A rail that was hidden builds its box a few frames later; ask again until
  // the box is there.
  void _focusSearch([int tries = 30]) {
    final search = _search;
    if (search == null || !mounted) return;
    search.focus.requestFocus();
    if (search.focus.context == null && tries > 0) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _focusSearch(tries - 1),
      );
    }
  }

  // A result of this project opens in place; one of another project switches
  // to that project first, as the project menu does, and opens there.
  void _openResult(ChatSummary chat, ValueChanged<ChatSummary> select) {
    final path = widget.localWorkspaceOf?.call(chat.id);
    final here = widget.workspace;
    final switchTo = widget.onOpenChatIn;
    if (switchTo != null &&
        path != null &&
        path.isNotEmpty &&
        here.isNotEmpty &&
        !sameWorkspace(path, here)) {
      switchTo(path, chat.id);
      return;
    }
    select(chat);
  }

  void _openWorkspaceMenu() {
    if (widget.phone) {
      final hosts = widget.hostMenu;
      if (hosts != null) unawaited(showHostSheet(context, hosts: hosts));
      return;
    }
    final switchTo = widget.onSwitchWorkspace;
    if (switchTo == null) return;
    unawaited(
      showWorkspaceMenu(
        context,
        current: widget.workspace,
        workspaces: widget.workspaces,
        hosts: widget.hostMenu,
        onPick: switchTo,
        onOpenFolder: () async {
          final path = await widget.pickFolder?.call();
          if (path != null && path.trim().isNotEmpty) switchTo(path);
        },
      ),
    );
  }

  void _showDiff(FileDiff diff) => setState(() => _review = diff);

  // The target is a model's text: web and mail addresses open outside, and
  // links to local files open in the Files pane. Other schemes do nothing.
  void _openLink(String target) {
    final raw = target.trim();
    if (raw.isEmpty) return;
    final parsed = Uri.tryParse(raw);
    final url = parsed == null ? null : safeLink(parsed);
    if (url != null) {
      unawaited(_open(url));
      return;
    }
    _openFromChat(raw);
  }

  Future<void> _open(Uri url) async {
    try {
      await widget.openLink(url);
    } on Object {
      debugPrint('A link could not be opened.');
    }
  }

  TranscriptActions get _transcriptActions => TranscriptActions(
    now: widget.now,
    onReviewDiff: (edit) => _showDiff(edit.diff),
    onOpenFile: (edit) => _openFromChat(edit.diff.path),
    openEveryEdit: true,
    onLinkTap: _openLink,
    onPathTap: _openPathFromChat,
    finishedActivityOpen: widget.finishedTurnsOpen,
    awaiting: (_) => Align(
      alignment: Alignment.centerLeft,
      child: Cat(
        setting: widget.mascot,
        pose: MascotPose.thinking,
        size: MascotSizes.chat,
      ),
    ),
  );

  /// Waves while there is no chat yet, and is confused by a list that could not
  /// be read.
  Widget _emptyCat(BuildContext context, bool failed) => Cat(
    setting: widget.mascot,
    pose: failed ? MascotPose.confused : MascotPose.waving,
    size: MascotSizes.notice,
  );

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned.fill(
        child: widget.remoteRows != null && widget.remoteRail != null
            ? RemoteWorkbench(
                backend: widget.backend,
                rows: widget.remoteRows!,
                state: widget.remoteRail!,
                search: widget.remoteSearch,
                hostName: widget.remoteName,
                startOnList: widget.phone,
                barColor: widget.barColor,
                initialChatId: _openChatId,
                now: widget.now,
                onSettings: widget.onSettings,
                onSwitchHost: _openWorkspaceMenu,
                workspaceController: _workspace,
                filesPaneBuilder: _filesForTab,
                back: _filesBack,
                onOpenFiles:
                    widget.phone && _workspace != null && widget.files != null
                    ? _openFilesAtHome
                    : null,
                transcriptActions: _transcriptActions,
                emptyPicture: _emptyCat,
                onReviewApproval: (approval) {
                  final diff = approval.diff;
                  if (diff != null) _showDiff(diff);
                },
              )
            : AgentWorkbench(
                  key: ValueKey(_openChatId),
                  backend: widget.backend,
                  initialChatId: _openChatId,
                  railController: _rail,
                  railSearch: _search == null
                      ? null
                      : Padding(
                          padding: const EdgeInsets.only(bottom: Space.xs),
                          child: ChatSearchBox(
                            search: _search,
                            showKeyHint: true,
                          ),
                        ),
                  railSearchResults: _search == null
                      ? null
                      : (context, sessions, selectedId, select) =>
                            ListenableBuilder(
                              listenable: _search,
                              builder: (context, _) => _search.active
                                  ? ChatSearchResults(
                                      search: _search,
                                      hostName: 'this computer',
                                      pathOf: widget.localWorkspaceOf,
                                      selectedId: selectedId,
                                      now: widget.now,
                                      onSelect: (chat) =>
                                          _openResult(chat, select),
                                    )
                                  : sessions,
                            ),
                  workspaceName: widget.workspaceName,
                  initials: widget.initials,
                  workspaceController: _workspace,
                  workspaceKinds: [if (widget.files != null) filesKind],
                  workspacePaneBuilder: _workspace == null
                      ? null
                      : _filesForTab,
                  now: widget.now,
                  onSettings: widget.onSettings,
                  onSwitchWorkspace: _openWorkspaceMenu,
                  onReviewApproval: (approval) {
                    final diff = approval.diff;
                    if (diff != null) _showDiff(diff);
                  },
                  transcriptActions: _transcriptActions,
                  emptyPicture: _emptyCat,
              ),
      ),
      if (_review != null)
        Positioned.fill(
          child: Actions(
            actions: {
              CloseDiffReviewIntent: IntentAction<CloseDiffReviewIntent>(
                (_, _) => setState(() => _review = null),
              ),
            },
            child: DiffReview(diff: _review!),
          ),
        ),
    ],
  );
}

/// The rows of the host switcher: this computer, then each saved host with
/// whether it answers.
List<HostChoice> hostChoices(HostController controller, HostsController hosts) {
  final open = controller.openHostId;
  return [
    if (controller.localHost)
      HostChoice(
        id: null,
        name: 'This computer',
        state: 'Running',
        dot: true,
        selected: open == null,
      ),
    for (final h in hosts.hosts)
      HostChoice(
        id: h.id,
        name: h.label,
        state: switch (hosts.presenceOf(h.id)) {
          HostPresenceKind.online => 'Online · ${_via(h.via)}',
          HostPresenceKind.offline => 'Offline',
          HostPresenceKind.unknown => 'Not checked',
          null => 'Checking',
        },
        dot: hosts.presenceOf(h.id) == HostPresenceKind.online,
        selected: open == h.id,
      ),
  ];
}

String _via(HostVia via) =>
    via == HostVia.relay ? 'Relay' : 'Cloudflare Tunnel';
