import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../services/input_transport.dart';
import '../theme/pocketpad_theme.dart';

/// Game Controller tab matching the PocketPad Stitch UI/UX Redesign
/// (both Portrait and Landscape layouts).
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

  final ValueNotifier<String> _leftReadout = ValueNotifier<String>('LX: 0  LY: 0');
  final ValueNotifier<String> _rightReadout = ValueNotifier<String>('RX: 0  RY: 0');

  @override
  void dispose() {
    _leftReadout.dispose();
    _rightReadout.dispose();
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
    HapticFeedback.selectionClick();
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
      padding: EdgeInsets.all(isWide ? 10 : 16),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Shoulder triggers + Select / Rotate / Start
          Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: _ShoulderBtn(
                      label: 'LT',
                      high: true,
                      active: (_buttons & (1 << 6)) != 0,
                      onChanged: (d) => _setButtonBit(6, d),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _ShoulderBtn(
                      label: 'LB',
                      active: (_buttons & (1 << 4)) != 0,
                      onChanged: (d) => _setButtonBit(4, d),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _ShoulderBtn(
                      label: 'RB',
                      active: (_buttons & (1 << 5)) != 0,
                      onChanged: (d) => _setButtonBit(5, d),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _ShoulderBtn(
                      label: 'RT',
                      high: true,
                      active: (_buttons & (1 << 7)) != 0,
                      onChanged: (d) => _setButtonBit(7, d),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _PillBtn(
                    label: 'Select',
                    active: (_buttons & (1 << 8)) != 0,
                    onChanged: (d) => _setButtonBit(8, d),
                  ),
                  const SizedBox(width: 12),
                  GestureDetector(
                    onTap: _toggleLandscape,
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _landscapeLocked
                            ? PocketPadColors.primaryContainer
                            : PocketPadColors.surfaceContainerHigh,
                        border: Border.all(
                          color: _landscapeLocked
                              ? PocketPadColors.primary
                              : PocketPadColors.outlineVariant,
                        ),
                      ),
                      child: Icon(
                        _landscapeLocked ? Icons.screen_lock_landscape : Icons.screen_rotation,
                        size: 18,
                        color: _landscapeLocked
                            ? PocketPadColors.onPrimaryContainer
                            : PocketPadColors.onSurface,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  _PillBtn(
                    label: 'Start',
                    active: (_buttons & (1 << 9)) != 0,
                    onChanged: (d) => _setButtonBit(9, d),
                  ),
                ],
              ),
            ],
          ),

          Expanded(
            child: isWide ? _buildLandscapeDeck() : _buildPortraitDeck(),
          ),

          const Text(
            'HID GAMEPAD • HAPTICS ON',
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: 11,
              color: PocketPadColors.outline,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLandscapeDeck() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        _AnalogStick(
          label: 'L',
          readoutNotifier: _leftReadout,
          onChanged: (x, y) {
            _lx = x;
            _ly = y;
            _leftReadout.value = 'LX: $x  LY: $y';
            _send();
          },
        ),
        _Dpad(currentHat: _hat, onHat: _setHat),
        _AnalogStick(
          label: 'R',
          readoutNotifier: _rightReadout,
          onChanged: (x, y) {
            _rx = x;
            _ry = y;
            _rightReadout.value = 'RX: $x  RY: $y';
            _send();
          },
        ),
        _FaceButtons(buttons: _buttons, onButton: _setButtonBit),
      ],
    );
  }

  Widget _buildPortraitDeck() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _AnalogStick(
              label: 'L',
              readoutNotifier: _leftReadout,
              onChanged: (x, y) {
                _lx = x;
                _ly = y;
                _leftReadout.value = 'LX: $x  LY: $y';
                _send();
              },
            ),
            _FaceButtons(buttons: _buttons, onButton: _setButtonBit),
          ],
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _Dpad(currentHat: _hat, onHat: _setHat),
            _AnalogStick(
              label: 'R',
              readoutNotifier: _rightReadout,
              onChanged: (x, y) {
                _rx = x;
                _ry = y;
                _rightReadout.value = 'RX: $x  RY: $y';
                _send();
              },
            ),
          ],
        ),
      ],
    );
  }
}

