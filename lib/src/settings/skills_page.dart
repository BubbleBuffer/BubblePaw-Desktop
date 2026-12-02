// Skills: the skills the host discovered, each with where it came from and an
// on/off switch. The list is `skills.list`; a switch is the host setting
// `skills.<name>.enabled`, which applies at the next turn. A skill the host
// skipped or that is not valid is not listed.

import 'dart:async';

import 'package:agent_kit/agent_kit.dart';
import 'package:bb_ui/bb_ui.dart';
import 'package:flutter/widgets.dart';

import '../app_tokens.dart';
import '../core/host_settings.dart';
import 'settings_intents.dart';
import 'settings_widgets.dart';

class SkillsPage extends StatefulWidget {
  const SkillsPage({super.key, required this.settings, this.onBack});

  /// The host's settings; null while the host is not running.
  final HostSettings? settings;
  final VoidCallback? onBack;

  @override
  State<SkillsPage> createState() => _SkillsPageState();
}

class _SkillsPageState extends State<SkillsPage> {
  HostSkills? _skills;
  String? _loadError;
  String? _error;
  bool _restart = false;
  final _saving = <String>{};
  int _ticket = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(SkillsPage old) {
    super.didUpdateWidget(old);
    if (old.settings != widget.settings) {
      _skills = null;
      _load();
    }
  }

  static String _describe(Object error) => switch (error) {
    HostSettingsException() => error.message,
    _ => 'Something went wrong.',
  };

  Future<void> _load() async {
    final settings = widget.settings;
    if (settings == null) return;
    final ticket = ++_ticket;
    try {
      final skills = await settings.skills();
      if (!mounted || ticket != _ticket) return;
      setState(() {
        _skills = skills;
        _loadError = null;
      });
    } catch (error) {
      if (!mounted || ticket != _ticket) return;
      setState(() => _loadError = _describe(error));
    }
  }

  Future<void> _toggle(String name, bool on) async {
    final settings = widget.settings;
    if (settings == null || !_saving.add(name)) return;
    setState(() => _error = null);
    try {
      final change = await settings.set('skills.$name.enabled', on);
      if (change.applied == SettingApplied.restartRequired) _restart = true;
    } catch (error) {
      _error =
          'Could not turn $name ${on ? 'on' : 'off'}. '
          '${_describe(error)}';
    }
    await _load();
    if (mounted) setState(() => _saving.remove(name));
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.bb;
    final skills = _skills;
    final Widget body;
    if (widget.settings == null) {
      body = Text(
        'The host is not running. Start it in Core to see its skills.',
        key: const ValueKey('skills-no-host'),
        style: ts(theme.typeScale.ui, theme.muted, weight: Weight.regular),
      );
    } else if (skills == null) {
      body = _loadError == null
          ? Text(
              'Loading skills…',
              style: ts(
                theme.typeScale.ui,
                theme.muted,
                weight: Weight.regular,
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Could not load the skills. $_loadError',
                  key: const ValueKey('skills-load-error'),
                  style: ts(theme.typeScale.ui, theme.dangerInk),
                ),
                const Gap(Space.sm),
                const SecondaryButton(
                  key: ValueKey('skills-retry'),
                  label: 'Try again',
                  size: ControlSize.md,
                  expand: true,
                  intent: RetrySkillsLoadIntent(),
                ),
              ],
            );
    } else if (skills.skills.isEmpty) {
      body = const _EmptySkills();
    } else {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final skill in skills.skills)
            _SkillRow(
              key: ValueKey('skill-${skill.name}'),
              skill: skill,
              enabled: !_saving.contains(skill.name),
            ),
        ],
      );
    }
    return Actions(
      actions: {
        RetrySkillsLoadIntent: IntentAction<RetrySkillsLoadIntent>(
          (_, _) => unawaited(_load()),
        ),
        SetSkillEnabledIntent: IntentAction<SetSkillEnabledIntent>(
          (intent, _) => unawaited(_toggle(intent.skill, intent.on)),
          enabled: (intent) => !_saving.contains(intent.skill),
        ),
      },
      child: _page(body),
    );
  }

  Widget _page(Widget body) {
    final theme = context.bb;
    return SettingsPage(
      title: 'Skills',
      onBack: widget.onBack,
      backKey: const ValueKey('settings-page-back'),
      children: [
        const SettingsHeading('Discovered skills'),
        body,
        if (_restart)
          Padding(
            padding: const EdgeInsets.only(top: Space.md),
            child: Text(
              'Applies after restart.',
              key: const ValueKey('skills-restart'),
              style: ts(
                theme.typeScale.uiSmall,
                theme.muted,
                weight: Weight.regular,
              ),
            ),
          ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: Space.md),
            child: Semantics(
              liveRegion: true,
              child: Text(
                _error!,
                key: const ValueKey('skills-error'),
                style: ts(theme.typeScale.ui, theme.dangerInk),
              ),
            ),
          ),
      ],
    );
  }
}

