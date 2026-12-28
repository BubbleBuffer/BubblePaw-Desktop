// A saved host that lists chats in several projects, for the rail tests and
// goldens: a backend that only lists, rows as Core's session.list gives them,
// and a controller that opens it.

import 'dart:async';

import 'package:bb_ui/chat_model.dart';
import 'package:bb_ui/chat_fake.dart'
    show quotaContextDetails, quotaContextView;
import 'package:bubblepaw_desktop/src/core/host_settings.dart';
import 'package:bubblepaw_desktop/src/host_controller.dart';
import 'package:bubblepaw_desktop/src/remote/host_links.dart';
import 'package:bubblepaw_desktop/src/remote/remote_chats.dart';

import 'fake_remote.dart';
import 'files_fakes.dart';
import 'scenes.dart';

/// Lists [chats], opens them empty and records the chats it was asked to
/// create. Its events never end, as a connected host's do not.
class ListedBackend implements AgentBackend {
  ListedBackend(this.chats, {this.context = false});

  final List<ChatSummary> chats;

  /// Whether the host reports the context view and answers `loadContext`,
  /// with the quota scenario's data (48.6k of 128k tokens).
  final bool context;

  /// What every opened chat holds.
  List<TranscriptItem> items = const [];
  List<Approval> approvals = const [];

  /// The `workspace` each createChat call carried.
  final created = <String?>[];

  @override
  KitCapabilities get capabilities => KitCapabilities([
    KitCapability.send,
    KitCapability.cancel,
    KitCapability.createChat,
    KitCapability.approve,
    if (context) KitCapability.context,
  ]);

  @override
  Future<ChatPage> listChats({String? cursor, String? query}) async =>
      ChatPage(chats: chats);

  @override
  Future<ChatSnapshot> loadChat(String chatId) async => ChatSnapshot(
    chatId: chatId,
    title: chats.where((c) => c.id == chatId).firstOrNull?.title ?? 'New chat',
    workspace: const WorkspaceInfo(name: '', path: ''),
    usage: context
        ? const Usage(contextTokens: 48640, contextLimit: 128000)
        : null,
    context: context ? quotaContextView() : null,
    items: items,
    approvals: approvals,
  );

  @override
  Future<ContextDetails> loadContext(String chatId) async =>
      quotaContextDetails();

  final _events = StreamController<KitEvent>.broadcast();

  void push(KitEvent event) => _events.add(event);

  @override
  Stream<KitEvent> events(String chatId, {required int after}) =>
      _events.stream;

