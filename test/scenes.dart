// Scripted hosts for the v0.1 tests and goldens: a played script, with the
// capabilities of the stdio host or of everything the kit knows.

import 'dart:async';

import 'package:bb_ui/chat_model.dart';
import 'package:bb_ui/chat_fake.dart';
import 'package:bubblepaw_desktop/src/config.dart';
import 'package:bubblepaw_desktop/src/files/host_files.dart';
import 'package:bubblepaw_desktop/src/core/host_settings.dart';
import 'package:bubblepaw_desktop/src/core/workspace_trust.dart';
import 'package:bubblepaw_desktop/src/remote/host_links.dart';
import 'package:bubblepaw_desktop/src/remote/remote_access.dart';
import 'package:bubblepaw_desktop/src/host_controller.dart';
import 'package:bubblepaw_desktop/src/preferences.dart';
import 'package:bubblepaw_desktop/src/scripted.dart';

import 'fakes.dart';
import 'support.dart';

/// What the BubblePaw stdio host offered before v0.3.0 (the context scenes add
/// the context capability themselves): no context, children,
/// jobs, fork or archive.
final stdioCapabilities = KitCapabilities([
  KitCapability.send,
  KitCapability.cancel,
  KitCapability.createChat,
  KitCapability.approve,
  KitCapability.steer,
  KitCapability.questions,
  KitCapability.plan,
  KitCapability.rewind,
  KitCapability.rename,
  KitCapability.resume,
  KitCapability.usage,
]);

/// A chat whose run has finished, so it can be rewound.
ChatScript finishedScript() => ChatScript(
  chatId: 'done-chat',
  title: 'Rename the quota label',
  steps: [
    const ScriptStep(Duration.zero, {
      'kind': 'message.user',
      'itemId': 'u1',
      'text': 'Rename the quota label to Weekly usage.',
    }),
    const ScriptStep(Duration.zero, {
      'kind': 'run.started',
      'runId': 'run-done-1',
    }),
    const ScriptStep(Duration(seconds: 1), {
      'kind': 'message.assistant',
      'itemId': 'a1',
      'markdown': 'Renamed it in the quota bar.',
      'runId': 'run-done-1',
    }),
    const ScriptStep(Duration.zero, {
      'kind': 'run.finished',
      'runId': 'run-done-1',
      'outcome': 'completed',
    }),
  ],
);

/// A finished chat whose turn has one tool call with arguments and output, for
/// the steps of a finished turn.
ChatScript toolTurnScript() => ChatScript(
  chatId: 'tool-chat',
  title: 'Find the quota label',
  steps: [
    const ScriptStep(Duration.zero, {
      'kind': 'message.user',
      'itemId': 'u1',
      'text': 'Where is the quota label set?',
    }),
    const ScriptStep(Duration.zero, {
      'kind': 'run.started',
      'runId': 'run-tool-1',
    }),
    const ScriptStep(Duration.zero, {
      'kind': 'tool.started',
      'callId': 'c1',
      'name': 'read',
      'toolKind': 'read',
      'target': 'web/src/quota-bar.tsx',
      'arguments': '{"path":"web/src/quota-bar.tsx","limit":40}',
      'runId': 'run-tool-1',
    }),
    const ScriptStep(Duration.zero, {
      'kind': 'tool.finished',
      'callId': 'c1',
      'meta': '40 lines',
    }),
    const ScriptStep(Duration(seconds: 1), {
      'kind': 'message.assistant',
      'itemId': 'a1',
      'markdown': 'It is set in the quota bar.',
      'runId': 'run-tool-1',
    }),
    const ScriptStep(Duration.zero, {
      'kind': 'run.finished',
      'runId': 'run-tool-1',
      'outcome': 'completed',
    }),
  ],
);

/// A chat with a plan in progress, for the checklist.
ChatScript planScript() => ChatScript(
  chatId: 'plan-chat',
  title: 'Keep the quota figure on reconnect',
  steps: [
    const ScriptStep(Duration.zero, {
      'kind': 'message.user',
      'itemId': 'u1',
      'text': 'Keep the last quota figure on screen while the app reconnects.',
    }),
    const ScriptStep(Duration.zero, {
      'kind': 'run.started',
      'runId': 'run-plan-1',
    }),
    const ScriptStep(Duration(seconds: 1), {
      'kind': 'plan.updated',
      'items': [
        {'id': 'p1', 'text': 'Find where the figure resets', 'state': 'done'},
        {'id': 'p2', 'text': 'Keep the last figure', 'state': 'now'},
        {'id': 'p3', 'text': 'Mark it stale', 'state': 'todo'},
        {'id': 'p4', 'text': 'Run the usage tests', 'state': 'todo'},
      ],
    }),
  ],
);

