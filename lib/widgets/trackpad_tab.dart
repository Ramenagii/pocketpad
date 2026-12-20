import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../services/input_transport.dart';

class TrackpadTab extends StatefulWidget {
  final InputTransport transport;

  const TrackpadTab({super.key, required this.transport});

  @override
  State<TrackpadTab> createState() => _TrackpadTabState();
}

class _TrackpadTabState extends State<TrackpadTab> {
  double _sensitivity = 1.6;
  int _buttonsMask = 0;

  final Map<int, Offset> _activePointers = {};
  bool _movedSignificantly = false;
  int _maxPointersInGesture = 0;
  DateTime? _gestureStart;
  double _accumX = 0;
  double _accumY = 0;
  double _accumWheel = 0;

  void _onPointerDown(PointerDownEvent e) {
    _activePointers[e.pointer] = e.localPosition;
    if (_activePointers.length == 1) {
      _movedSignificantly = false;
      _maxPointersInGesture = 1;
      _gestureStart = DateTime.now();
    } else if (_activePointers.length > _maxPointersInGesture) {
      _maxPointersInGesture = _activePointers.length;
    }
  }

  void _onPointerMove(PointerMoveEvent e) {
    final prev = _activePointers[e.pointer];
    _activePointers[e.pointer] = e.localPosition;
    if (prev == null) return;

    final delta = e.localPosition - prev;
    if (delta.distance > 1.5) {
      _movedSignificantly = true;
    }

    if (_activePointers.length == 1) {
      _accumX += delta.dx * _sensitivity;
      _accumY += delta.dy * _sensitivity;
      final dx = _accumX.truncate();
      final dy = _accumY.truncate();
      if (dx != 0 || dy != 0) {
        _accumX -= dx;
        _accumY -= dy;
        widget.transport.sendMouse(_buttonsMask, dx, dy, 0);
      }
    } else if (_activePointers.length == 2) {
      // Two-finger vertical drag -> scroll wheel
      _accumWheel += (-delta.dy / 14.0);
      final wheel = _accumWheel.truncate();
      if (wheel != 0) {
        _accumWheel -= wheel;
        widget.transport.sendMouse(_buttonsMask, 0, 0, wheel);
      }
    }
  }

  void _onPointerUp(PointerUpEvent e) {
    _activePointers.remove(e.pointer);
    if (_activePointers.isEmpty) {
      final elapsed = _gestureStart == null
          ? const Duration(seconds: 1)
          : DateTime.now().difference(_gestureStart!);
      if (!_movedSignificantly && elapsed.inMilliseconds < 250) {
        if (_maxPointersInGesture == 1) {
          _tapMouseButton(0x01);
        } else if (_maxPointersInGesture == 2) {
          _tapMouseButton(0x02);
        }
      }
      _accumX = 0;
      _accumY = 0;
      _accumWheel = 0;
    }
  }

  void _onPointerCancel(PointerCancelEvent e) {
    _activePointers.remove(e.pointer);
  }

  Future<void> _tapMouseButton(int mask) async {
    HapticFeedback.lightImpact();
    await widget.transport.sendMouse(_buttonsMask | mask, 0, 0, 0);
    await Future<void>.delayed(const Duration(milliseconds: 25));
    await widget.transport.sendMouse(_buttonsMask, 0, 0, 0);
  }

  void _setButton(int mask, bool down) {
    HapticFeedback.selectionClick();
    setState(() {
      if (down) {
        _buttonsMask |= mask;
      } else {
        _buttonsMask &= ~mask;
      }
    });
    widget.transport.sendMouse(_buttonsMask, 0, 0, 0);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          Row(
            children: [
              const Icon(Icons.speed, size: 18),
              const SizedBox(width: 8),
              Text('Sensitivity (${_sensitivity.toStringAsFixed(1)}x)'),
              Expanded(
                child: Slider(
                  value: _sensitivity,
                  min: 0.5,
                  max: 4.0,
                  divisions: 14,
                  onChanged: (v) => setState(() => _sensitivity = v),
                ),
              ),
            ],
          ),
          Expanded(
            child: Listener(
              onPointerDown: _onPointerDown,
              onPointerMove: _onPointerMove,
              onPointerUp: _onPointerUp,
              onPointerCancel: _onPointerCancel,
              child: Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHighest.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: cs.outlineVariant),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.touch_app, size: 42, color: cs.primary.withValues(alpha: 0.7)),
                    const SizedBox(height: 10),
                    Text(
                      '1-finger move & tap = Left Click\n2-finger tap = Right Click  |  2-finger drag = Scroll',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: cs.onSurfaceVariant,
                          ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 56,
            child: Row(
              children: [
                Expanded(
                  flex: 3,
                  child: _MouseButton(
                    label: 'Left Click',
                    active: (_buttonsMask & 0x01) != 0,
                    onDown: () => _setButton(0x01, true),
                    onUp: () => _setButton(0x01, false),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: _MouseButton(
                    label: 'Mid',
                    active: (_buttonsMask & 0x04) != 0,
                    onDown: () => _setButton(0x04, true),
                    onUp: () => _setButton(0x04, false),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 3,
                  child: _MouseButton(
                    label: 'Right Click',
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

class _MouseButton extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onDown;
  final VoidCallback onUp;

  const _MouseButton({
    required this.label,
    required this.active,
    required this.onDown,
    required this.onUp,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return GestureDetector(
      onTapDown: (_) => onDown(),
      onTapUp: (_) => onUp(),
      onTapCancel: onUp,
      child: Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? cs.primaryContainer : cs.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: active ? cs.primary : cs.outlineVariant,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontWeight: FontWeight.w600,
            color: active ? cs.onPrimaryContainer : cs.onSurface,
          ),
        ),
      ),
    );
  }
}