  @override
  Future<ChatSummary> createChat({String? title, String? workspace}) async {
    created.add(workspace);
    return ChatSummary(id: 'new-${created.length}', title: title ?? 'New chat');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

/// The host's clock for every age.
final remoteClock = DateTime(2026, 10, 29, 9, 14);

const gardenApi = '/home/maya/garden-api';
const agentKit = '/home/maya/agent-kit';
const scratch = '/home/maya/scratch';
const notes = '/home/maya/notes';

ChatSummary _chat(String id, String title, Duration ago) =>
    ChatSummary(id: id, title: title, updatedAt: remoteClock.subtract(ago));

/// The mockup's four projects, newest chat first, as the host lists them.
final sampleRemoteChats = [
  _chat('c1', 'Quota bar flickers on reconnect', const Duration(minutes: 1)),
  _chat('c2', 'Review the pairing copy', const Duration(minutes: 5)),
  _chat(
    'c4',
    'Which provider should the kit default to?',
    const Duration(minutes: 12),
  ),
  _chat('c5', 'Run the golden tests', const Duration(minutes: 20)),
  _chat('c3', 'Plan the settings page', const Duration(hours: 2)),
  _chat('c6', 'Rename the vault tags', const Duration(hours: 22)),
  _chat('c7', 'Draft the release notes', const Duration(days: 3)),
];

/// `session.list` rows for [sampleRemoteChats]: one chat waits for an
/// approval, one for an answer, two run. [waitingFor] false leaves out
/// `waiting_for`, as a host before Core 0.10.2 does.
List<Map<String, Object?>> sampleRemoteRows({bool waitingFor = true}) => [
  {
    'id': 'c1',
    'workspace': gardenApi,
    'needs_you': true,
    'running': false,
    if (waitingFor) 'waiting_for': 'approval',
  },
  {'id': 'c2', 'workspace': gardenApi, 'needs_you': false, 'running': true},
  {'id': 'c3', 'workspace': gardenApi, 'needs_you': false, 'running': false},
  {
    'id': 'c4',
    'workspace': agentKit,
    'needs_you': true,
    'running': false,
    if (waitingFor) 'waiting_for': 'question',
  },
  {'id': 'c5', 'workspace': agentKit, 'needs_you': false, 'running': true},
  {'id': 'c6', 'workspace': scratch, 'needs_you': false, 'running': false},
  {'id': 'c7', 'workspace': notes, 'needs_you': false, 'running': false},
];

/// A `session.list` row as Core 0.13 answers a title search: the chat's
/// title, its project and when it changed.
Map<String, Object?> searchRow(
  String id,
  String title,
  String workspace, {
  Duration ago = const Duration(hours: 1),
  bool needsYou = false,
  bool running = false,
}) => {
  'id': id,
  'title': title,
  'workspace': workspace,
  'updated_at': remoteClock.subtract(ago).toUtc().toIso8601String(),
  'needs_you': needsYou,
  'running': running,
};

/// The host's own answer to a title search: [sampleRemoteChats] whose title
/// contains `query`, case-insensitively, as a page.
Map<String, Object?> sampleSearchAnswer(Map<String, Object?> params) {
  final needle = (params['query']! as String).toLowerCase();
  final byId = {for (final row in sampleRemoteRows()) row['id']: row};
  return {
    'sessions': [
      for (final chat in sampleRemoteChats)
        if (chat.title.toLowerCase().contains(needle))
          {
            ...byId[chat.id]!,
            'title': chat.title,
            'updated_at': chat.updatedAt!.toUtc().toIso8601String(),
          },
    ],
    'next_cursor': null,
  };
}

/// One saved host that answers with [sampleRemoteChats]. [titleSearch] says
/// whether it lists `session.list.title_search` among its features.
class RemoteFixture {
  RemoteFixture({
    bool waitingFor = true,
    bool context = false,
    this.titleSearch = true,
    String profile = 'edit',
  }) : host = fakeSavedHost(lastConnected: 1700000100, profile: profile),
       backend = ListedBackend(sampleRemoteChats, context: context) {
    rows.absorb(sampleRemoteRows(waitingFor: waitingFor));
    hostFiles
      ..sessionFolder('c1', gardenApi)
      ..addFile(
        '$gardenApi/README.md',
        '# Garden API\n\nThe plants are watered.\n',
      )
      ..addFile('$gardenApi/lib/app.dart', 'void main() {}\n');
  }

  final rows = RemoteChatRows();
  final hostFiles = FakeHostFiles(home: gardenApi);
  final ListedBackend backend;
  final bool titleSearch;

  /// The params of each title search (`session.list`) the app sent.
  final searches = <Map<String, Object?>>[];

  /// Answers a title search; null answers from [sampleRemoteChats].
  Future<Object?> Function(Map<String, Object?> params)? onSearch;

  /// The params of each `session.open` the app sent with a workspace.
  final opened = <Map<String, Object?>>[];

  /// Workspaces the host refuses over the tunnel (-32003).
  final refused = <String>{};

  /// The host's answer to a raw request: opens a chat in the workspace, or
  /// refuses it.
  Future<Object?> raw(String method, Map<String, Object?> params) async {
    if (method.startsWith('files.')) {
      return hostFiles.call(method, params);
    }
    if (method == 'session.list') {
      searches.add(params);
      final answer = onSearch;
      return answer == null ? sampleSearchAnswer(params) : answer(params);
    }
    opened.add(params);
    final path = params['workspace']! as String;
    if (refused.contains(path)) {
      throw RpcRefusal(workspaceRefusedCode, 'refused', {'workspace': path});
    }
    return {
      'id': 'new-${opened.length}',
      'title': 'New chat',
      'workspace': path,
    };
  }

  final SavedHostEntry host;
  late final links = FakeHostLinks(hosts: [host]);

  /// The host as `startSavedHost` hands it over. [settings] is the host's
  /// settings, when the scene needs them.
  Future<StartedBackend> start(
    HostLinks links,
    String id, {
    HostSettings? settings,
  }) async {
    final remote = RemoteBackend(
      backend,
      rows,
      rawRequest: raw,
      titleSearch: titleSearch,
    );
    return StartedBackend(
      remote,
      () async {},
      now: remoteClock,
      attached: true,
      remoteRows: rows,
      searchChats: remote.canSearchTitles ? remote.searchChats : null,
      settings: settings,
      files: hostFiles.host,
    );
  }

  HostController controller() =>
      Played(hostLinks: links).controller(remoteStarter: start);
}
