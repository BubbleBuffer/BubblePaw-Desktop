// The steps of "Pair a device": show the code, compare the number, done. The
// code is made as soon as the flow opens.

import 'dart:async';

import 'package:flutter/foundation.dart';

import 'remote_access.dart';

enum PairingStep { code, compare, added }

/// What the person did to end the flow, for the dialog's footer.
enum PairingEnd { open, added, declined, cancelled }

class PairingFlow extends ChangeNotifier {
  PairingFlow({
    required this.access,
    this.onAdded,
    this.tick = const Duration(seconds: 1),
  });

  final RemoteAccess access;
  final void Function(DeviceEntry device)? onAdded;
  final Duration tick;

  PairingStep _step = PairingStep.code;
  PairingOffer? _offer;
  PairingRequest? _request;
  DeviceEntry? _added;
  int _left = 0;
  bool _expired = false;
  bool _busy = false;
  String? _error;
  String _deviceName = '';
  Timer? _timer;
  int _ticket = 0;
  bool _disposed = false;

  PairingStep get step => _step;
  PairingOffer? get offer => _offer;
  PairingRequest? get request => _request;
  DeviceEntry? get added => _added;

  /// Seconds the code still works.
  int get secondsLeft => _left;
  bool get expired => _expired;
  bool get busy => _busy;
  String? get error => _error;

  /// The name the device is stored under: the one it announced, until the
  /// person types another.
  String get deviceName => _deviceName;

  /// Whether the name is usable: "Add device" waits for one.
  bool get canApprove => _deviceName.trim().isNotEmpty;

  void setDeviceName(String value) {
    if (_deviceName == value) return;
    _deviceName = value;
    _notify();
  }

  /// Opens the offer and waits for a device.
  Future<void> createCode() async {
    if (_busy) return;
    final ticket = ++_ticket;
    _busy = true;
    _error = null;
    _expired = false;
    final old = _offer;
    _offer = null;
    _notify();
    try {
      await old?.cancel();
      final offer = await access.pair();
      if (ticket != _ticket || _disposed) {
        await offer.cancel();
        return;
      }
      _offer = offer;
      _left = offer.expiresInSecs;
      _step = PairingStep.code;
      _busy = false;
      _startClock();
      _notify();
      unawaited(_waitForDevice(offer, ticket));
    } on Object {
      if (ticket != _ticket) return;
      _busy = false;
      _error = 'Could not make a pairing code. Sharing has to be on.';
      _notify();
    }
  }

  void _startClock() {
    _timer?.cancel();
    _timer = Timer.periodic(tick, (_) {
      if (_left > 0) _left--;
      if (_left == 0 && _step == PairingStep.code) _expired = true;
      _notify();
    });
  }

  Future<void> _waitForDevice(PairingOffer offer, int ticket) async {
    try {
      final request = await offer.nextRequest();
      if (ticket != _ticket || _disposed) return;
      if (request == null) {
        _expired = true;
        _left = 0;
        _notify();
        return;
      }
      _timer?.cancel();
      _request = request;
      _deviceName = request.deviceName;
      _step = PairingStep.compare;
      _notify();
    } on Object {
      if (ticket != _ticket || _disposed) return;
      _expired = true;
      _notify();
    }
  }

  /// "New code" on the code step: replaces the offer.
  Future<void> newCode() => createCode();

  /// "Add device": stores the device under its name.
  Future<void> approve() async {
    final request = _request;
    if (request == null || _busy || !canApprove) return;
    _busy = true;
    _error = null;
    _notify();
    try {
      final device = await request.approve(_deviceName.trim());
      _added = device;
      _step = PairingStep.added;
      onAdded?.call(device);
    } on Object {
      _error = 'The device could not be added. Make a new code and try again.';
    }
    _busy = false;
    _notify();
  }

  /// "They don't match": the device is refused and the code is gone.
  Future<void> decline() async {
    final request = _request;
    _ticket++;
    _timer?.cancel();
    try {
      await request?.decline();
    } on Object {
      // The offer is closed either way.
    }
  }

  /// Closes the flow: a waiting offer is withdrawn.
  Future<void> cancel() async {
    _ticket++;
    _timer?.cancel();
    try {
      await _offer?.cancel();
    } on Object {
      // Closing must not fail.
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _ticket++;
    _timer?.cancel();
    super.dispose();
  }
}

/// `m:ss` for a countdown.
String countdownText(int seconds) =>
    '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
