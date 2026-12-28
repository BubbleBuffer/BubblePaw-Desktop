// The workbench of a saved host: the kit's chat pane beside the app's own
// rail (project groups). AgentWorkbench builds its rail inside and takes no
// replacement, so this composes the same public pieces: RailLayout, the chat
// pane and the backend's list. The workspace column holds Context (when the
// host has it) and the app's Files panes, as on this computer, and is left
// out on the phone. The crew shows as the strip under the header.

import 'dart:async';
import 'dart:math' as math;

import 'package:bb_ui/chat.dart';
import 'package:bb_ui/bb_ui.dart';
import 'package:flutter/services.dart'
    show HardwareKeyboard, KeyDownEvent, KeyEvent, LogicalKeyboardKey;
import 'package:flutter/widgets.dart';

import '../app_tokens.dart';
import '../files/files_back.dart';
import '../files/files_kind.dart';
import '../screens/host_open_notice.dart';
import '../screens/screen_intents.dart';
import '../search/chat_search.dart';
import 'project_groups.dart';
import 'remote_chats.dart';
import 'remote_intents.dart';
import 'remote_rail.dart';

class RemoteWorkbench extends StatefulWidget {
  const RemoteWorkbench({
    super.key,
    required this.backend,
    required this.rows,
    required this.state,
    required this.hostName,
    this.search,
    this.initialChatId,
    this.startOnList = false,
    this.now,
    this.onSettings,
    this.onSwitchHost,
    this.transcriptActions = const TranscriptActions(),
    this.emptyPicture,
    this.onReviewApproval,
    this.workspaceController,
    this.filesPaneBuilder,
    this.back,
    this.onOpenFiles,
    this.barColor,
  });

  /// The phone's status and gesture bars take this colour: the surface the
  /// screen has under them (the list, or the chat).
  final ValueNotifier<Color?>? barColor;

  final AgentBackend backend;

  /// The host's rows, for each chat's project path.
  final RemoteChatRows rows;

  /// Which project groups are open.
  final ProjectRailState state;
  final String hostName;

  /// Asks the host for chats by title; null when the host cannot, and the
  /// rail has no search box.
  final ChatSearcher? search;

  /// The chat to open; follows changes (a rewind makes a new chat).
  final String? initialChatId;

  /// At compact width the chat list is shown first and a chat opens over it
  /// (the phone's home); otherwise the first chat is open at the start.
  final bool startOnList;
  final DateTime? now;
  final VoidCallback? onSettings;
  final VoidCallback? onSwitchHost;
  final TranscriptActions transcriptActions;

  /// Above the words of an empty chat list, or of one that could not be read
  /// (`failed`), as `AgentWorkbench.emptyPicture`.
  final Widget Function(BuildContext context, bool failed)? emptyPicture;
  final ValueChanged<Approval>? onReviewApproval;

  /// The layout of the workspace beside the chat; null for none (the phone).
  final WorkspaceController? workspaceController;

  /// What a Files pane shows; supplied by the app's workbench.
  final WorkspacePaneBuilder? filesPaneBuilder;

  /// Answers system Back inside an open file before the workspace closes.
  final FilesBack? back;

  /// Opens Files from the chat list; null on a layout without the row.
  final VoidCallback? onOpenFiles;

  @override
  State<RemoteWorkbench> createState() => RemoteWorkbenchState();
}

class RemoteWorkbenchState extends State<RemoteWorkbench> {
  final RailController _rail = RailController();
  final GlobalKey _sheetKey = GlobalKey(debugLabel: 'remote sheet');
  List<ChatSummary> _chats = const [];
  String? _nextCursor;
  bool _extended = false;
  bool _loadingMore = false;
  bool _loadMoreFailed = false;
  bool _listed = false;
  String? _listError;
  String? _newChatError;
  bool _pickerOpen = false;

  /// The project the next New chat starts in (a path on the host); null is
  /// the host's default. The plus of a project and the picker both set it.
  String? _pickedPath;
  String? _selected;
  int _listing = 0;
  final Map<String, ChatStatus> _seen = {};
  late final ChatSearchController? _search = widget.search == null
      ? null
      : ChatSearchController(searcher: widget.search!);
  final ContextPaneController _context = ContextPaneController();
  final GlobalKey _workspaceKey = GlobalKey(debugLabel: 'remote workspace');
  ContextView? _contextView;

