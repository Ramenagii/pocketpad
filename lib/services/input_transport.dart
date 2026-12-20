import 'dart:async';
import 'dart:io';
import 'package:flutter/services.dart';
import 'hid_keymap.dart';

class PairedHost {
  final String name;
  final String address;

  const PairedHost({required this.name, required this.address});
}

enum HidConnectionState {
  disconnected,
  connecting,
  connected,
}

class HidStatusEvent {
  final HidConnectionState connectionState;
  final String? deviceName;
  final String? deviceAddress;
  final bool? registered;
  final String? errorMessage;

  const HidStatusEvent({
    required this.connectionState,
    this.deviceName,
    this.deviceAddress,
    this.registered,
    this.errorMessage,
  });
}

/// Abstract input transport so Android uses native Bluetooth HID today and
/// other platforms (e.g. iOS Wi-Fi companion) can plug in later.
abstract class InputTransport {
  Stream<HidStatusEvent> get events;
  Future<bool> requestPermissions();
  Future<bool> isBluetoothEnabled();
  Future<bool> register();
  Future<void> unregister();
  Future<List<PairedHost>> getPairedDevices();
  Future<bool> connect(String address);
  Future<bool> disconnect();
  Future<void> requestDiscoverable({int durationSeconds = 120});
  Future<void> sendKeyboard(int modifier, List<int> keys);
  Future<void> tapKey(int keycode, {int modifier = 0});
  Future<void> typeText(String text, {int extraModifier = 0});
  Future<void> sendMouse(int buttons, int dx, int dy, int wheel);
  Future<void> sendGamepad(int buttons, int hat, int lx, int ly, int rx, int ry);
}

InputTransport createInputTransport() {
  if (Platform.isAndroid) {
    return AndroidBluetoothHidTransport();
  }
  return UnsupportedInputTransport();
}

class AndroidBluetoothHidTransport implements InputTransport {
  static const _method = MethodChannel('com.justinlorenzo.pocketpad/hid');
  static const _event = EventChannel('com.justinlorenzo.pocketpad/hid_events');

  HidConnectionState _lastState = HidConnectionState.disconnected;
  String? _lastName;
  String? _lastAddress;

  @override
  Stream<HidStatusEvent> get events => _event.receiveBroadcastStream().map((raw) {
        final map = Map<String, dynamic>.from(raw as Map);
        final type = map['type'] as String?;
        if (type == 'connectionState') {
          final stateStr = map['state'] as String?;
          _lastState = switch (stateStr) {
            'connected' => HidConnectionState.connected,
            'connecting' => HidConnectionState.connecting,
            _ => HidConnectionState.disconnected,
          };
          _lastName = map['deviceName'] as String?;
          _lastAddress = map['deviceAddress'] as String?;
          return HidStatusEvent(
            connectionState: _lastState,
            deviceName: _lastName,
            deviceAddress: _lastAddress,
          );
        }
        if (type == 'appStatus') {
          return HidStatusEvent(
            connectionState: _lastState,
            deviceName: _lastName,
            deviceAddress: _lastAddress,
            registered: map['registered'] as bool?,
          );
        }
        return HidStatusEvent(
          connectionState: _lastState,
          deviceName: _lastName,
          deviceAddress: _lastAddress,
          errorMessage: map['message'] as String?,
        );
      });

  @override
  Future<bool> requestPermissions() async =>
      (await _method.invokeMethod<bool>('requestPermissions')) ?? false;

  @override
  Future<bool> isBluetoothEnabled() async =>
      (await _method.invokeMethod<bool>('isBluetoothEnabled')) ?? false;

  @override
  Future<bool> register() async =>
      (await _method.invokeMethod<bool>('register')) ?? false;

  @override
  Future<void> unregister() async {
    await _method.invokeMethod('unregister');
  }

  @override
  Future<List<PairedHost>> getPairedDevices() async {
    final list = await _method.invokeListMethod<dynamic>('getPairedDevices') ?? [];
    return list.map((item) {
      final m = Map<String, dynamic>.from(item as Map);
      return PairedHost(
        name: (m['name'] as String?) ?? 'Unknown',
        address: (m['address'] as String?) ?? '',
      );
    }).toList();
  }

  @override
  Future<bool> connect(String address) async =>
      (await _method.invokeMethod<bool>('connect', {'address': address})) ?? false;

  @override
  Future<bool> disconnect() async =>
      (await _method.invokeMethod<bool>('disconnect')) ?? false;

  @override
  Future<void> requestDiscoverable({int durationSeconds = 120}) async {
    await _method.invokeMethod('requestDiscoverable', {'duration': durationSeconds});
  }

  @override
  Future<void> sendKeyboard(int modifier, List<int> keys) async {
    await _method.invokeMethod('sendKeyboard', {
      'modifier': modifier,
      'keys': keys,
    });
  }

  @override
  Future<void> tapKey(int keycode, {int modifier = 0}) async {
    await sendKeyboard(modifier, [keycode]);
    await Future<void>.delayed(const Duration(milliseconds: 12));
    await sendKeyboard(0, const []);
  }

  @override
  Future<void> typeText(String text, {int extraModifier = 0}) async {
    for (final rune in text.runes) {
      final ch = String.fromCharCode(rune);
      final hid = charToHidKey(ch);
      if (hid != null) {
        await tapKey(hid.keycode, modifier: hid.modifier | extraModifier);
        await Future<void>.delayed(const Duration(milliseconds: 8));
      }
    }
  }

  @override
  Future<void> sendMouse(int buttons, int dx, int dy, int wheel) async {
    await _method.invokeMethod('sendMouse', {
      'buttons': buttons,
      'dx': dx.clamp(-127, 127),
      'dy': dy.clamp(-127, 127),
      'wheel': wheel.clamp(-127, 127),
    });
  }

  @override
  Future<void> sendGamepad(int buttons, int hat, int lx, int ly, int rx, int ry) async {
    await _method.invokeMethod('sendGamepad', {
      'buttons': buttons,
      'hat': hat,
      'lx': lx.clamp(-127, 127),
      'ly': ly.clamp(-127, 127),
      'rx': rx.clamp(-127, 127),
      'ry': ry.clamp(-127, 127),
    });
  }
}

class UnsupportedInputTransport implements InputTransport {
  @override
  Stream<HidStatusEvent> get events => const Stream.empty();
  @override
  Future<bool> requestPermissions() async => false;
  @override
  Future<bool> isBluetoothEnabled() async => false;
  @override
  Future<bool> register() async => false;
  @override
  Future<void> unregister() async {}
  @override
  Future<List<PairedHost>> getPairedDevices() async => const [];
  @override
  Future<bool> connect(String address) async => false;
  @override
  Future<bool> disconnect() async => false;
  @override
  Future<void> requestDiscoverable({int durationSeconds = 120}) async {}
  @override
  Future<void> sendKeyboard(int modifier, List<int> keys) async {}
  @override
  Future<void> tapKey(int keycode, {int modifier = 0}) async {}
  @override
  Future<void> typeText(String text, {int extraModifier = 0}) async {}
  @override
  Future<void> sendMouse(int buttons, int dx, int dy, int wheel) async {}
  @override
  Future<void> sendGamepad(int buttons, int hat, int lx, int ly, int rx, int ry) async {}
}