/// A host controller whose backend is the played [scripts].
class Played {
  Played({
    this.scripts,
    this.capabilities,
    this.connectionLost,
    this.createdChats,
    this.providers,
    this.models = const [],
    this.chatPageSize,
    this.version,
    this.attached = false,
    this.settings,
    this.trust,
    this.remote,
    this.hostLinks,
    this.files,
  });

  final List<ChatScript>? scripts;
  final KitCapabilities? capabilities;
  final ProviderSetup? providers;
  final List<KitChoice> models;
  final int? chatPageSize;

  /// The Core version the started host reports; null for none.
  final String? version;
  final bool attached;

  /// The host's settings; null for none.
  final HostSettings? settings;

  /// The host's workspace trust; null for none.
  final WorkspaceTrustHost? trust;

  /// The sharing side of the host; null for none.
  final RemoteAccessFactory? remote;

  /// The hosts this device can open; null for none.
  final HostLinks? hostLinks;
  final HostFiles? files;
  Future<Object>? connectionLost;

  /// Chats the host creates by itself, as BubblePawBackend does for a rewind.
  final Stream<ChatSummary>? createdChats;
  late final ScriptedBackend backend;
  final configs = <AppConfig>[];

  Future<StartedBackend> start(AppConfig config) async {
    configs.add(config);
    backend = await playedScript(
      scripts: scripts,
      capabilities: capabilities,
      providers: providers,
      models: models,
      chatPageSize: chatPageSize,
    );
    return StartedBackend(
      backend,
      () async {},
      now: backend.clock.now(),
      connectionLost: connectionLost,
      createdChats: createdChats,
      version: version,
      attached: attached,
      settings: settings,
      trust: trust,
      remote: remote,
      files: files,
    );
  }

  HostController controller({
    AppConfig config = sampleConfig,
    AppPrefs prefs = const AppPrefs(),
    RemoteStarter? remoteStarter,
    bool localHost = true,
    RemoteAccess Function(String)? phoneAccess,
  }) => HostController(
    store: MemoryConfigStore(config, prefs),
    starter: start,
    linksFactory: hostLinks == null ? null : (_) => hostLinks!,
    remoteStarter: remoteStarter,
    localHost: localHost,
    phoneAccess: phoneAccess,
  );
}

/// What the stdio host offers for child agents: their questions can be
/// answered from the parent, and a running child can be cancelled (Core
/// v0.3.1). The host reports no jobs.
final crewCapabilities = KitCapabilities([
  ...KitCapability.values.where(
    (c) =>
        stdioCapabilities.has(c) ||
        c == KitCapability.answerChildQuestion ||
        c == KitCapability.children,
  ),
]);

/// Core v0.3.1 host controls: the providers list, the default model and the
/// composer's pick.
final hostControlCapabilities = KitCapabilities([
  ...stdioCapabilities.values,
  KitCapability.providers,
  KitCapability.defaultModel,
  KitCapability.models,
]);

/// Two providers, one with a key the host did not find.
final sampleProviders = ProviderSetup(
  main: 'demo/scripted',
  activeMain: 'demo/scripted',
  providers: [
    ProviderInfo(
      name: 'demo',
      kind: 'scripted',
      models: const [
        ProviderModel(id: 'scripted'),
        ProviderModel(id: 'scripted-fast'),
      ],
    ),
    ProviderInfo(
      name: 'openrouter',
      kind: 'openai-compatible',
      baseUrl: 'https://openrouter.ai/api/v1',
      keyEnv: 'OPENROUTER_API_KEY',
      models: const [ProviderModel(id: 'deepseek-v4.1-flash')],
    ),
  ],
);