class _ShoulderBtn extends StatelessWidget {
  final String label;
  final bool high;
  final bool active;
  final ValueChanged<bool> onChanged;

  const _ShoulderBtn({
    required this.label,
    this.high = false,
    required this.active,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final bg = active
        ? PocketPadColors.primaryContainer
        : (high ? PocketPadColors.surfaceContainerHigh : PocketPadColors.surfaceContainer);
    final fg = active ? PocketPadColors.onPrimaryContainer : PocketPadColors.onSurface;
    return GestureDetector(
      onTapDown: (_) => onChanged(true),
      onTapUp: (_) => onChanged(false),
      onTapCancel: () => onChanged(false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 80),
        padding: const EdgeInsets.symmetric(vertical: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: active ? PocketPadColors.primary : PocketPadColors.outlineVariant,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: 'monospace',
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: fg,
          ),
        ),
      ),
    );
  }
}

class _PillBtn extends StatelessWidget {
  final String label;
  final bool active;
  final ValueChanged<bool> onChanged;

  const _PillBtn({
    required this.label,
    required this.active,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => onChanged(true),
      onTapUp: (_) => onChanged(false),
      onTapCancel: () => onChanged(false),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: active
              ? PocketPadColors.primaryContainer
              : PocketPadColors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: active ? PocketPadColors.primary : PocketPadColors.outlineVariant,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: active
                ? PocketPadColors.onPrimaryContainer
                : PocketPadColors.onSurfaceVariant,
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
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 140,
          height: 140,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned(
                top: 0,
                child: _CircleBtn(
                  'Y',
                  PocketPadColors.primary,
                  PocketPadColors.primaryContainer,
                  PocketPadColors.onPrimaryContainer,
                  (buttons & (1 << 3)) != 0,
                  (d) => onButton(3, d),
                ),
              ),
              Positioned(
                bottom: 0,
                child: _CircleBtn(
                  'A',
                  PocketPadColors.connected,
                  PocketPadColors.connected,
                  PocketPadColors.onConnected,
                  (buttons & (1 << 0)) != 0,
                  (d) => onButton(0, d),
                ),
              ),
              Positioned(
                left: 0,
                child: _CircleBtn(
                  'X',
                  PocketPadColors.secondary,
                  PocketPadColors.secondaryContainer,
                  PocketPadColors.onSecondaryContainer,
                  (buttons & (1 << 2)) != 0,
                  (d) => onButton(2, d),
                ),
              ),
              Positioned(
                right: 0,
                child: _CircleBtn(
                  'B',
                  PocketPadColors.error,
                  PocketPadColors.errorContainer,
                  PocketPadColors.onErrorContainer,
                  (buttons & (1 << 1)) != 0,
                  (d) => onButton(1, d),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'ACTION',
          style: TextStyle(fontFamily: 'monospace', fontSize: 11, color: PocketPadColors.outline),
        ),
      ],
    );
  }
}

class _CircleBtn extends StatelessWidget {
  final String label;
  final Color fgColor;
  final Color activeBg;
  final Color activeFg;
  final bool active;
  final ValueChanged<bool> onChanged;

