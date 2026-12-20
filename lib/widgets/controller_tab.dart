import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../services/input_transport.dart';

/// Dual-stick Bluetooth HID Gamepad with D-pad (Hat Switch), A/B/X/Y,
/// LB/RB/LT/RT, and Start/Select.
class ControllerTab extends StatefulWidget {
  final InputTransport transport;

  const ControllerTab({super.key, required this.transport});

  @override
  State<ControllerTab> createState() => _ControllerTabState();
}

class _ControllerTabState extends State<ControllerTab> {
  int _buttons = 0;
  int _hat = 8; // 8 = neutral
  int _lx = 0;
  int _ly = 0;
  int _rx = 0;
  int _ry = 0;
  bool _landscapeLocked = false;

  @override
  void dispose() {
    if (_landscapeLocked) {
      SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    }
    super.dispose();
  }

  void _send() {
    widget.transport.sendGamepad(_buttons, _hat, _lx, _ly, _rx, _ry);
  }

  void _setButtonBit(int bit, bool down) {
    HapticFeedback.lightImpact();
    final mask = 1 << bit;
    setState(() {
      if (down) {
        _buttons |= mask;
      } else {
        _buttons &= ~mask;
      }
    });
    _send();
  }

  void _setHat(int hat) {
    HapticFeedback.selectionClick();
    setState(() => _hat = hat);
    _send();
  }

  void _toggleLandscape() {
    setState(() => _landscapeLocked = !_landscapeLocked);
    if (_landscapeLocked) {
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    } else {
      SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.of(context).size.width > 580;
    return Padding(
      padding: const EdgeInsets.all(10),
      child: Column(
        children: [
          // Top shoulder triggers + Start/Select + Rotate
          Row(
            children: [
              _PadButton(
                label: 'LT',
                active: (_buttons & (1 << 6)) != 0,
                onChanged: (d) => _setButtonBit(6, d),
              ),
              const SizedBox(width: 6),
              _PadButton(
                label: 'LB',
                active: (_buttons & (1 << 4)) != 0,
                onChanged: (d) => _setButtonBit(4, d),
              ),
              const Spacer(),
              _PadButton(
                label: 'Select',
                active: (_buttons & (1 << 8)) != 0,
                onChanged: (d) => _setButtonBit(8, d),
              ),
              const SizedBox(width: 6),
              IconButton(
                tooltip: _landscapeLocked ? 'Unlock Orientation' : 'Lock Landscape',
                onPressed: _toggleLandscape,
                icon: Icon(_landscapeLocked ? Icons.screen_lock_landscape : Icons.screen_rotation),
              ),
              const SizedBox(width: 6),
              _PadButton(
                label: 'Start',
                active: (_buttons & (1 << 9)) != 0,
                onChanged: (d) => _setButtonBit(9, d),
              ),
              const Spacer(),
              _PadButton(
                label: 'RB',
                active: (_buttons & (1 << 5)) != 0,
                onChanged: (d) => _setButtonBit(5, d),
              ),
              const SizedBox(width: 6),
              _PadButton(
                label: 'RT',
                active: (_buttons & (1 << 7)) != 0,
                onChanged: (d) => _setButtonBit(7, d),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Expanded(
            child: isWide ? _buildLandscapeBody() : _buildPortraitBody(),
          ),
        ],
      ),
    );
  }

  Widget _buildLandscapeBody() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        _AnalogStick(
          label: 'L',
          onChanged: (x, y) {
            _lx = x;
            _ly = y;
            _send();
          },
        ),
        _Dpad(currentHat: _hat, onHat: _setHat),
        _AnalogStick(
          label: 'R',
          onChanged: (x, y) {
            _rx = x;
            _ry = y;
            _send();
          },
        ),
        _FaceButtons(buttons: _buttons, onButton: _setButtonBit),
      ],
    );
  }

  Widget _buildPortraitBody() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _Dpad(currentHat: _hat, onHat: _setHat),
            _FaceButtons(buttons: _buttons, onButton: _setButtonBit),
          ],
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _AnalogStick(
              label: 'L',
              onChanged: (x, y) {
                _lx = x;
                _ly = y;
                _send();
              },
            ),
            _AnalogStick(
              label: 'R',
              onChanged: (x, y) {
                _rx = x;
                _ry = y;
                _send();
              },
            ),
          ],
        ),
      ],
    );
  }
}

class _PadButton extends StatelessWidget {
  final String label;
  final bool active;
  final ValueChanged<bool> onChanged;

  const _PadButton({
    required this.label,
    required this.active,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return GestureDetector(
      onTapDown: (_) => onChanged(true),
      onTapUp: (_) => onChanged(false),
      onTapCancel: () => onChanged(false),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: active ? cs.primary : cs.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: active ? cs.primary : cs.outlineVariant),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 12,
            color: active ? cs.onPrimary : cs.onSurface,
          ),
        ),
      ),
    );
  }
}

class _FaceButtons extends StatelessWidget {
  final int buttons;
  final void Function(int bit, bool down) onButton;

