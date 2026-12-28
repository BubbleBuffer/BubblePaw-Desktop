// One Files tab: the folder browser beside an open file, or one of them at a
// time when the pane is narrow. The controller holds the host state and the
// drafts; this widget holds the editor, view and layout that survive a resize.

import 'dart:async';

import 'package:bb_ui/bb_ui.dart';
import 'package:bb_ui/code_editor.dart';
import 'package:bb_ui/files.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';

import '../app_tokens.dart';
import '../code_languages.dart';
import 'files_back.dart';
import 'files_controller.dart';
import 'host_path.dart';

enum _Mode { view, edit }

/// The Files pane for one tab.
class FilesPane extends StatefulWidget {
  const FilesPane({super.key, required this.controller, this.back});

  final FilesController controller;

  /// Lets system Back step out of an open file to its folder list.
  final FilesBack? back;

  @override
  State<FilesPane> createState() => _FilesPaneState();
}

class _FilesPaneState extends State<FilesPane> {
  final _listKey = GlobalKey(debugLabel: 'files folder');
  final _fileKey = GlobalKey(debugLabel: 'files open file');
  final _view = CodeViewController();
  final _editor = CodeEditorController();
  final _editorFocus = FocusNode(debugLabel: 'files editor');

  _Mode _mode = _Mode.view;
  String? _path;
  String? _syncedText;
  bool _wantsBack = false;
  int _lineTicket = 0;
  int? _pendingLine;
  int _pendingLineTicket = 0;
  bool _lineScheduled = false;

  FilesController get _files => widget.controller;

  @override
  void initState() {
    super.initState();
    _files.addListener(_onFiles);
    _sync();
  }

