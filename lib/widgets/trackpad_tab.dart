import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../services/app_settings.dart';
import '../services/input_transport.dart';
import '../theme/pocketpad_theme.dart';

class TrackpadTab extends StatefulWidget {
  final InputTransport transport;
  final AppSettings settings;
  final VoidCallback? onTripleTapKeyboard;

  const TrackpadTab({
    super.key,
    required this.transport,
    required this.settings,
    this.onTripleTapKeyboard,
  });

  @override
  State<TrackpadTab> createState() => _TrackpadTabState();
}

class _TrackpadTabState extends State<TrackpadTab> {
  int _buttonsMask = 0;

  final Map<int, Offset> _activePointers = {};
  Offset? _downPos;
  bool _movedSignificantly = false;
  int _maxPointersInGesture = 0;
  DateTime? _gestureStart;

  // Double-tap & hold to drag-select + triple-tap to switch to Keyboard
  DateTime? _lastSingleTapUp;
  int _consecutiveTaps = 0;
  bool _doubleTapDragActive = false;

  double _pendingDx = 0;
  double _pendingDy = 0;
  double _pendingWheel = 0;

  final ValueNotifier<Offset?> _reticleNotifier = ValueNotifier<Offset?>(null);
  final ValueNotifier<bool> _touchingNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<bool> _dragLockNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<String> _deltaNotifier = ValueNotifier<String>('dx: 0  dy: 0');

  @override
  void dispose() {
    _reticleNotifier.dispose();
    _touchingNotifier.dispose();
    _dragLockNotifier.dispose();
    _deltaNotifier.dispose();
    super.dispose();
  }

  int get _effectiveButtons => _buttonsMask | (_doubleTapDragActive ? 0x01 : 0);

  void _hapticLight() {
    if (widget.settings.hapticsEnabled) HapticFeedback.lightImpact();
  }

  void _hapticClick() {
    if (widget.settings.hapticsEnabled) HapticFeedback.selectionClick();
  }

  void _flushDeltas() {
    final dx = _pendingDx.truncate().clamp(-127, 127);
    final dy = _pendingDy.truncate().clamp(-127, 127);
    final wheel = _pendingWheel.truncate().clamp(-127, 127);
    if (dx == 0 && dy == 0 && wheel == 0) return;

    _pendingDx -= dx;
    _pendingDy -= dy;
    _pendingWheel -= wheel;
    _deltaNotifier.value = 'dx: $dx  dy: $dy';
    widget.transport.sendMouse(_effectiveButtons, dx, dy, wheel);
  }

  void _onPointerDown(PointerDownEvent e) {
    _activePointers[e.pointer] = e.localPosition;
    _touchingNotifier.value = true;
    _reticleNotifier.value = e.localPosition;
    if (_activePointers.length == 1) {
      _downPos = e.localPosition;
      _movedSignificantly = false;
      _maxPointersInGesture = 1;
      final now = DateTime.now();
      _gestureStart = now;

      // Double-tap & hold within 280ms engages left-button drag-select.
      if (_lastSingleTapUp != null &&
          now.difference(_lastSingleTapUp!).inMilliseconds <= 280) {
        _doubleTapDragActive = true;
        _dragLockNotifier.value = true;
        _lastSingleTapUp = null;
        _hapticLight();
        widget.transport.sendMouse(_effectiveButtons, 0, 0, 0);
      }
    } else if (_activePointers.length > _maxPointersInGesture) {
      _maxPointersInGesture = _activePointers.length;
    }
  }

  void _onPointerMove(PointerMoveEvent e) {
    final prev = _activePointers[e.pointer];
    _activePointers[e.pointer] = e.localPosition;
    if (prev == null) return;

    final delta = e.localPosition - prev;
    final dist = delta.distance;
    if (_downPos != null && (e.localPosition - _downPos!).distance > 10.0) {
      _movedSignificantly = true;
    }

    if (_activePointers.length == 1) {
      final sens = widget.settings.mouseSensitivity;
      final accel = 1.0 + (dist / 18.0).clamp(0.0, 1.4);
      _pendingDx += delta.dx * sens * accel;
      _pendingDy += delta.dy * sens * accel;
      _reticleNotifier.value = e.localPosition;
      _flushDeltas();
    } else if (_activePointers.length == 2) {
      // Natural mobile scrolling: dragging fingers up (negative dy) scrolls down (negative HID wheel).
      final dir = widget.settings.naturalScroll ? 1.0 : -1.0;
      _pendingWheel += (dir * delta.dy / 12.0);
      _flushDeltas();
    }
  }