  const _CircleBtn(
    this.label,
    this.fgColor,
    this.activeBg,
    this.activeFg,
    this.active,
    this.onChanged,
  );

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => onChanged(true),
      onTapUp: (_) => onChanged(false),
      onTapCancel: () => onChanged(false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 80),
        width: 46,
        height: 46,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: active ? activeBg : PocketPadColors.surfaceContainerHigh,
          border: Border.all(
            color: active ? fgColor : PocketPadColors.outlineVariant,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: active ? activeFg : fgColor,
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
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 140,
          height: 140,
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: PocketPadColors.surfaceContainerLowest,
            border: Border.all(color: PocketPadColors.outlineVariant),
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned(top: 0, child: _dirBtn(Icons.keyboard_arrow_up, 0)),
              Positioned(right: 0, child: _dirBtn(Icons.keyboard_arrow_right, 2)),
              Positioned(bottom: 0, child: _dirBtn(Icons.keyboard_arrow_down, 4)),
              Positioned(left: 0, child: _dirBtn(Icons.keyboard_arrow_left, 6)),
              Container(
                width: 16,
                height: 16,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: PocketPadColors.surfaceContainer,
                  border: Border.all(color: PocketPadColors.outlineVariant),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          '8-WAY HAT',
          style: TextStyle(fontFamily: 'monospace', fontSize: 11, color: PocketPadColors.outline),
        ),
      ],
    );
  }

  Widget _dirBtn(IconData icon, int hatValue) {
    final active = currentHat == hatValue;
    return GestureDetector(
      onTapDown: (_) => onHat(hatValue),
      onTapUp: (_) => onHat(8),
      onTapCancel: () => onHat(8),
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: active
              ? PocketPadColors.primaryContainer
              : PocketPadColors.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: active ? PocketPadColors.primary : PocketPadColors.outlineVariant,
          ),
        ),
        child: Icon(
          icon,
          size: 18,
          color: active ? PocketPadColors.onPrimaryContainer : PocketPadColors.onSurface,
        ),
      ),
    );
  }
}

class _AnalogStick extends StatefulWidget {
  final String label;
  final ValueNotifier<String> readoutNotifier;
  final void Function(int x, int y) onChanged;

  const _AnalogStick({
    required this.label,
    required this.readoutNotifier,
    required this.onChanged,
  });

  @override
  State<_AnalogStick> createState() => _AnalogStickState();
}

class _AnalogStickState extends State<_AnalogStick> {
  static const double _radius = 70;
  Offset _knob = Offset.zero;
  bool _active = false;

  void _update(Offset localPos) {
    final center = const Offset(_radius, _radius);
    var delta = localPos - center;
    const maxTravel = _radius - 28;
    if (delta.distance > maxTravel) {
      delta = Offset.fromDirection(delta.direction, maxTravel);
    }
    setState(() {
      _active = true;
      _knob = delta;
    });
    final nx = ((delta.dx / maxTravel) * 127).round().clamp(-127, 127);
    final ny = ((delta.dy / maxTravel) * 127).round().clamp(-127, 127);
    widget.onChanged(nx, ny);
  }

  void _reset() {
    setState(() {
      _active = false;
      _knob = Offset.zero;
    });
    widget.onChanged(0, 0);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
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
                active: _active,
                label: widget.label,
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        ValueListenableBuilder<String>(
          valueListenable: widget.readoutNotifier,
          builder: (_, text, _) => Text(
            text,
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 11,
              color: PocketPadColors.outline,
            ),
          ),
        ),
      ],
    );
  }
}

class _StickPainter extends CustomPainter {
  final Offset knobOffset;
  final bool active;
  final String label;

  _StickPainter({
    required this.knobOffset,
    required this.active,
    required this.label,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final outerR = math.min(size.width, size.height) / 2;

    // Outer recessed well
    canvas.drawCircle(
      center,
      outerR,
      Paint()..color = PocketPadColors.surfaceContainerLowest,
    );
    canvas.drawCircle(
      center,
      outerR,
      Paint()
        ..color = PocketPadColors.outlineVariant
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );

    // Subtle inner guide ring
    canvas.drawCircle(
      center,
      outerR * 0.68,
      Paint()
        ..color = PocketPadColors.outlineVariant.withValues(alpha: 0.4)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );

    // Tactile knob
    final knobCenter = center + knobOffset;
    canvas.drawCircle(
      knobCenter,
      26,
      Paint()
        ..color = active
            ? PocketPadColors.primaryContainer
            : PocketPadColors.surfaceContainerHigh,
    );
    canvas.drawCircle(
      knobCenter,
      26,
      Paint()
        ..color = active ? PocketPadColors.primary : PocketPadColors.outline
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );

    // Label ("L" / "R")
    final tp = TextPainter(
      text: TextSpan(
        text: label,
        style: TextStyle(
          fontFamily: 'monospace',
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: active
              ? PocketPadColors.onPrimaryContainer
              : PocketPadColors.onSurfaceVariant,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, knobCenter - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  bool shouldRepaint(covariant _StickPainter oldDelegate) =>
      oldDelegate.knobOffset != knobOffset || oldDelegate.active != active;
}