  @override
  void didUpdateWidget(FilesPane old) {
    super.didUpdateWidget(old);
    if (!identical(old.back, widget.back)) {
      final previous = old.back;
      if (previous != null) {
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => previous.remove(this),
        );
      }
      _wantsBack = false;
    }
    if (!identical(old.controller, _files)) {
      old.controller.removeListener(_onFiles);
      _files.addListener(_onFiles);
      _path = null;
      _syncedText = null;
      _mode = _Mode.view;
      _sync();
    }
  }

  @override
  void dispose() {
    final back = widget.back;
    if (back != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => back.remove(this));
    }
    _files.removeListener(_onFiles);
    _view.dispose();
    _editor.dispose();
    _editorFocus.dispose();
    super.dispose();
  }

  void _onFiles() {
    if (!mounted) return;
    setState(_sync);
  }

  /// Copies the controller's open file and text into the editor, without
  /// touching the text the editor already has.
  void _sync() {
    final path = _files.filePath;
    final changedFile = path != _path;
    if (changedFile) {
      _path = path;
      _mode = _Mode.view;
      _syncedText = null;
    }
    final text = _files.text;
    if (text != null && text != _syncedText) {
      final selection = _editor.selection;
      _editor.text = text;
      _editor.selection = changedFile
          ? const CodeSelection.at(CodePosition(0, 0))
          : selection;
      _syncedText = text;
    }
    final ticket = _files.lineTicket;
    if (ticket != _lineTicket) {
      _lineTicket = ticket;
      _pendingLine = _files.lineTarget;
      _pendingLineTicket = ticket;
      if (_pendingLine != null) _mode = _Mode.view;
    }
    if (_pendingLine != null &&
        !_lineScheduled &&
        _mode == _Mode.view &&
        !_files.fileLoading &&
        _files.savedText != null &&
        _files.filePath != null) {
      _lineScheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _lineScheduled = false;
        if (!mounted) return;
        final line = _pendingLine;
        if (line == null) return;
        if (_mode != _Mode.view ||
            _files.filePath == null ||
            _files.fileLoading ||
            _files.savedText == null) {
          return;
        }
        final lineTicket = _pendingLineTicket;
        _pendingLine = null;
        _view.goToLine(line);
        _files.lineShown(lineTicket);
      });
    }
  }

  void _onEditorChanged() {
    final text = _editor.text;
    _syncedText = text;
    _files.edit(text);
  }

  void _toEdit() {
    final text = _files.text;
    if (text == null) return;
    if (text != _syncedText) {
      _editor.text = text;
      _syncedText = text;
    }
    _editor.selection = _view.selection;
    setState(() => _mode = _Mode.edit);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _mode == _Mode.edit) _editorFocus.requestFocus();
    });
  }

  void _toView() {
    final text = _files.text;
    if (text != null) {
      if (text != _syncedText) {
        _editor.text = text;
        _syncedText = text;
      }
    }
    setState(() => _mode = _Mode.view);
    _view.selection = _editor.selection;
  }

  void _save() {
    if (!_files.hasFile ||
        !_files.hasDraft ||
        _files.fileLoading ||
        _files.saving) {
      return;
    }
    unawaited(_files.save());
  }

  Future<void> _discard() async {
    final path = _files.filePath;
    if (path == null || !_files.dirty) return;
    final ok = await showConfirm(
      context,
      title: 'Discard changes?',
      message: 'Your edits to ${nameOf(path)} will be lost.',
      confirmLabel: 'Discard',
      danger: true,
    );
    if (ok && mounted) await _files.discard();
  }

  Future<void> _reload() async {
    final path = _files.filePath;
    if (path == null || !_files.dirty) return;
    final ok = await showConfirm(
      context,
      title: 'Reload from the PC?',
      message: 'Your edits to ${nameOf(path)} will be lost.',
      confirmLabel: 'Reload',
      danger: true,
    );
    if (ok && mounted) await _files.discard();
  }

  void _done() {
    _mode = _Mode.view;
    _files.closeFile();
  }

  void _syncBack(bool active) {
    final back = widget.back;
    if (back == null) return;
    final want = active && _files.hasFile;
    if (want == _wantsBack) return;
    _wantsBack = want;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      back.set(this, _wantsBack ? _done : null);
    });
  }

  void _openFileCrumb(String path) {
    _mode = _Mode.view;
    _files.closeFile();
    unawaited(_files.openFolder(path));
  }

  bool _wrapFor(String name) {
    final language = CodeLanguage.find(appCodeLanguages, name);
    if (language == null) return true;
    return language.aliases.any(
      (alias) => alias == 'md' || alias == 'markdown',
    );
  }

  Widget _dot(BuildContext context) => Semantics(
    label: 'Unsaved changes',
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: context.colors.accent,
        shape: BoxShape.circle,
      ),
      child: const SizedBox.square(dimension: Sizes.dot),
    ),
  );

  Widget _browser(BuildContext context) {
    final c = _files;
    final folder = c.folderPath;
    final error = c.folderError;
    final drives =
        folder == '/' &&
        c.entries.any((entry) => entry.isDir && isDriveName(entry.name));
    final trail = parts(folder ?? '');
    final crumbs = <Crumb>[
      for (var i = 0; i < trail.length; i++)
        Crumb(
          label: i == 0 && drives ? 'This PC' : trail[i].label,
          intent: Run(() => unawaited(c.openFolder(trail[i].path))),
        ),
    ];
    final message =
        error?.sentence ??
        (!c.folderLoading && folder != null && c.entries.isEmpty
            ? 'This folder is empty.'
            : null);
    final browser = FileBrowser(
      crumbs: crumbs,
      items: [
        for (final entry in c.entries)
          FileItem(
            name: entry.name,
            folder: entry.isDir,
            size: entry.size,
            hidden: entry.hidden,
          ),
      ],
      open: (item) {
        final path = join(folder ?? '', item.name);
        return item.folder
            ? Run(() => unawaited(c.openFolder(path)))
            : Run(() => unawaited(c.openFile(path)));
      },
      up: c.canUp ? Run(() => unawaited(c.up())) : null,
      loading: c.folderLoading,
      message: message,
      partial: c.partial,
    );
    if (error == null) return browser;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: browser),
        Padding(
          padding: const EdgeInsets.all(Space.md),
          child: Button.secondary(
            key: const ValueKey('files-retry'),
            label: 'Retry',
            intent: Run(() => unawaited(c.reloadFolder())),
          ),
        ),
      ],
    );
  }

  Widget _fileHeader(BuildContext context, String path, String name) {
    final c = _files;
    final buttonSize = context.touch ? ControlSize.xxl : null;
    final actions = <Widget>[
      if (c.dirty)
        Padding(
          padding: const EdgeInsets.only(right: Space.xxs),
          child: _dot(context),
        ),
      if (_mode == _Mode.edit)
        Button.quiet(
          key: const ValueKey('files-view'),
          label: 'View',
          icon: Ico.eye,
          size: buttonSize,
          intent: Run(_toView),
        )
      else
        Button.quiet(
          key: const ValueKey('files-edit'),
          label: 'Edit',
          icon: Ico.pencil,
          size: buttonSize,
          intent: c.savedText != null && !c.fileLoading
              ? Run(_toEdit)
              : const Run(null),
        ),
      if (c.dirty)
        Button.quiet(
          key: const ValueKey('files-discard'),
          label: 'Discard',
          size: buttonSize,
          intent: c.saving ? const Run(null) : Run(_discard),
        ),
      if (_mode == _Mode.edit || c.dirty)
        Button.primary(
          key: const ValueKey('files-save'),
          label: 'Save',
          intent: c.dirty && !c.fileLoading && !c.saving
              ? Run(c.save)
              : const Run(null),
          busy: c.saving,
        ),
      Button.secondary(
        key: const ValueKey('files-done'),
        label: 'Close',
        intent: Run(_done),
      ),
    ];
    final crumbs = <Crumb>[
      for (final part in parts(path))
        Crumb(label: part.label, intent: Run(() => _openFileCrumb(part.path))),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        Space.xs,
        Space.sm,
        Space.sm,
        Space.xs,
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          if (box.maxWidth >= FilesSizes.headerInline) {
            return Row(
              children: [
                Expanded(child: CrumbBar(crumbs: crumbs)),
                ...actions,
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: context.touch ? ControlSize.xxl.height : 0,
                ),
                child: CrumbBar(crumbs: crumbs),
              ),
              Padding(
                padding: const EdgeInsets.only(top: Space.xs),
                child: Wrap(
                  alignment: WrapAlignment.end,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: Space.xs,
                  runSpacing: Space.xs,
                  children: actions,
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _fileBody(BuildContext context, String name) {
    final c = _files;
    if (c.fileLoading && c.savedText == null) {
      return const Center(child: Spinner());
    }
    if (!c.conflict && c.fileError != null && c.savedText == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(Space.lg),
          child: Text(
            c.fileError!.sentence,
            textAlign: TextAlign.center,
            style: ts(context.type.ui, context.colors.textSecondary),
          ),
        ),
      );
    }
    final text = c.text;
    if (text == null) return const SizedBox.shrink();
    final wrap = _wrapFor(name);
    if (_mode == _Mode.edit) {
      return CodeEditor(
        controller: _editor,
        onChanged: _onEditorChanged,
        language: name,
        wrap: wrap,
        focusNode: _editorFocus,
      );
    }
    return CodeView(text, controller: _view, language: name, wrap: wrap);
  }

  Widget _fileContent(BuildContext context) {
    final c = _files;
    final path = c.filePath;
    if (path == null) return const SizedBox.shrink();
    final name = nameOf(path);
    final banner = c.conflict
        ? NoticeBanner(
            title: 'Changed on the PC',
            message: '',
            kind: NoticeKind.attention,
            compact: true,
            actions: [
              Button.secondary(
                key: const ValueKey('files-reload'),
                label: 'Reload',
                intent: Run(_reload),
              ),
              Button.primary(
                key: const ValueKey('files-overwrite'),
                label: 'Overwrite',
                intent: c.saving ? const Run(null) : Run(c.overwrite),
              ),
            ],
          )
        : !c.conflict && c.fileError != null && c.savedText != null
        ? NoticeBanner(
            message: c.fileError!.sentence,
            kind: NoticeKind.danger,
            compact: true,
          )
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _fileHeader(context, path, name),
        if (banner != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              Space.sm,
              Space.xxs,
              Space.sm,
              Space.xs,
            ),
            child: banner,
          ),
        Expanded(child: _fileBody(context, name)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyS, control: true): _save,
        const SingleActivator(LogicalKeyboardKey.keyS, meta: true): _save,
      },
      child: LayoutBuilder(
        builder: (context, box) {
          final wide = box.maxWidth >= FilesSizes.wide;
          _syncBack(!wide && TickerMode.valuesOf(context).enabled);
          final hasFile = _files.hasFile;
          final list = KeyedSubtree(key: _listKey, child: _browser(context));
          final file = KeyedSubtree(
            key: _fileKey,
            child: _fileContent(context),
          );
          if (wide) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(width: FilesSizes.list, child: list),
                ColoredBox(
                  color: context.colors.divider,
                  child: const SizedBox(width: Stroke.seam),
                ),
                Expanded(child: file),
              ],
            );
          }
          return Stack(
            fit: StackFit.expand,
            children: [
              Offstage(offstage: hasFile, child: list),
              Offstage(offstage: !hasFile, child: file),
            ],
          );
        },
      ),
    );
  }
}