  const _FaceButtons({required this.buttons, required this.onButton});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 150,
      height: 150,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            top: 0,
            child: _CircleBtn('Y', Colors.amber, (buttons & (1 << 3)) != 0, (d) => onButton(3, d)),
          ),
          Positioned(
            bottom: 0,
            child: _CircleBtn('A', Colors.green, (buttons & (1 << 0)) != 0, (d) => onButton(0, d)),
          ),
          Positioned(
            left: 0,
            child: _CircleBtn('X', Colors.blue, (buttons & (1 << 2)) != 0, (d) => onButton(2, d)),
          ),
          Positioned(
            right: 0,
            child: _CircleBtn('B', Colors.red, (buttons & (1 << 1)) != 0, (d) => onButton(1, d)),
          ),
        ],
      ),
    );
  }
}

class _CircleBtn extends StatelessWidget {
  final String label;
  final Color color;
  final bool active;
  final ValueChanged<bool> onChanged;

  const _CircleBtn(this.label, this.color, this.active, this.onChanged);

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => onChanged(true),
      onTapUp: (_) => onChanged(false),
      onTapCancel: () => onChanged(false),
      child: Container(
        width: 48,
        height: 48,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: active ? color : color.withValues(alpha: 0.25),
          border: Border.all(color: color, width: 2),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: active ? Colors.white : color,
          ),
        ),
      ),
    );
  }
}

class _Dpad extends StatelessWidget {
  final int currentHat;
  final ValueChanged<int> onHat;

  const _Dpad({required this.currentHat, required this.onHat});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 140,
      height: 140,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(top: 0, child: _dirBtn(Icons.arrow_drop_up, 0)),
          Positioned(right: 0, child: _dirBtn(Icons.arrow_right, 2)),
          Positioned(bottom: 0, child: _dirBtn(Icons.arrow_drop_down, 4)),
          Positioned(left: 0, child: _dirBtn(Icons.arrow_left, 6)),
        ],
      ),
    );
  }

  Widget _dirBtn(IconData icon, int hatValue) {
    final active = currentHat == hatValue;
    return GestureDetector(
      onTapDown: (_) => onHat(hatValue),
      onTapUp: (_) => onHat(8),
      onTapCancel: () => onHat(8),
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: active ? Colors.blueGrey : Colors.blueGrey.withValues(alpha: 0.25),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon),
      ),
    );
  }
}

class _AnalogStick extends StatefulWidget {
  final String label;
  final void Function(int x, int y) onChanged;

  const _AnalogStick({required this.label, required this.onChanged});

  @override
  State<_AnalogStick> createState() => _AnalogStickState();
}

class _AnalogStickState extends State<_AnalogStick> {
  static const double _radius = 58;
  Offset _knob = Offset.zero;

  void _update(Offset localPos) {
    final center = const Offset(_radius, _radius);
    var delta = localPos - center;
    final dist = delta.distance;
    if (dist > _radius - 16) {
      delta = Offset.fromDirection(delta.direction, _radius - 16);
    }
    setState(() => _knob = delta);
    final maxTravel = _radius - 16;
    final nx = ((delta.dx / maxTravel) * 127).round().clamp(-127, 127);
    final ny = ((delta.dy / maxTravel) * 127).round().clamp(-127, 127);
    widget.onChanged(nx, ny);
  }

  void _reset() {
    setState(() => _knob = Offset.zero);
    widget.onChanged(0, 0);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return GestureDetector(
      onPanStart: (d) => _update(d.localPosition),
      onPanUpdate: (d) => _update(d.localPosition),
      onPanEnd: (_) => _reset(),
      onPanCancel: _reset,
      child: SizedBox(
        width: _radius * 2,
        height: _radius * 2,
        child: CustomPaint(
          painter: _StickPainter(
            knobOffset: _knob,
            ringColor: cs.outlineVariant,
            knobColor: cs.primary,
            label: widget.label,
            maxTravel: _radius - 16,
          ),
        ),
      ),
    );
  }
}

class _StickPainter extends CustomPainter {
  final Offset knobOffset;
  final Color ringColor;
  final Color knobColor;
  final String label;
  final double maxTravel;

  _StickPainter({
    required this.knobOffset,
    required this.ringColor,
    required this.knobColor,
    required this.label,
    required this.maxTravel,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final outerPaint = Paint()
      ..color = ringColor.withValues(alpha: 0.45)
      ..style = PaintingStyle.fill;
    final borderPaint = Paint()
      ..color = ringColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawCircle(center, math.min(size.width, size.height) / 2, outerPaint);
    canvas.drawCircle(center, math.min(size.width, size.height) / 2, borderPaint);

    final knobCenter = center + knobOffset;
    final knobPaint = Paint()..color = knobColor;
    canvas.drawCircle(knobCenter, 22, knobPaint);
  }

  @override
  bool shouldRepaint(covariant _StickPainter oldDelegate) =>
      oldDelegate.knobOffset != knobOffset ||
      oldDelegate.ringColor != ringColor ||
      oldDelegate.knobColor != knobColor;
}