  // Whether the user wants the workspace, and where chat and workspace do not
  // fit next to each other, whether it is in front of the chat; as the kit's
  // workbench does.
  bool _workspaceShown = false;
  bool _workspaceInFront = false;
  bool _oneAtATime = false;
  bool _restoreRail = false;
  final _workspaceFocus = FocusNode(
    debugLabel: 'remote workspace',
    canRequestFocus: false,
    skipTraversal: true,
  );

  // The size class of the whole layout, for showing the rail from the keys.
  SizeClass _whole = SizeClass.expanded;

  bool get _hasWorkspace => widget.workspaceController != null;

  bool get _canContext =>
      widget.backend.capabilities.has(KitCapability.context);

  @override
  void initState() {
    super.initState();
    _selected = widget.initialChatId;
    if (widget.startOnList && widget.initialChatId == null) _rail.open = true;
    _rail.addListener(_syncBars);
    widget.back?.addListener(_onBackChanged);
    // Not a focus shortcut: Ctrl+K works from the chat as well.
    if (_search != null && !widget.startOnList) {
      HardwareKeyboard.instance.addHandler(_onKey);
    }
    _attachWorkspaceController(widget.workspaceController);
    unawaited(_refresh());
  }

  /// Ctrl+K (Cmd+K) puts the cursor in the search box, showing the rail
  /// first when it is hidden.
  bool _onKey(KeyEvent event) {
    final search = _search;
    if (search == null ||
        event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.keyK ||
        !(HardwareKeyboard.instance.isControlPressed ||
            HardwareKeyboard.instance.isMetaPressed)) {
      return false;
    }
    _rail.show(_whole);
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

  @override
  void didUpdateWidget(RemoteWorkbench oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.back, widget.back)) {
      oldWidget.back?.removeListener(_onBackChanged);
      widget.back?.addListener(_onBackChanged);
    }
    if (!identical(oldWidget.workspaceController, widget.workspaceController)) {
      oldWidget.workspaceController?.removeListener(_workspaceRequested);
      _attachWorkspaceController(widget.workspaceController);
    }
    if (oldWidget.initialChatId != widget.initialChatId &&
        widget.initialChatId != null) {
      _selected = widget.initialChatId;
      unawaited(_refresh());
    }
  }

  void _syncBars() {
    final bars = widget.barColor;
    if (bars == null || !mounted) return;
    final t = context.bb;
    bars.value = !_whole.isCompact
        ? t.canvas
        : _rail.open
        ? t.rail
        : t.surface;
  }

  void _onBackChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _rail.removeListener(_syncBars);
    widget.back?.removeListener(_onBackChanged);
    widget.workspaceController?.removeListener(_workspaceRequested);
    HardwareKeyboard.instance.removeHandler(_onKey);
    _search?.dispose();
    _workspaceFocus.dispose();
    _rail.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    final ticket = ++_listing;
    try {
      final page = await widget.backend.listChats();
      if (!mounted || ticket != _listing) return;
      setState(() {
        if (_extended) {
          final first = {for (final c in page.chats) c.id};
          _chats = [
            ...page.chats,
            for (final c in _chats)
              if (!first.contains(c.id)) c,
          ];
        } else {
          _chats = page.chats;
          _nextCursor = page.nextCursor;
        }
        _listed = true;
        _listError = null;
        _selected ??= page.chats.isEmpty ? null : page.chats.first.id;
      });
    } catch (error) {
      if (!mounted || ticket != _listing) return;
      setState(() {
        _listed = true;
        _listError = error is KitError
            ? error.message
            : 'The chat list could not be loaded.';
      });
    }
  }

  Future<void> _loadMore() async {
    final cursor = _nextCursor;
    if (cursor == null || _loadingMore) return;
    setState(() {
      _loadingMore = true;
      _loadMoreFailed = false;
    });
    try {
      final page = await widget.backend.listChats(cursor: cursor);
      if (!mounted) return;
      setState(() {
        final known = {for (final c in _chats) c.id};
        _chats = [
          ..._chats,
          for (final c in page.chats)
            if (!known.contains(c.id)) c,
        ];
        _nextCursor = page.nextCursor;
        _extended = true;
        _loadingMore = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadingMore = false;
        _loadMoreFailed = true;
      });
    }
  }

  void _select(String id) {
    // On the phone a tapped chat opens full screen, over the list.
    if (widget.startOnList) _rail.open = false;
    if (id == _selected) return;
    setState(() {
      _selected = id;
      _contextView = null;
    });
  }

  void _onSnapshot(ChatSnapshot snap) {
    if (snap.chatId == _selected && snap.context != _contextView) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && snap.chatId == _selected) {
          setState(() => _contextView = snap.context);
        }
      });
    }
    final before = _seen[snap.chatId];
    final now = ChatSummary.of(snap);
    _seen[snap.chatId] = now.status;
    final row = _chats.where((c) => c.id == snap.chatId).firstOrNull;
    if (row == null || row.title != now.title || before != now.status) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_refresh());
      });
    }
  }

  /// The header's context meter: add the Context pane when the chat has none,
  /// show the workspace and bring the pane to the Now tab.
  void _openContext() {
    final controller = widget.workspaceController;
    if (!_hasWorkspace || !_canContext || controller == null) return;
    final existing = controller.layout.tabs
        .where((t) => t.kind == WorkspaceKind.context.id)
        .firstOrNull;
    if (existing == null) {
      controller.addPane(WorkspaceKind.context.id);
    } else {
      controller.activate(existing.id);
    }
    _showWorkspace(true);
    WidgetsBinding.instance.addPostFrameCallback((_) => _context.showNow());
  }

  bool get _workspaceVisible =>
      _hasWorkspace && _workspaceShown && (!_oneAtATime || _workspaceInFront);

  void _toggleWorkspace() => _showWorkspace(!_workspaceVisible);

  void _attachWorkspaceController(WorkspaceController? controller) {
    controller?.addListener(_workspaceRequested);
    _takeWorkspaceRequest();
  }

  void _workspaceRequested() {
    if (!_hasWorkspace) return;
    final shown = widget.workspaceController?.takeShownRequest();
    if (shown != null) _showWorkspace(shown);
  }

  void _takeWorkspaceRequest() {
    if (!_hasWorkspace) return;
    final shown = widget.workspaceController?.takeShownRequest();
    if (shown == null) return;
    _workspaceShown = shown;
    _workspaceInFront = shown;
  }

  void _showWorkspace(bool shown) {
    if (shown && !_workspaceVisible) {
      _restoreRail = widget.startOnList && _rail.open;
      if (_restoreRail) _rail.open = false;
    } else if (!shown && _restoreRail) {
      _restoreRail = false;
      _rail.open = true;
    }
    setState(() {
      _workspaceShown = shown;
      _workspaceInFront = shown;
    });
  }

  /// When the room runs out the chat stays, and the workspace only with the
  /// focus in it.
  void _fit({required bool oneAtATime}) {
    if (oneAtATime == _oneAtATime) return;
    _oneAtATime = oneAtATime;
    _workspaceInFront = oneAtATime && _workspaceFocus.hasFocus;
  }

  Widget _paneBuilder(BuildContext context, WorkspaceTab tab) {
    if (tab.kind == filesKind.id) {
      return widget.filesPaneBuilder?.call(context, tab) ??
          const SizedBox.shrink();
    }
    final chat = _selected;
    if (tab.kind != WorkspaceKind.context.id || chat == null) {
      return const SizedBox.shrink();
    }
    return AgentContextPane(
      backend: widget.backend,
      chatId: chat,
      view: _contextView,
      controller: _context,
      now: widget.now,
    );
  }

  /// Starts a chat in [path] on the host, or in the host's own workspace
  /// without one. A host that refuses the project says so; the chat is not
  /// started anywhere else.
  Future<void> _startChat(String? path) async {
    setState(() {
      _pickerOpen = false;
      _newChatError = null;
    });
    try {
      final chat = await widget.backend.createChat(workspace: path);
      if (!mounted) return;
      if (widget.startOnList) _rail.open = false;
      setState(() => _selected = chat.id);
      unawaited(_refresh());
    } on KitError catch (error) {
      if (!mounted) return;
      setState(() => _newChatError = error.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _newChatError = 'The chat could not be started.');
    }
  }

  /// The plus of a project: the next New chat follows it too.
  Future<void> _newChatIn(ProjectGroup project) {
    final path = project.key.isEmpty ? null : project.key;
    setState(() => _pickedPath = path);
    return _startChat(path);
  }

  /// The host's known projects, from the loaded rows, by name.
  List<PickableProject> _projects(List<ProjectGroup> groups) {
    final list = [
      for (final group in groups)
        if (group.key.isNotEmpty) (path: group.key, name: group.name),
    ];
    list.sort((a, b) {
      final byName = a.name.toLowerCase().compareTo(b.name.toLowerCase());
      return byName != 0 ? byName : a.path.compareTo(b.path);
    });
    return list;
  }

  String _projectOf(ChatSummary chat) => chat.workspace ?? noProjectName;

  @override
  Widget build(BuildContext context) {
    final t = context.bb;
    final clock = widget.now ?? DateTime.now();
    final error = _newChatError;
    if (widget.barColor != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _syncBars());
    }
    final body = ColoredBox(
      color: t.canvas,
      child: Stack(
        children: [
          Positioned.fill(
            child: RailLayout(
              controller: _rail,
              // Chat and workspace before the list.
              childMinWidth: _hasWorkspace && _workspaceShown
                  ? SizeClass.mediumWidth
                  : 0,
              rail: ListenableBuilder(
                listenable: widget.state,
                builder: (context, _) {
                  final groups = groupByProject(
                    _chats,
                    widget.rows.workspaceOf,
                  );
                  final projects = _projects(groups);
                  // A project that is no longer listed is not the pick.
                  final picked = projects.any((p) => p.path == _pickedPath)
                      ? _pickedPath
                      : null;
                  return RemoteRail(
                    hostName: widget.hostName,
                    groups: groups,
                    needsYou: chatsNeedingYou(_chats),
                    projectOf: _projectOf,
                    waitingOf: widget.rows.waitingOf,
                    state: widget.state,
                    search: _search,
                    pathOf: widget.rows.workspaceOf,
                    showKeyHint: !widget.startOnList,
                    selectedId: _selected,
                    now: clock,
                    onSelect: (chat) => _select(chat.id),
                    onNewChat: () => unawaited(_startChat(picked)),
                    onNewChatIn: (group) => unawaited(_newChatIn(group)),
                    projects: projects,
                    pickedPath: picked,
                    pickerOpen: _pickerOpen,
                    onTogglePicker: () =>
                        setState(() => _pickerOpen = !_pickerOpen),
                    onPick: (path) => setState(() {
                      _pickedPath = path;
                      _pickerOpen = false;
                    }),
                    onSwitchHost: widget.onSwitchHost,
                    onSettings: widget.onSettings,
                    hasMore: _nextCursor != null,
                    loadingMore: _loadingMore,
                    loadMoreFailed: _loadMoreFailed,
                    onLoadMore: _loadMore,
                    onOpenFiles: widget.onOpenFiles,
                  );
                },
              ),
              child: Builder(
                builder: (context) {
                  final whole =
                      RailScope.maybeOf(context)?.sizeClass ??
                      SizeClass.expanded;
                  _whole = whole;
                  _fit(oneAtATime: whole.isCompact);
                  if (!_hasWorkspace) return _sheet(context, t, whole);
                  return AdaptiveLayout(
                    builder: (context, area) => LayoutBuilder(
                      builder: (context, box) =>
                          _area(context, t, whole, area, box.maxWidth),
                    ),
                  );
                },
              ),
            ),
          ),
          if (error != null)
            Positioned(
              right: Space.lg,
              bottom: Space.lg,
              child: KeyedSubtree(
                key: const ValueKey('new-chat-error'),
                child: Actions(
                  actions: {
                    DismissHostOpenNoticeIntent:
                        IntentAction<DismissHostOpenNoticeIntent>(
                          (_, _) => setState(() => _newChatError = null),
                        ),
                  },
                  child: HostOpenNotice(message: error),
                ),
              ),
            ),
        ],
      ),
    );
    final back = widget.back;
    if (back == null) return body;
    final workspaceOpen = _hasWorkspace && _workspaceVisible;
    return PopScope(
      canPop: !back.canCloseFile && !workspaceOpen,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (back.closeFile()) return;
        if (workspaceOpen) _showWorkspace(false);
      },
      child: body,
    );
  }

  /// The chat with the workspace beside it, laid out as the kit's workbench
  /// does on this computer.
  Widget _area(
    BuildContext context,
    BbTheme t,
    SizeClass whole,
    SizeClass area,
    double width,
  ) {
    final sheet = _sheet(context, t, whole);
    final shown = _workspaceVisible;
    final workspace = KeyedSubtree(
      key: _workspaceKey,
      child: Focus(
        focusNode: _workspaceFocus,
        includeSemantics: false,
        child: AgentWorkspace(
          controller: widget.workspaceController!,
          kinds: [
            if (widget.filesPaneBuilder != null) filesKind,
            if (_canContext) WorkspaceKind.context,
          ],
          paneBuilder: _paneBuilder,
          open: shown,
          onClose: _toggleWorkspace,
          sizeClass: area,
        ),
      ),
    );
    if (_oneAtATime) {
      return Stack(
        fit: StackFit.expand,
        children: [
          sheet,
          Positioned.fill(child: workspace),
        ],
      );
    }
    if (!shown) return sheet;
    final padded = Padding(
      padding: const EdgeInsets.fromLTRB(0, Space.md, Space.md, Space.md),
      child: workspace,
    );
    if (area.isMedium) {
      const split = WorkbenchSizes.workspaceMedium;
      final w = math.min(split.max, math.max(split.min, width * split.share));
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: sheet),
          SizedBox(width: w, child: padded),
        ],
      );
    }
    const split = WorkbenchSizes.chatExpanded;
    final w = math.min(split.max, math.max(split.min, width * split.share));
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(width: w, child: sheet),
        Expanded(child: padded),
      ],
    );
  }

  Widget _sheet(BuildContext context, BbTheme t, SizeClass whole) {
    final selected = _selected;
    final Widget content = selected == null
        ? _empty(t)
        : AgentChatPane(
            backend: widget.backend,
            chatId: selected,
            now: widget.now,
            onSnapshot: _onSnapshot,
            onOpenChat: (id) {
              _select(id);
              unawaited(_refresh());
            },
            onChatsChanged: () => unawaited(_refresh()),
            transcriptActions: widget.transcriptActions,
            onReviewApproval: widget.onReviewApproval,
            workspaceShown: _workspaceVisible,
            onToggleWorkspace: _hasWorkspace ? _toggleWorkspace : null,
            onOpenContext: _hasWorkspace && _canContext ? _openContext : null,
          );
    // The chat itself, so it keeps its state when the sheet around it goes.
    final kept = KeyedSubtree(key: _sheetKey, child: content);
    if (whole.isCompact) return ColoredBox(color: t.surface, child: kept);
    final radius = context.shape.panel.copyWith(
      bottomLeft: Radius.zero,
      bottomRight: Radius.zero,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.md, Space.md, Space.md, 0),
      child: DecoratedBox(
        decoration: BlockDecoration(
          color: t.surface,
          borderRadius: radius,
          boxShadow: t.colors.shadowStack,
        ),
        child: BlockClip(borderRadius: radius, child: kept),
      ),
    );
  }

  Widget _empty(BbTheme t) {
    if (!_listed) {
      return Center(
        child: Text(
          'Loading…',
          style: ts(t.typeScale.ui, t.faint, weight: Weight.regular),
        ),
      );
    }
    return Center(
      child: Actions(
        actions: {
          RetryChatListIntent: IntentAction<RetryChatListIntent>(
            (_, _) => unawaited(_refresh()),
          ),
        },
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.emptyPicture case final picture?) ...[
              Flexible(child: picture(context, _listError != null)),
              const Gap(Space.lg),
            ],
            Text(
              _listError ?? 'No chats yet',
              style: ts(t.typeScale.ui, t.muted, weight: Weight.regular),
            ),
            if (_listError != null) ...[
              const Gap(Space.md),
              const Button.secondary(
                label: 'Retry',
                expand: true,
                intent: RetryChatListIntent(),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