/// Providers that take a key: one with a stored key, one whose key comes from
/// the environment, one with none, and a scripted one that needs none. The
/// matching host settings are [keyedHostSettings].
final sampleKeyProviders = ProviderSetup(
  main: 'demo/scripted',
  activeMain: 'demo/scripted',
  providers: [
    ProviderInfo(
      name: 'demo',
      kind: 'scripted',
      models: const [ProviderModel(id: 'scripted')],
    ),
    ProviderInfo(
      name: 'deepseek',
      kind: 'chat-completions',
      baseUrl: 'https://api.deepseek.com/v1',
      keyEnv: 'DEEPSEEK_API_KEY',
      keyPresent: true,
      models: const [ProviderModel(id: 'deepseek-v4.1-flash')],
    ),
    ProviderInfo(
      name: 'anthropic',
      kind: 'anthropic-messages',
      baseUrl: 'https://api.anthropic.com',
      keyEnv: 'ANTHROPIC_API_KEY',
      keyPresent: true,
      models: const [ProviderModel(id: 'claude-sonnet-5.5')],
    ),
    ProviderInfo(
      name: 'openrouter',
      kind: 'chat-completions',
      baseUrl: 'https://openrouter.ai/api/v1',
      keyEnv: 'OPENROUTER_API_KEY',
      models: const [ProviderModel(id: 'qwen3-coder')],
    ),
  ],
);

/// A fake key value that cannot be mistaken for a real one, and that no
/// screen, report or error may ever show.
const markerKey = 'MARKER-NOT-A-KEY';

/// Host settings for [sampleKeyProviders]: `deepseek` has a stored key,
/// `anthropic` finds its key in the host's environment, `openrouter` has none.
FakeHostSettings keyedHostSettings() => FakeHostSettings(
  values: {'model.main': 'demo/scripted'},
  environmentKeys: {'anthropic'},
)..storedKeys['deepseek'] = '$markerKey-STORED';

/// Providers of kinds that accept `via` (a chat-completions gateway and an
/// anthropic-messages one) and one that does not (scripted).
final sampleViaProviders = ProviderSetup(
  main: 'demo/scripted',
  activeMain: 'demo/scripted',
  providers: [
    ProviderInfo(
      name: 'demo',
      kind: 'scripted',
      models: const [ProviderModel(id: 'scripted')],
    ),
    ProviderInfo(
      name: 'gateway',
      kind: 'chat-completions',
      baseUrl: 'https://gateway.example.com/v1',
      models: const [ProviderModel(id: 'deepseek-v4.1-flash')],
    ),
    ProviderInfo(
      name: 'sidecar',
      kind: 'anthropic-messages',
      baseUrl: 'https://sidecar.example.com',
      models: const [ProviderModel(id: 'sonnet')],
    ),
  ],
);

/// The composer's choices for [sampleProviders].
const sampleModels = [
  KitChoice(id: 'demo/scripted', label: 'demo/scripted', detail: 'scripted'),
  KitChoice(
    id: 'demo/scripted-fast',
    label: 'demo/scripted-fast',
    detail: 'scripted',
  ),
];

/// A parent run with two child agents: one still running that has asked a
/// question, and one that has finished.
ChatScript crewScript() => ChatScript(
  chatId: 'crew-chat',
  title: 'Check the retry paths',
  steps: [
    const ScriptStep(Duration.zero, {
      'kind': 'message.user',
      'itemId': 'u1',
      'text': 'Check how the client retries and report back.',
    }),
    const ScriptStep(Duration.zero, {
      'kind': 'run.started',
      'runId': 'run-crew-1',
    }),
    const ScriptStep(Duration(seconds: 1), {
      'kind': 'child.spawned',
      'childId': 'child-run',
      'task': 'Read the reconnect code',
      'callId': 'k1',
      'runId': 'run-crew-1',
    }),
    const ScriptStep(Duration.zero, {
      'kind': 'child.spawned',
      'childId': 'child-done',
      'task': 'List the retry settings',
      'callId': 'k2',
      'runId': 'run-crew-1',
    }),
    const ScriptStep(Duration(seconds: 2), {
      'kind': 'child.finished',
      'childId': 'child-done',
      'state': 'done',
      'result': 'Three settings: attempts, delay and a cap.',
    }),
    const ScriptStep(Duration(seconds: 2), {
      'kind': 'child.question.asked',
      'question': {
        'id': 'cq-retry',
        'childId': 'child-run',
        'text': 'Should I include the web client?',
        'options': ['Yes', 'No'],
      },
    }),
  ],
);
