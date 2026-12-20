import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

enum DominantHand { right, left }

enum UiStyle { pocketpad, apple }

/// Shared reactive app settings + local activity log, persisted to device storage
/// so all changes and logs survive closing and reopening the app.
class AppSettings extends ChangeNotifier {
  static const _channel = MethodChannel('com.justinlorenzo.pocketpad/hid');
  static const int _maxLogs = 50;

  DominantHand _dominantHand = DominantHand.right;
  UiStyle _uiStyle = UiStyle.pocketpad;
  double _mouseSensitivity = 2.0;
  bool _hapticsEnabled = true;
  bool _naturalScroll = true;
  bool _noiseCancellation = true;
  String? _lastHostAddress;
  String? _lastHostName;
  final List<String> _logs = [];

  DominantHand get dominantHand => _dominantHand;
  bool get isLeftHanded => _dominantHand == DominantHand.left;
  UiStyle get uiStyle => _uiStyle;
  bool get isAppleStyle => _uiStyle == UiStyle.apple;
  double get mouseSensitivity => _mouseSensitivity;
  bool get hapticsEnabled => _hapticsEnabled;
  bool get naturalScroll => _naturalScroll;
  bool get noiseCancellation => _noiseCancellation;
  String? get lastHostAddress => _lastHostAddress;
  String? get lastHostName => _lastHostName;
  List<String> get logs => List.unmodifiable(_logs);

  Future<void> load() async {
    if (!Platform.isAndroid) return;
    try {
      final raw = await _channel.invokeMethod<String>('loadLocalState');
      if (raw == null || raw.isEmpty) {
        addLog('App initialized');
        return;
      }
      final map = jsonDecode(raw) as Map<String, dynamic>;
      _dominantHand =
          (map['dominantHand'] == 'left') ? DominantHand.left : DominantHand.right;
      _uiStyle =
          (map['uiStyle'] == 'apple') ? UiStyle.apple : UiStyle.pocketpad;
      _mouseSensitivity =
          ((map['mouseSensitivity'] as num?)?.toDouble() ?? 2.0).clamp(0.6, 4.0);
      _hapticsEnabled = (map['hapticsEnabled'] as bool?) ?? true;
      _naturalScroll = (map['naturalScroll'] as bool?) ?? true;
      _noiseCancellation = (map['noiseCancellation'] as bool?) ?? true;
      _lastHostAddress = map['lastHostAddress'] as String?;
      _lastHostName = map['lastHostName'] as String?;
      final savedLogs = (map['logs'] as List<dynamic>?)?.cast<String>() ?? const [];
      _logs
        ..clear()
        ..addAll(savedLogs.take(_maxLogs));
      notifyListeners();
    } catch (_) {
      // Ignore corrupt/missing local state
    }
  }

  Future<void> _save() async {
    if (!Platform.isAndroid) return;
    try {
      final payload = jsonEncode({
        'dominantHand': _dominantHand == DominantHand.left ? 'left' : 'right',
        'uiStyle': _uiStyle == UiStyle.apple ? 'apple' : 'pocketpad',
        'mouseSensitivity': _mouseSensitivity,
        'hapticsEnabled': _hapticsEnabled,
        'naturalScroll': _naturalScroll,
        'noiseCancellation': _noiseCancellation,
        'lastHostAddress': _lastHostAddress,
        'lastHostName': _lastHostName,
        'logs': _logs,
      });
      await _channel.invokeMethod('saveLocalState', {'json': payload});
    } catch (_) {
      // Ignore in unit tests / unsupported platforms
    }
  }

  void addLog(String message) {
    final now = DateTime.now();
    final hh = now.hour.toString().padLeft(2, '0');
    final mm = now.minute.toString().padLeft(2, '0');
    final ss = now.second.toString().padLeft(2, '0');
    _logs.insert(0, '$hh:$mm:$ss — $message');
    if (_logs.length > _maxLogs) {
      _logs.removeRange(_maxLogs, _logs.length);
    }
    notifyListeners();
    _save();
  }

  void clearLogs() {
    _logs.clear();
    notifyListeners();
    _save();
  }

  void setLastHost(String? name, String? address) {
    _lastHostName = name;
    _lastHostAddress = address;
    _save();
  }

  void setDominantHand(DominantHand hand) {
    if (_dominantHand == hand) return;
    _dominantHand = hand;
    addLog('Handedness set to ${hand == DominantHand.left ? "Left-Handed" : "Right-Handed"}');
  }

  void setUiStyle(UiStyle style) {
    if (_uiStyle == style) return;
    _uiStyle = style;
    addLog('UI style set to ${style == UiStyle.apple ? "Apple iOS" : "PocketPad"}');
  }

  void setMouseSensitivity(double value) {
    final clamped = value.clamp(0.6, 4.0);
    if (_mouseSensitivity == clamped) return;
    _mouseSensitivity = clamped;
    notifyListeners();
    _save();
  }

  void setHapticsEnabled(bool enabled) {
    if (_hapticsEnabled == enabled) return;
    _hapticsEnabled = enabled;
    addLog('Haptics ${enabled ? "enabled" : "disabled"}');
  }

  void setNaturalScroll(bool enabled) {
    if (_naturalScroll == enabled) return;
    _naturalScroll = enabled;
    addLog('Natural scroll ${enabled ? "enabled" : "disabled"}');
  }

  void setNoiseCancellation(bool enabled) {
    if (_noiseCancellation == enabled) return;
    _noiseCancellation = enabled;
    addLog('Mic noise cancellation ${enabled ? "enabled" : "disabled"}');
  }
}
