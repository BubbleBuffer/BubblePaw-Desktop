// The house cats. Bubbles keeps light mode company and Baron dark mode, unless
// Settings picks one. They breathe, react to a tap, and close their eyes while
// they are petted (held).

import 'dart:async';
import 'dart:convert';

import 'package:bb_ui/bb_ui.dart';
import 'package:bb_ui/motion.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../preferences.dart';

enum Mascot {
  bubbles('Bubbles'),
  baron('Baron');

  const Mascot(this.label);

  final String label;

  static Mascot of(MascotSetting setting, Brightness brightness) =>
      switch (setting) {
        MascotSetting.bubbles => bubbles,
        MascotSetting.baron => baron,
        MascotSetting.automatic =>
          brightness == Brightness.dark ? baron : bubbles,
      };
}

class MascotView extends StatefulWidget {
  const MascotView({super.key, required this.setting, required this.height});

  final MascotSetting setting;

  /// The most it takes; it shrinks to the room it gets.
  final double height;

  @override
  State<MascotView> createState() => _MascotViewState();
}

class _MascotViewState extends State<MascotView> {
  static final _arts = <Mascot, MotionArt>{};

  /// How long a cat goes on enjoying it after the hand is gone.
  static const _afterglow = Duration(milliseconds: 900);

  final _controller = MotionArtController();
  Mascot? _mascot;
  bool _petted = false;
  Timer? _calm;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _choose();
  }

  @override
  void didUpdateWidget(MascotView old) {
    super.didUpdateWidget(old);
    _choose();
  }

  @override
  void dispose() {
    _calm?.cancel();
    super.dispose();
  }

  void _choose() {
    final mascot = Mascot.of(widget.setting, context.bb.brightness);
    if (mascot == _mascot) return;
    _mascot = mascot;
    if (!_arts.containsKey(mascot)) unawaited(_load(mascot));
  }

  Future<void> _load(Mascot mascot) async {
    final data = await rootBundle.load('assets/mascots/${mascot.name}.json');
    final json = jsonDecode(utf8.decode(Uint8List.sublistView(data)));
    _arts[mascot] = MotionArt.fromJson(json as Map<String, Object?>);
    if (mounted) setState(() {});
  }

  void _pet() {
    _calm?.cancel();
    setState(() => _petted = true);
  }

  void _letGo() {
    if (!_petted) return;
    _calm?.cancel();
    _calm = Timer(_afterglow, () => setState(() => _petted = false));
  }

  @override
  Widget build(BuildContext context) {
    final mascot = _mascot!;
    final art = _arts[mascot];
    if (art == null) return SizedBox(height: widget.height);
    return Align(
      heightFactor: 1,
      child: GestureDetector(
        onTap: () => _controller.play('tap'),
        onLongPressStart: (_) => _pet(),
        onLongPressEnd: (_) => _letGo(),
        onLongPressCancel: _letGo,
        child: MotionArtView(
          art: art,
          state: _petted ? 'petted' : 'rest',
          loop: 'idle',
          controller: _controller,
          height: widget.height,
          semanticLabel: mascot.label,
        ),
      ),
    );
  }
}
