import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../services/input_transport.dart';
import '../theme/pocketpad_theme.dart';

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

  Offset? _reticlePos;
  bool _touching = false;
  int _lastDx = 0;
  int _lastDy = 0;

  void _onPointerDown(PointerDownEvent e) {
    _activePointers[e.pointer] = e.localPosition;
    setState(() {
      _touching = true;
      _reticlePos = e.localPosition;
    });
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
        setState(() {
          _reticlePos = e.localPosition;
          _lastDx = dx;
          _lastDy = dy;
        });
        widget.transport.sendMouse(_buttonsMask, dx, dy, 0);
      } else {
        setState(() => _reticlePos = e.localPosition);
      }
    } else if (_activePointers.length == 2) {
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
      setState(() => _touching = false);
    }
  }

  void _onPointerCancel(PointerCancelEvent e) {
    _activePointers.remove(e.pointer);
    if (_activePointers.isEmpty) {
      setState(() => _touching = false);
    }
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
    final isLandscape = MediaQuery.of(context).size.width > 580;
    return Padding(
      padding: EdgeInsets.all(isLandscape ? 10 : 16),
      child: Column(
        children: [
          // Sensitivity Control
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: PocketPadColors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: PocketPadColors.outlineVariant),
            ),
            child: Row(
              children: [
                const Icon(Icons.speed, size: 18, color: PocketPadColors.onSurfaceVariant),
                const SizedBox(width: 8),
                const Text(
                  'Speed',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: PocketPadColors.onSurfaceVariant,
                  ),
                ),
                Expanded(
                  child: Slider(
                    value: _sensitivity,
                    min: 0.6,
                    max: 3.2,
                    divisions: 26,
                    onChanged: (v) => setState(() => _sensitivity = v),
                  ),
                ),
                Text(
                  '${_sensitivity.toStringAsFixed(1)}x',
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: PocketPadColors.primary,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: isLandscape ? 8 : 12),

          // Precision Touch Surface with Dot Grid & Live Reticle
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final center = Offset(constraints.maxWidth / 2, constraints.maxHeight / 2);
                final raw = _reticlePos ?? center;
                final rx = raw.dx.clamp(24.0, (constraints.maxWidth - 24.0).clamp(24.0, double.infinity));
                final ry = raw.dy.clamp(24.0, (constraints.maxHeight - 24.0).clamp(24.0, double.infinity));

                return Listener(
                  onPointerDown: _onPointerDown,
                  onPointerMove: _onPointerMove,
                  onPointerUp: _onPointerUp,
                  onPointerCancel: _onPointerCancel,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: Container(
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: PocketPadColors.surfaceContainerLowest,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: PocketPadColors.outlineVariant),
                      ),
                      child: Stack(
                        children: [
                          Positioned.fill(child: CustomPaint(painter: _DotGridPainter())),
                          // Live Touch Reticle
                          Positioned(
                            left: rx - 20,
                            top: ry - 20,
                            child: IgnorePointer(
                              child: AnimatedOpacity(
                                duration: const Duration(milliseconds: 80),
                                opacity: _touching ? 1.0 : 0.6,
                                child: Container(
                                  width: 40,
                                  height: 40,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: PocketPadColors.primaryContainer.withValues(alpha: 0.12),
                                    border: Border.all(
                                      color: PocketPadColors.primary.withValues(alpha: 0.45),
                                    ),
                                  ),
                                  alignment: Alignment.center,
                                  child: Container(
                                    width: 6,
                                    height: 6,
                                    decoration: const BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: PocketPadColors.primary,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    const Text(
                                      'HID MOUSE',
                                      style: TextStyle(
                                        fontFamily: 'monospace',
                                        fontSize: 12,
                                        color: PocketPadColors.outline,
                                      ),
                                    ),
                                    Text(
                                      'dx: $_lastDx  dy: $_lastDy',
                                      style: const TextStyle(
                                        fontFamily: 'monospace',
                                        fontSize: 12,
                                        color: PocketPadColors.outline,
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
                                      _GestureChip('1-finger Move'),
                                      _GestureChip('Tap Left'),
                                      _GestureChip('2-tap Right'),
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
          SizedBox(height: isLandscape ? 8 : 12),

          // Physical L / M / R Mouse Buttons
          SizedBox(
            height: isLandscape ? 54 : 68,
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
        style: const TextStyle(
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
