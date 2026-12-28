// Settings: General, Models, Tools, MCP, Skills, Remote access, Feedback and About. At expanded and
// medium width a
// section list sits on the left and the page beside it; at compact width the
// list is the first screen and a section is pushed over it.

import 'package:bb_ui/chat.dart';
import 'package:bb_ui/bb_ui.dart';
import 'package:flutter/foundation.dart' show LicenseEntry;
import 'package:flutter/widgets.dart';

import '../app_tokens.dart';
import '../core/host_settings.dart';
import '../feedback/feedback_controller.dart';
import '../host_controller.dart';
import '../rust/api/hosts.dart' show HostPresenceKind;
import '../platform/releases.dart';
import '../versions.dart';
import 'about_page.dart';
import 'feedback_page.dart';
import 'general_page.dart';
import 'licences_page.dart';
import 'mcp_page.dart';
import 'mcp_servers.dart' show McpPhase, mcpPhase;
import 'models_page.dart';
import 'remote_page.dart';
import 'settings_section.dart';
import 'settings_widgets.dart';
import 'skills_page.dart';
import 'trust_page.dart';
import 'tools_page.dart';
import 'toolsets.dart' show ToolsConfig;

class SettingsShell extends StatefulWidget {
  const SettingsShell({
    super.key,
    required this.controller,
    required this.feedback,
    required this.onSendFeedback,
    this.services = const PlatformServices(),
    this.onClose,
    this.phone = false,
    this.licenceSource = LicencesPage.defaultSource,
  });

  final HostController controller;

  final PlatformServices services;

  /// The saved feedback, for the Feedback page and About.
  final FeedbackController feedback;

  /// Opens the feedback sheet.
  final VoidCallback onSendFeedback;

  /// Leave settings for the chat. Null when there is no chat to go back to.
  final VoidCallback? onClose;

  /// The phone: no host of its own, so no sharing and no Feedback page.
  final bool phone;

  final Stream<LicenseEntry> Function() licenceSource;

  @override
  State<SettingsShell> createState() => _SettingsShellState();
}

class _SettingsShellState extends State<SettingsShell> {
  // Null at compact width is the list of sections; at wider widths, General.
  late SettingsSection? _section = widget.controller.settingsSection;
  bool _licences = false;

  /// The open page moves between beside the section list and a screen of its
  /// own with everything in it.
  final GlobalKey _pageKey = GlobalKey(debugLabel: 'settings page');

  @override
  void initState() {
    super.initState();
    widget.feedback.addListener(_feedbackChanged);
    if (widget.phone) {
      _loadLive();
      widget.controller.addListener(_hostChanged);
    }
  }

  void _hostChanged() {
    if (mounted) _loadLive();
  }

  // The phone's list rows for Models, Tools, MCP and Skills, read from the
  // host when the list opens. Null while loading or when a read failed.
  final Map<SettingsSection, String?> _live = {};
  HostSettings? _liveFor;
  int _liveTicket = 0;

  Future<void> _loadLive({bool force = false}) async {
    final settings = widget.controller.phase == HostPhase.running
        ? widget.controller.settings
        : null;
    final same = identical(settings, _liveFor);
    if (same && _live.isNotEmpty && !force) return;
    _liveFor = settings;
    final ticket = ++_liveTicket;
    if (!same) _live.clear();
    if (settings == null) return;
    Future<void> read(
      SettingsSection section,
      Future<String?> Function() load,
    ) async {
      String? text;
      try {
        text = await load();
      } catch (_) {
        text = null;
      }
      if (!mounted || ticket != _liveTicket) return;
      setState(() => _live[section] = text);
    }

    await Future.wait([
      read(SettingsSection.models, () async {
        final entries = {for (final e in await settings.get('model')) e.key: e};
        final main = entries['model.main']?.value;
        return main is String && main.isNotEmpty ? 'Default $main' : null;
      }),
      read(SettingsSection.tools, () async {
        final config = ToolsConfig.parse(await settings.get('agent.toolset'));
        return 'Main chat uses ${config.main}';
      }),
      read(SettingsSection.mcp, () async {
        final servers = await settings.mcpServers();
        final running = servers
            .where((v) => mcpPhase(v) == McpPhase.running)
            .length;
        final n = servers.length;
        return '$n server${n == 1 ? '' : 's'}, $running running';
      }),
      read(SettingsSection.skills, () async {
        final found = await settings.skills();
        final all = found.skills;
        if (all.isEmpty) return 'None found';
        final on = all.where((v) => v.enabled).length;
        return '$on of ${all.length} on';
      }),
    ]);
  }