/// The folder a skill was found in, as it is shown: the part of its
/// `SKILL.md` path above the skill's own folder. A skill under the user's
/// `.config/bubblepaw/skills` shows as `~/.config/bubblepaw/skills`; one in
/// the workspace shows the last two folders, such as `.claude/skills`.
String skillFolder(HostSkill skill) {
  final parts = skill.path.replaceAll('\\', '/').split('/')
    ..removeWhere((p) => p.isEmpty);
  if (parts.length < 3) return skill.path;
  // Drop SKILL.md and the skill's folder.
  final dirs = parts.sublist(0, parts.length - 2);
  final user =
      dirs.length >= 3 &&
      dirs[dirs.length - 3] == '.config' &&
      dirs[dirs.length - 2] == 'bubblepaw' &&
      dirs.last == 'skills';
  if (user) return '~/.config/bubblepaw/skills';
  final tail = dirs.length >= 2 ? dirs.sublist(dirs.length - 2) : dirs;
  return tail.join('/');
}

class _SkillRow extends StatelessWidget {
  const _SkillRow({super.key, required this.skill, required this.enabled});

  final HostSkill skill;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final theme = context.bb;
    final where = skill.source == 'user' ? 'User' : 'Project';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  skill.name,
                  style: ts(
                    theme.typeScale.ui,
                    theme.ink,
                    weight: Weight.strong,
                    mono: true,
                  ),
                ),
                if (skill.description.isNotEmpty)
                  Text(
                    skill.description,
                    style: ts(
                      theme.typeScale.uiSmall,
                      theme.muted,
                      weight: Weight.regular,
                    ),
                  ),
                const Gap(Space.xxs),
                Wrap(
                  spacing: Space.sm,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      where,
                      style: ts(
                        theme.typeScale.uiSmall,
                        theme.faint,
                        weight: Weight.regular,
                      ),
                    ),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: theme.surface2,
                        borderRadius: BorderRadius.circular(Radii.sm),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: Space.xs,
                          vertical: Space.hair,
                        ),
                        child: Text(
                          skillFolder(skill),
                          style: ts(
                            theme.typeScale.uiSmall,
                            theme.muted,
                            mono: true,
                            weight: Weight.regular,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Gap(Space.lg),
          _SkillSwitch(
            name: skill.name,
            value: skill.enabled,
            enabled: enabled,
          ),
        ],
      ),
    );
  }
}

class _SkillSwitch extends StatelessWidget {
  const _SkillSwitch({
    required this.name,
    required this.value,
    required this.enabled,
  });

  final String name;
  final bool value;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final theme = context.bb;
    return Semantics(
      label: 'Skill $name',
      toggled: value,
      enabled: enabled,
      child: Opacity(
        opacity: enabled ? 1 : Alpha.muted,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Toggle(
              key: ValueKey('toggle-skill-$name'),
              value: value,
              intent: (on) => SetSkillEnabledIntent(name, on),
            ),
            SizedBox(
              width: SettingsSizes.switchState,
              child: Padding(
                padding: const EdgeInsets.only(left: Space.sm),
                child: Text(
                  value ? 'On' : 'Off',
                  style: ts(
                    theme.typeScale.uiSmall,
                    theme.muted,
                    weight: Weight.strong,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptySkills extends StatelessWidget {
  const _EmptySkills();

  @override
  Widget build(BuildContext context) {
    final theme = context.bb;
    return Column(
      key: const ValueKey('skills-empty'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'No skills found. BubblePaw looks in these folders:',
          style: ts(
            theme.typeScale.uiSmall,
            theme.muted,
            weight: Weight.regular,
          ),
        ),
        const Gap(Space.sm),
        for (final dir in const [
          '.agents/skills',
          '.claude/skills',
          '~/.config/bubblepaw/skills',
        ])
          Padding(
            padding: const EdgeInsets.symmetric(vertical: Space.xxs),
            child: Text(
              dir,
              style: ts(
                theme.typeScale.ui,
                theme.ink,
                mono: true,
                weight: Weight.regular,
              ),
            ),
          ),
        const Gap(Space.sm),
        Text(
          'A skill you add to one of them appears here.',
          style: ts(
            theme.typeScale.uiSmall,
            theme.muted,
            weight: Weight.regular,
          ),
        ),
      ],
    );
  }
}