  void _onPointerUp(PointerUpEvent e) {
    _activePointers.remove(e.pointer);
    if (_activePointers.isEmpty) {
      _flushDeltas();
      final now = DateTime.now();
      final elapsed = _gestureStart == null
          ? const Duration(seconds: 1)
          : now.difference(_gestureStart!);

      if (_doubleTapDragActive) {
        _doubleTapDragActive = false;
        _dragLockNotifier.value = false;
        _consecutiveTaps = 0;
        widget.transport.sendMouse(_effectiveButtons, 0, 0, 0);
      } else if (!_movedSignificantly && elapsed.inMilliseconds < 250) {
        if (_maxPointersInGesture == 1) {
          final withinChain = _lastSingleTapUp != null &&
              now.difference(_lastSingleTapUp!).inMilliseconds <= 320;
          _consecutiveTaps = withinChain ? _consecutiveTaps + 1 : 1;
          _lastSingleTapUp = now;

          if (_consecutiveTaps >= 3) {
            _consecutiveTaps = 0;
            _lastSingleTapUp = null;
            if (widget.settings.hapticsEnabled) HapticFeedback.mediumImpact();
            widget.onTripleTapKeyboard?.call();
          } else {
            _tapMouseButton(0x01);
          }
        } else if (_maxPointersInGesture == 2) {
          _consecutiveTaps = 0;
          _lastSingleTapUp = null;
          _tapMouseButton(0x02);
        }
      } else {
        _consecutiveTaps = 0;
        _lastSingleTapUp = null;
      }

      _pendingDx = 0;
      _pendingDy = 0;
      _pendingWheel = 0;
      _touchingNotifier.value = false;
    }
  }

  void _onPointerCancel(PointerCancelEvent e) {
    _activePointers.remove(e.pointer);
    if (_activePointers.isEmpty) {
      _flushDeltas();
      if (_doubleTapDragActive) {
        _doubleTapDragActive = false;
        _dragLockNotifier.value = false;
        widget.transport.sendMouse(_effectiveButtons, 0, 0, 0);
      }
      _touchingNotifier.value = false;
    }
  }

  Future<void> _tapMouseButton(int mask) async {
    _hapticLight();
    await widget.transport.sendMouse(_effectiveButtons | mask, 0, 0, 0);
    await Future<void>.delayed(const Duration(milliseconds: 16));
    await widget.transport.sendMouse(_effectiveButtons, 0, 0, 0);
  }

  void _setButton(int mask, bool down) {
    _hapticClick();
    setState(() {
      if (down) {
        _buttonsMask |= mask;
      } else {
        _buttonsMask &= ~mask;
      }
    });
    widget.transport.sendMouse(_effectiveButtons, 0, 0, 0);
  }