  void _feedbackChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.feedback.removeListener(_feedbackChanged);
    widget.controller.removeListener(_hostChanged);
    super.dispose();
  }

  void _select(SettingsSection? section) => setState(() {
    _section = section;
    _licences = false;
    // Back on the list, the rows read what the pages may have changed.
    if (widget.phone && section == null) _loadLive(force: true);
  });

  List<SettingsSection> get _sections => [
    for (final s in SettingsSection.values)
      if (!(widget.phone &&
          (s == SettingsSection.feedback || s == SettingsSection.trust)))
        s,
  ];

  /// "2 hosts, 1 online" for the phone's list.
  String _hostsSummary() {
    final hosts = widget.controller.hosts;
    if (hosts == null || !hosts.loaded) return 'Hosts you can open';
    final n = hosts.hosts.length;
    final online = hosts.hosts
        .where((h) => hosts.presenceOf(h.id) == HostPresenceKind.online)
        .length;
    return '$n host${n == 1 ? '' : 's'}, $online online';
  }

  String? _summary(SettingsSection section) => switch (section) {
    SettingsSection.general => themeSummary(widget.controller.prefs.theme),
    SettingsSection.models =>
      widget.phone ? _live[section] : 'Default model and providers',
    SettingsSection.tools =>
      widget.phone ? _live[section] : 'Toolsets and approvals',
    SettingsSection.mcp =>
      widget.phone ? _live[section] : 'Servers and sign-in',
    SettingsSection.skills =>
      widget.phone ? _live[section] : 'Discovered skills',
    SettingsSection.trust => 'Trusted workspaces',
    SettingsSection.remote =>
      widget.phone ? _hostsSummary() : 'Share this host and pair devices',
    SettingsSection.feedback => switch (widget.feedback.reports.length) {
      0 => 'No reports saved',
      1 => '1 report saved',
      final n => '$n reports saved',
    },
    SettingsSection.about => 'BubblePaw $appVersion',
  };

  Ico _glyph(SettingsSection section) => switch (section) {
    SettingsSection.general => Ico.slidersHorizontal,
    SettingsSection.models => Ico.layers,
    SettingsSection.tools => Ico.wrench,
    SettingsSection.mcp => Ico.plug,
    SettingsSection.skills => Ico.bookOpen,
    SettingsSection.trust => Ico.shieldCheck,
    SettingsSection.remote => Ico.globe,
    SettingsSection.feedback => Ico.messageSquareText,
    SettingsSection.about => Ico.info,
  };

  Widget _page(SettingsSection section, {VoidCallback? onBack}) {
    final host = widget.controller;
    return switch (section) {
      SettingsSection.general => GeneralPage(
        key: const ValueKey('page-general'),
        controller: host,
        onBack: onBack,
        phone: widget.phone,
      ),
      SettingsSection.models => ModelsPage(
        key: const ValueKey('page-models'),
        backend: host.phase == HostPhase.running ? host.backend : null,
        settings: host.phase == HostPhase.running ? host.settings : null,
        // The saved hosts here are this computer's, so they are offered only
        // while this computer's host is the one being configured.
        hosts: host.openHostId == null ? host.hosts : null,
        // Keys are changed with the Full profile only; this computer's own
        // host has no pair profile.
        hostProfile: host.openHostId == null
            ? null
            : host.openHost?.profile ?? '',
        onBack: onBack,
      ),
      SettingsSection.tools => ToolsPage(
        key: const ValueKey('page-tools'),
        settings: host.phase == HostPhase.running ? host.settings : null,
        onBack: onBack,
      ),
      SettingsSection.mcp => McpPage(
        key: const ValueKey('page-mcp'),
        settings: host.phase == HostPhase.running ? host.settings : null,
        services: widget.services,
        onBack: onBack,
      ),
      SettingsSection.skills => SkillsPage(
        key: const ValueKey('page-skills'),
        settings: host.phase == HostPhase.running ? host.settings : null,
        onBack: onBack,
      ),
      SettingsSection.trust => TrustPage(
        key: const ValueKey('page-trust'),
        trust: host.phase == HostPhase.running ? host.trust : null,
        onBack: onBack,
      ),
      SettingsSection.remote => RemotePage(
        key: const ValueKey('page-remote'),
        remote: host.phase == HostPhase.running ? host.remote : null,
        hosts: host.hosts,
        deviceName: host.deviceName,
        addHostPending: host.addHostPending,
        onAddHostHandled: host.addHostHandled,
        phone: widget.phone,
        services: widget.services,
        onBack: onBack,
      ),
      SettingsSection.feedback => FeedbackPage(
        key: const ValueKey('page-feedback'),
        feedback: widget.feedback,
        onSend: widget.onSendFeedback,
        onBack: onBack,
      ),
      SettingsSection.about =>
        _licences
            ? LicencesPage(
                key: const ValueKey('page-licences'),
                source: widget.licenceSource,
                onBack: () => setState(() => _licences = false),
              )
            : AboutPage(
                key: const ValueKey('page-about'),
                controller: host,
                feedback: widget.feedback,
                services: widget.services,
                onSendFeedback: widget.onSendFeedback,
                onViewFeedback: () => _select(SettingsSection.feedback),
                onLicences: () => setState(() => _licences = true),
                onBack: onBack,
                phone: widget.phone,
              ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.bb;
    return ColoredBox(
      color: theme.canvas,
      child: AdaptiveLayout(
        builder: (context, size) {
          if (size.isCompact) {
            final section = _section;
            if (section != null) {
              return KeyedSubtree(
                key: _pageKey,
                child: _page(section, onBack: () => _select(null)),
              );
            }
            final hosts = widget.controller.hosts;
            return ListenableBuilder(
              listenable: hosts == null
                  ? widget.controller
                  : Listenable.merge([widget.controller, hosts]),
              builder: (context, _) => SettingsPage(
                title: 'Settings',
                onBack: widget.onClose,
                backKey: const ValueKey('settings-back'),
                children: [
                  for (final s in _sections)
                    _ListRow(
                      key: ValueKey('settings-nav-${s.name}'),
                      title: s.title,
                      summary: _summary(s),
                      glyph: _glyph(s),
                      onTap: () => _select(s),
                    ),
                ],
              ),
            );
          }
          // A page shown here stays open when the window gets narrow.
          final section = _section ??= SettingsSection.general;
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Nav(
                selected: section,
                glyphOf: _glyph,
                onSelect: _select,
                onClose: widget.onClose,
                sections: _sections,
              ),
              Expanded(
                child: KeyedSubtree(key: _pageKey, child: _page(section)),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Nav extends StatelessWidget {
  const _Nav({
    required this.selected,
    required this.glyphOf,
    required this.onSelect,
    required this.onClose,
    required this.sections,
  });

  final List<SettingsSection> sections;
  final SettingsSection selected;
  final Ico Function(SettingsSection) glyphOf;
  final ValueChanged<SettingsSection> onSelect;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final theme = context.bb;
    return SizedBox(
      width: Layout.sidebarWidth,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(right: BorderSide(color: theme.seam)),
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            Space.sm,
            Space.lg,
            Space.sm,
            Space.lg,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (onClose != null)
                Hover(
                  key: const ValueKey('settings-back'),
                  onTap: onClose,
                  padding: const EdgeInsets.symmetric(
                    horizontal: Space.md,
                    vertical: Space.sm,
                  ),
                  child: Row(
                    children: [
                      Icon20(
                        Ico.chevronLeft,
                        size: IconSize.sm,
                        color: theme.muted,
                      ),
                      const Gap(Space.md),
                      Text(
                        'Back to chat',
                        style: ts(
                          theme.typeScale.ui,
                          theme.muted,
                          weight: Weight.regular,
                        ),
                      ),
                    ],
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  Space.md,
                  Space.lg,
                  Space.md,
                  Space.md,
                ),
                child: Semantics(
                  header: true,
                  child: Text(
                    'Settings',
                    style: ts(
                      theme.typeScale.h2,
                      theme.ink,
                      weight: Weight.strong,
                    ),
                  ),
                ),
              ),
              for (final s in sections)
                _NavItem(
                  key: ValueKey('settings-nav-${s.name}'),
                  title: s.title,
                  glyph: glyphOf(s),
                  selected: s == selected,
                  onTap: () => onSelect(s),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    super.key,
    required this.title,
    required this.glyph,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final Ico glyph;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = context.bb;
    return Semantics(
      button: true,
      selected: selected,
      label: title,
      excludeSemantics: true,
      child: Hover(
        onTap: onTap,
        selected: selected,
        selectedColor: theme.pressed,
        lift: 0,
        padding: const EdgeInsets.symmetric(
          horizontal: Space.md,
          vertical: Space.sm,
        ),
        child: Row(
          children: [
            Icon20(
              glyph,
              size: IconSize.md,
              color: selected ? theme.ink : theme.muted,
            ),
            const Gap(Space.md),
            Expanded(
              child: Text(
                title,
                style: ts(
                  theme.typeScale.ui,
                  theme.ink,
                  weight: selected ? Weight.strong : Weight.regular,
                ),
              ),
            ),
            if (selected)
              Container(
                width: Stroke.seam,
                height: SettingsSizes.navMark,
                decoration: BlockDecoration(
                  color: theme.accent,
                  borderRadius: BorderRadius.circular(Radii.sm),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ListRow extends StatelessWidget {
  const _ListRow({
    super.key,
    required this.title,
    required this.summary,
    required this.glyph,
    required this.onTap,
  });

  final String title;

  /// Null or empty draws the row without a summary line.
  final String? summary;
  final Ico glyph;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = context.bb;
    return Semantics(
      button: true,
      label: summary == null || summary!.isEmpty ? title : '$title. $summary',
      excludeSemantics: true,
      child: Hover(
        onTap: onTap,
        lift: 0,
        padding: const EdgeInsets.symmetric(
          horizontal: Space.xxs,
          vertical: Space.md,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: SettingsSizes.listRow),
          child: Row(
            children: [
              Icon20(glyph, size: IconSize.lg, color: theme.muted),
              const Gap(Space.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: ts(
                        theme.typeScale.body,
                        theme.ink,
                        weight: Weight.strong,
                      ),
                    ),
                    if (summary != null && summary!.isNotEmpty)
                      Text(
                        summary!,
                        style: ts(
                          theme.typeScale.uiSmall,
                          theme.muted,
                          weight: Weight.regular,
                        ),
                      ),
                  ],
                ),
              ),
              Icon20(Ico.chevronRight, size: IconSize.md, color: theme.muted),
            ],
          ),
        ),
      ),
    );
  }
}
