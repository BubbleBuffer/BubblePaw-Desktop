// Panels from BubblePaw host state: in the snapshot at their shown time and
// as live host_state_changed events that replace, append or remove the row.

import 'package:bubblepaw_desktop/src/bubblepaw/projection.dart';
import 'package:bb_ui/chat_model.dart';
import 'package:bb_ui/surface_model.dart';
import 'package:flutter_test/flutter_test.dart';

Json _panelJs({
  String id = 'quota',
  String title = 'Quota bar',
  Object? value = true,
  String shownAt = '2026-01-02T03:00:00Z',
}) => {
  'id': id,
  'title': title,
  'surface': {
    'v': 1,
    'children': [
      {'type': 'toggle', 'id': 'keep_last', 'value': value},
    ],
  },
  'run_id': 'run-a',
  'shown_at': shownAt,
};

Json _wire(String key, Object? value, int sequence) => {
  'sequence': sequence,
  'durable': true,
  'session_id': 'session-a',
  'run_id': 'run-a',
  'created_at': '2026-01-02T03:10:00Z',
  'type': 'host_state_changed',
  'key': key,
  'value': value,
};

void main() {
  test('snapshot and host state events project panels in place', () {
    final projection = BubblePawProjection();
    final state = <String, Object?>{
      'session': {'id': 'session-a', 'title': 'Example'},
      'seq': 0,
      'messages': [
        {
          'id': 'message-a',
          'role': 'user',
          'origin': 'typed',
          'content': 'First',
          'created_at': '2026-01-02T03:00:00Z',
        },
        {
          'id': 'message-b',
          'role': 'assistant',
          'content': 'Second',
          'created_at': '2026-01-02T03:05:00Z',
        },
      ],
      'runs': <Object?>[],
      'inputs': <Object?>[],
      'todo': <Object?>[],
      'question': null,
      'panel:quota': _panelJs(),
      'panel:later': _panelJs(
        id: 'later',
        title: 'Later panel',
        shownAt: '2026-01-02T03:06:00Z',
      ),
      // Malformed values are ignored.
      'panel:mismatch': _panelJs(id: 'other'),
      'panel:BadKey': _panelJs(id: 'BadKey'),
      'panel:notime': _panelJs(id: 'notime', shownAt: 'yesterday'),
      'panel:notlocal': _panelJs(
        id: 'notlocal',
        shownAt: '2026-01-02T03:01:00',
      ),
      'panel:notmap': 'not a panel',
      'panel:null': null,
    };
    var snapshot = projection.snapshot(state, workspaceDirectory: '/example');
    expect(snapshot.items.map((item) => item.id), [
      'message-a',
      'panel:quota',
      'message-b',
      'panel:later',
    ]);
    final quota = snapshot.items.whereType<PanelItem>().first;
    expect(quota.panelId, 'quota');
    expect(quota.title, 'Quota bar');
    expect(quota.at, DateTime.utc(2026, 1, 2, 3));
    expect(PanelItem.fromJson(quota.toJson()), quota);
    final toggle = quota.surface.children.single;
    expect(toggle, isA<ToggleNode>());
    expect((toggle as ToggleNode).value, isTrue);

    // An update replaces the item in place and keeps the first shown time.
    final updated = projection.event(
      _wire('panel:quota', _panelJs(title: 'Quota bar v2', value: false), 1),
    );
    expect(updated.single, isA<PanelUpdated>());
    snapshot = reduceAll(snapshot, updated);
    expect(snapshot.items.map((item) => item.id), [
      'message-a',
      'panel:quota',
      'message-b',
      'panel:later',
    ]);
    final changed = snapshot.items.whereType<PanelItem>().first;
    expect(changed.title, 'Quota bar v2');
    expect(changed.at, DateTime.utc(2026, 1, 2, 3));
    expect((changed.surface.children.single as ToggleNode).value, isFalse);

    // A new panel is appended.
    final added = projection.event(
      _wire(
        'panel:fresh',
        _panelJs(id: 'fresh', shownAt: '2026-01-02T03:07:00Z'),
        2,
      ),
    );
    expect(added.single, isA<PanelUpdated>());
    snapshot = reduceAll(snapshot, added);
    expect(snapshot.items.map((item) => item.id), [
      'message-a',
      'panel:quota',
      'message-b',
      'panel:later',
      'panel:fresh',
    ]);

    // A null value closes the panel and removes its row.
    final removed = projection.event(_wire('panel:quota', null, 3));
    expect(removed.single, isA<PanelRemoved>());
    snapshot = reduceAll(snapshot, removed);
    expect(snapshot.items.map((item) => item.id), [
      'message-a',
      'message-b',
      'panel:later',
      'panel:fresh',
    ]);

    // A malformed change is ignored.
    expect(
      projection.event(
        _wire('panel:fresh', _panelJs(id: 'fresh', shownAt: 'bad'), 4),
      ),
      isEmpty,
    );
    expect(
      projection.event(_wire('panel:BadKey', _panelJs(id: 'BadKey'), 5)),
      isEmpty,
    );
  });
}