  @override
  Widget build(BuildContext context) {
    final isLandscape = MediaQuery.of(context).size.width > 580;
    return Padding(
      padding: EdgeInsets.all(isLandscape ? 10 : 12),
      child: Column(
        children: [
          // Minimalist Full-Height Precision Touch Surface (maximum thumb space)
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final center = Offset(constraints.maxWidth / 2, constraints.maxHeight / 2);
                final maxX = (constraints.maxWidth - 24.0).clamp(24.0, double.infinity);
                final maxY = (constraints.maxHeight - 24.0).clamp(24.0, double.infinity);

                return Listener(
                  onPointerDown: _onPointerDown,
                  onPointerMove: _onPointerMove,
                  onPointerUp: _onPointerUp,
                  onPointerCancel: _onPointerCancel,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: ValueListenableBuilder<bool>(
                      valueListenable: _dragLockNotifier,
                      builder: (_, dragLocked, child) {
                        return Container(
                          width: double.infinity,
                          decoration: BoxDecoration(
                            color: PocketPadColors.surfaceContainerLowest,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: dragLocked
                                  ? PocketPadColors.primaryContainer
                                  : PocketPadColors.outlineVariant,
                            ),
                          ),
                          child: child,
                        );
                      },
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: RepaintBoundary(
                              child: CustomPaint(painter: _DotGridPainter()),
                            ),
                          ),
                          // Live Touch Reticle
                          ValueListenableBuilder<Offset?>(
                            valueListenable: _reticleNotifier,
                            builder: (_, pos, _) {
                              final raw = pos ?? center;
                              final rx = raw.dx.clamp(24.0, maxX);
                              final ry = raw.dy.clamp(24.0, maxY);
                              return Positioned(
                                left: rx - 20,
                                top: ry - 20,
                                child: IgnorePointer(
                                  child: ValueListenableBuilder<bool>(
                                    valueListenable: _touchingNotifier,
                                    builder: (_, touching, _) {
                                      return Opacity(
                                        opacity: touching ? 1.0 : 0.55,
                                        child: Container(
                                          width: 40,
                                          height: 40,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: PocketPadColors.primaryContainer
                                                .withValues(alpha: 0.12),
                                            border: Border.all(
                                              color: PocketPadColors.primary
                                                  .withValues(alpha: 0.45),
                                            ),
                                          ),
                                          alignment: Alignment.center,
                                          child: Container(
                                            width: 6,
                                            height: 6,
                                            decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              color: PocketPadColors.primary,
                                            ),
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              );
                            },
                          ),
                          Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    ValueListenableBuilder<bool>(
                                      valueListenable: _dragLockNotifier,
                                      builder: (_, dragLocked, _) => Text(
                                        dragLocked ? 'DRAG SELECT' : 'HID MOUSE',
                                        style: TextStyle(
                                          fontFamily: 'monospace',
                                          fontSize: 12,
                                          fontWeight:
                                              dragLocked ? FontWeight.w600 : FontWeight.w400,
                                          color: dragLocked
                                              ? PocketPadColors.primary
                                              : PocketPadColors.outline,
                                        ),
                                      ),
                                    ),
                                    ValueListenableBuilder<String>(
                                      valueListenable: _deltaNotifier,
                                      builder: (_, text, _) => Text(
                                        text,
                                        style: TextStyle(
                                          fontFamily: 'monospace',
                                          fontSize: 12,
                                          color: PocketPadColors.outline,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                IgnorePointer(
                                  child: Wrap(
                                    alignment: WrapAlignment.center,
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: const [
                                      _GestureChip('Tap Left'),
                                      _GestureChip('2× Hold Drag'),
                                      _GestureChip('3× Tap Keyboard'),
                                      _GestureChip('2-drag Scroll'),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          SizedBox(height: isLandscape ? 8 : 10),

          // Physical L / M / R Mouse Buttons
          SizedBox(
            height: isLandscape ? 52 : 62,
            child: Row(
              children: [
                Expanded(
                  flex: 5,
                  child: _MouseButton(
                    title: 'L',
                    subtitle: 'Left',
                    active: (_buttonsMask & 0x01) != 0,
                    onDown: () => _setButton(0x01, true),
                    onUp: () => _setButton(0x01, false),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: _MouseButton(
                    title: 'M',
                    active: (_buttonsMask & 0x04) != 0,
                    isMiddle: true,
                    onDown: () => _setButton(0x04, true),
                    onUp: () => _setButton(0x04, false),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 5,
                  child: _MouseButton(
                    title: 'R',
                    subtitle: 'Right',
                    active: (_buttonsMask & 0x02) != 0,
                    onDown: () => _setButton(0x02, true),
                    onUp: () => _setButton(0x02, false),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DotGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = PocketPadColors.outline.withValues(alpha: 0.22)
      ..style = PaintingStyle.fill;
    const step = 20.0;
    for (double x = step / 2; x < size.width; x += step) {
      for (double y = step / 2; y < size.height; y += step) {
        canvas.drawCircle(Offset(x, y), 1.0, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _GestureChip extends StatelessWidget {
  final String label;
  const _GestureChip(this.label);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: PocketPadColors.surfaceContainerLow.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: PocketPadColors.outlineVariant),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w500,
          color: PocketPadColors.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _MouseButton extends StatelessWidget {
  final String title;
  final String? subtitle;
  final bool active;
  final bool isMiddle;
  final VoidCallback onDown;
  final VoidCallback onUp;

  const _MouseButton({
    required this.title,
    this.subtitle,
    required this.active,
    this.isMiddle = false,
    required this.onDown,
    required this.onUp,
  });

  @override
  Widget build(BuildContext context) {
    final bg = active
        ? PocketPadColors.primaryContainer
        : (isMiddle ? PocketPadColors.surfaceContainer : PocketPadColors.surfaceContainerHigh);
    final fg = active ? PocketPadColors.onPrimaryContainer : PocketPadColors.onSurface;
    final subFg = active ? PocketPadColors.onPrimaryContainer : PocketPadColors.outline;

    return GestureDetector(
      onTapDown: (_) => onDown(),
      onTapUp: (_) => onUp(),
      onTapCancel: onUp,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 80),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: active ? PocketPadColors.primary : PocketPadColors.outlineVariant,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              title,
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: fg),
            ),
            if (subtitle != null)
              Text(
                subtitle!,
                style: TextStyle(fontFamily: 'monospace', fontSize: 11, color: subFg),
              ),
          ],
        ),
      ),
    );
  }
}
