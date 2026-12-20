import 'package:flutter/foundation.dart';

enum DominantHand { right, left }

/// Shared reactive app settings for handedness, trackpad sensitivity, and haptics.
class AppSettings extends ChangeNotifier {
  DominantHand _dominantHand = DominantHand.right;
  double _mouseSensitivity = 2.0;
  bool _hapticsEnabled = true;
  bool _naturalScroll = true;
  bool _noiseCancellation = true;

  DominantHand get dominantHand => _dominantHand;
  bool get isLeftHanded => _dominantHand == DominantHand.left;
  double get mouseSensitivity => _mouseSensitivity;
  bool get hapticsEnabled => _hapticsEnabled;
  bool get naturalScroll => _naturalScroll;
  bool get noiseCancellation => _noiseCancellation;

  void setDominantHand(DominantHand hand) {
    if (_dominantHand == hand) return;
    _dominantHand = hand;
    notifyListeners();
  }

  void setMouseSensitivity(double value) {
    final clamped = value.clamp(0.6, 4.0);
    if (_mouseSensitivity == clamped) return;
    _mouseSensitivity = clamped;
    notifyListeners();
  }

  void setHapticsEnabled(bool enabled) {
    if (_hapticsEnabled == enabled) return;
    _hapticsEnabled = enabled;
    notifyListeners();
  }

  void setNaturalScroll(bool enabled) {
    if (_naturalScroll == enabled) return;
    _naturalScroll = enabled;
    notifyListeners();
  }

  void setNoiseCancellation(bool enabled) {
    if (_noiseCancellation == enabled) return;
    _noiseCancellation = enabled;
    notifyListeners();
  }
}
