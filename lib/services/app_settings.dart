import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

enum DominantHand { right, left }

enum UiStyle { pocketpad, apple }

enum ControllerPreset { ps4, xbox }

/// Shared reactive app settings + local activity log, persisted atomically via
/// Android SharedPreferences so all changes survive closing and reopening the app.
class AppSettings extends ChangeNotifier {
  static const _channel = MethodChannel('com.ramenagii.pocketpad/hid');
  static const int _maxLogs = 50;

  DominantHand _dominantHand = DominantHand.right;
  UiStyle _uiStyle = UiStyle.apple;
  ControllerPreset _controllerPreset = ControllerPreset.ps4;
  bool _gamingMode = false;
  double _mouseSensitivity = 2.0;
  double _controllerSensitivity = 1.2;
  bool _hapticsEnabled = true;
  bool _naturalScroll = true;
  bool _noiseCancellation = true;
  String? _lastHostAddress;
  String? _lastHostName;
  final List<String> _logs = [];

  // Normalized (-1..1) offset tweaks for customizable controller widgets
  final Map<String, List<double>> _controllerOffsets = {
    'lStick': [0.0, 0.0],
    'rStick': [0.0, 0.0],
    'dpad': [0.0, 0.0],
    'face': [0.0, 0.0],
  };

  DominantHand get dominantHand => _dominantHand;
  bool get isLeftHanded => _dominantHand == DominantHand.left;
  UiStyle get uiStyle => _uiStyle;
  bool get isAppleStyle => _uiStyle == UiStyle.apple;
  ControllerPreset get controllerPreset => _controllerPreset;
  bool get isPs4Preset => _controllerPreset == ControllerPreset.ps4;
  bool get gamingMode => _gamingMode;
  double get mouseSensitivity => _mouseSensitivity;
  double get controllerSensitivity => _controllerSensitivity;
  bool get hapticsEnabled => _hapticsEnabled;
  bool get naturalScroll => _naturalScroll;
  bool get noiseCancellation => _noiseCancellation;
  String? get lastHostAddress => _lastHostAddress;
  String? get lastHostName => _lastHostName;
  List<String> get logs => List.unmodifiable(_logs);

  List<double> offsetFor(String key) => _controllerOffsets[key] ?? const [0.0, 0.0];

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
          (map['uiStyle'] == 'pocketpad') ? UiStyle.pocketpad : UiStyle.apple;
      _controllerPreset =
          (map['controllerPreset'] == 'xbox') ? ControllerPreset.xbox : ControllerPreset.ps4;
      _gamingMode = (map['gamingMode'] as bool?) ?? false;
      _mouseSensitivity =
          ((map['mouseSensitivity'] as num?)?.toDouble() ?? 2.0).clamp(0.6, 4.0);
      _controllerSensitivity =
          ((map['controllerSensitivity'] as num?)?.toDouble() ?? 1.2).clamp(0.4, 2.5);
      _hapticsEnabled = (map['hapticsEnabled'] as bool?) ?? true;
      _naturalScroll = (map['naturalScroll'] as bool?) ?? true;
      _noiseCancellation = (map['noiseCancellation'] as bool?) ?? true;
      _lastHostAddress = map['lastHostAddress'] as String?;
      _lastHostName = map['lastHostName'] as String?;

      final savedOffsets = map['controllerOffsets'] as Map<String, dynamic>?;
      if (savedOffsets != null) {
        for (final k in _controllerOffsets.keys) {
          final v = savedOffsets[k];
          if (v is List && v.length == 2) {
            _controllerOffsets[k] = [
              (v[0] as num).toDouble().clamp(-80.0, 80.0),
              (v[1] as num).toDouble().clamp(-80.0, 80.0),
            ];
          }
        }
      }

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
        'controllerPreset': _controllerPreset == ControllerPreset.ps4 ? 'ps4' : 'xbox',
        'gamingMode': _gamingMode,
        'mouseSensitivity': _mouseSensitivity,
        'controllerSensitivity': _controllerSensitivity,
        'hapticsEnabled': _hapticsEnabled,
        'naturalScroll': _naturalScroll,
        'noiseCancellation': _noiseCancellation,
        'lastHostAddress': _lastHostAddress,
        'lastHostName': _lastHostName,
        'controllerOffsets': _controllerOffsets,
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
    addLog('Handedness: ${hand == DominantHand.left ? "Left" : "Right"}');
  }

  void setUiStyle(UiStyle style) {
    if (_uiStyle == style) return;
    _uiStyle = style;
    addLog('UI Style: ${style == UiStyle.apple ? "Apple iOS" : "PocketPad"}');
  }

  void setControllerPreset(ControllerPreset preset) {
    if (_controllerPreset == preset) return;
    _controllerPreset = preset;
    addLog('Controller preset: ${preset == ControllerPreset.ps4 ? "PS4" : "Xbox"}');
  }

  void setGamingMode(bool enabled) {
    if (_gamingMode == enabled) return;
    _gamingMode = enabled;
    notifyListeners();
    _save();
  }

  void updateControllerOffset(String key, double dx, double dy) {
    final cur = _controllerOffsets[key] ?? [0.0, 0.0];
    _controllerOffsets[key] = [
      (cur[0] + dx).clamp(-80.0, 80.0),
      (cur[1] + dy).clamp(-80.0, 80.0),
    ];
    notifyListeners();
    _save();
  }

  void applyLayoutSuggestion(String presetName) {
    switch (presetName) {
      case 'claw':
        _controllerOffsets['lStick'] = [-12.0, 12.0];
        _controllerOffsets['dpad'] = [10.0, -14.0];
        _controllerOffsets['rStick'] = [-10.0, 14.0];
        _controllerOffsets['face'] = [12.0, -12.0];
        break;
      case 'compact':
        _controllerOffsets['lStick'] = [14.0, 0.0];
        _controllerOffsets['dpad'] = [10.0, 0.0];
        _controllerOffsets['rStick'] = [-10.0, 0.0];
        _controllerOffsets['face'] = [-14.0, 0.0];
        break;
      default: // standard
        _controllerOffsets['lStick'] = [0.0, 0.0];
        _controllerOffsets['dpad'] = [0.0, 0.0];
        _controllerOffsets['rStick'] = [0.0, 0.0];
        _controllerOffsets['face'] = [0.0, 0.0];
    }
    addLog('Controller layout: $presetName');
  }

  void setMouseSensitivity(double value) {
    final clamped = value.clamp(0.6, 4.0);
    if (_mouseSensitivity == clamped) return;
    _mouseSensitivity = clamped;
    notifyListeners();
    _save();
  }

  void setControllerSensitivity(double value) {
    final clamped = value.clamp(0.4, 2.5);
    if (_controllerSensitivity == clamped) return;
    _controllerSensitivity = clamped;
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
