# Files

The workspace beside a chat has a Files pane: it browses a folder on the
computer that runs the host and opens text files to read or edit them. It is
on this computer and on a saved host alike, and never on the phone.

## The pane

- **Where it opens.** The workspace's + menu offers Files beside Context on
  desktop; any number of Files panes can be opened. The tab title is `Files`;
  the open file's name and a dot for unsaved changes sit in the pane, since
  the kit's workspace tabs have no rename or unsaved marker API yet.
- **Layout.** The pane measures its own width. At 720 px and wider the folder
  list is 280 px on the left and the file fills the rest; below 720 px the
  folder list and the open file take turns filling the pane. The folder list
  and the file keep their widgets mounted (keyed, and offstage when hidden),
  so the folder filter and scroll, the open file's text, caret, selection,
  scroll and focus survive crossing the breakpoint and resizing the window.
- **Folders.** `FileBrowser` shows the crumbs, a filter field and a lazy list
  of folders and files with sizes. Crumbs and rows open folders; Up, Alt+Up
  and Backspace go to the parent when the host names one. The open file's
  crumbs lead back to its folders. Errors and an empty folder read as a
  sentence in place of the contents, with Retry when a request failed; crumbs
  stay usable.
- **Files.** A file opens in `CodeView`, with colours from the app's
  `CodeLanguages` (`Languages.all`). Markdown and plain text wrap; code starts
  unwrapped. Edit switches to `CodeEditor` (undo, indents, search) with the
  caret carried over. Ctrl+S (Cmd+S) or Save writes the draft. Discard asks
  first, then drops the draft and reads the file again. Done closes the file;
  its draft stays in the host's `Drafts` map, shared by every Files tab of the
  host connection, so closing the tab or switching chats does not lose it.
  Opening the file again shows the draft.
- **Conflicts.** A save with the version the draft started from is refused
  with `changed` when the file changed on the host. A `NoticeBanner` titled
  "Changed on the PC" sits above the text with Overwrite (saves without a
  version) and Reload (asks, then drops the draft and reads the file again).
- **Line endings and BOM.** A leading UTF-8 BOM is hidden from the text and
  written back on save. A file whose lines are all CRLF is edited with LF and
  saved back with CRLF; mixed line endings stay as they are.

## Opening from the chat

- An edit row has an Open control (every edit row, not only created files).
  It resolves the diff path against the chat's project folder, opens the
  Files pane and shows the file, creating the pane when none is open. An
  existing Files pane is reused; a file already open in a Files pane is
  brought to the front. The workspace is shown beside the chat. On this
  computer the kit's workspace visibility is toggled through its header
  button; on a saved host `RemoteWorkbenchState.showWorkspace` does it.
- Markdown links whose target is a local file (`file:///...`, an absolute
  host path, or a path relative to the chat's project) open in Files the same
  way; web and mail links keep opening outside. The kit's lean markdown renderer
  only hands over explicit markdown links, not bare inline-code paths, so
  those are not opened.

## Host paths and calls

- `HostFiles` (`lib/src/files/host_files.dart`) calls `files.list`,
  `files.read` and `files.save` over the transport's raw request, local or
  paired. `HostController.files` carries it from `StartedBackend.files`.
  Refusals become a `FilesError` with one short sentence (`-32020` missing,
  `-32021` folder, `-32022` too large, `-32023` not text, `-32024` changed,
  `-32025` no permission, `-32601` old host).
- `host_path.dart` works on paths as text because the host may be Windows or
  Unix: joining uses the folder's separators and root, a Unix folder keeps a
  name with a colon or backslash as one part, and a drive letter is absolute
  only at `/` or with its own slash. `parts` builds crumbs for drive, UNC and
  Unix paths.

## Where the code is

| Part | File |
|---|---|
| Folder, open file and drafts controller | `lib/src/files/files_controller.dart` |
| `files.*` calls and error sentences | `lib/src/files/host_files.dart` |
| Text host paths | `lib/src/files/host_path.dart` |
| Files pane widget | `lib/src/files/files_pane.dart` |
| Workspace kind | `lib/src/files/files_kind.dart` |
| Tests | `test/files_logic_test.dart`, `test/files_pane_test.dart`, `test/files_golden_test.dart` |
| Pictures | `test/goldens/files_*_light.png`, `test/goldens/files_*_dark.png` |
