import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../services/app_settings.dart';
import '../services/input_transport.dart';
import '../theme/pocketpad_theme.dart';

/// Multi-touch Game Controller supporting PS4 & Xbox presets, Gaming Mode
/// (hides app chrome), and per-control drag-to-reposition customization.
class ControllerTab extends StatefulWidget {
  final InputTransport transport;
  final AppSettings settings;

  const ControllerTab({
    super.key,
    required this.transport,
    required this.settings,
  });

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
  bool _editLayoutMode = false;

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
    if (_editLayoutMode) return;
    if (widget.settings.hapticsEnabled) HapticFeedback.lightImpact();
    final mask = 1 << bit;
    final next = down ? (_buttons | mask) : (_buttons & ~mask);
    if (next == _buttons) return;
    setState(() => _buttons = next);
    _send();
  }

  void _setHat(int hat) {
    if (_editLayoutMode) return;
    if (widget.settings.hapticsEnabled) HapticFeedback.selectionClick();
    if (_hat == hat) return;
    setState(() => _hat = hat);
    _send();
  }

  void _toggleLandscape() {
    if (widget.settings.hapticsEnabled) HapticFeedback.selectionClick();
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

  Widget _wrapEditable(String key, Widget child) {
    final off = widget.settings.offsetFor(key);
    final translated = Transform.translate(
      offset: Offset(off[0], off[1]),
      child: child,
    );
    if (!_editLayoutMode) return translated;
    return GestureDetector(
      onPanUpdate: (d) => widget.settings.updateControllerOffset(key, d.delta.dx, d.delta.dy),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: PocketPadColors.primaryContainer,
            width: 1.5,
          ),
        ),
        padding: const EdgeInsets.all(2),
        child: translated,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.of(context).size.width > 580;
    final ps4 = widget.settings.isPs4Preset;
    final gaming = widget.settings.gamingMode;

    return Padding(
      padding: EdgeInsets.all(isWide ? 8 : 14),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Shoulder triggers + Select/Share | Gaming Mode | Edit Layout | Rotate | Start/Options
          Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: _ShoulderBtn(
                      label: ps4 ? 'L2' : 'LT',
                      high: true,
                      active: (_buttons & (1 << 6)) != 0,
                      onChanged: (d) => _setButtonBit(6, d),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _ShoulderBtn(
                      label: ps4 ? 'L1' : 'LB',
                      active: (_buttons & (1 << 4)) != 0,
                      onChanged: (d) => _setButtonBit(4, d),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _ShoulderBtn(
                      label: ps4 ? 'R1' : 'RB',
                      active: (_buttons & (1 << 5)) != 0,
                      onChanged: (d) => _setButtonBit(5, d),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _ShoulderBtn(
                      label: ps4 ? 'R2' : 'RT',
                      high: true,
                      active: (_buttons & (1 << 7)) != 0,
                      onChanged: (d) => _setButtonBit(7, d),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _PillBtn(
                      label: ps4 ? 'Share' : 'Select',
                      active: (_buttons & (1 << 8)) != 0,
                      onChanged: (d) => _setButtonBit(8, d),
                    ),
                    const SizedBox(width: 8),
                    _MiniIconToggle(
                      icon: gaming ? Icons.fullscreen_exit : Icons.fullscreen,
                      active: gaming,
                      tooltip: gaming ? 'Exit Gaming Mode' : 'Gaming Mode (Hide Nav)',
                      onTap: () => widget.settings.setGamingMode(!gaming),
                    ),
                    const SizedBox(width: 8),
                    _MiniIconToggle(
                      icon: Icons.open_with,
                      active: _editLayoutMode,
                      tooltip: 'Customize Thumb Layout',
                      onTap: () => setState(() => _editLayoutMode = !_editLayoutMode),
                    ),
                    const SizedBox(width: 8),
                    _MiniIconToggle(
                      icon: _landscapeLocked
                          ? Icons.screen_lock_landscape
                          : Icons.screen_rotation,
                      active: _landscapeLocked,
                      tooltip: 'Lock Landscape',
                      onTap: _toggleLandscape,
                    ),
                    const SizedBox(width: 8),
                    _PillBtn(
                      label: ps4 ? 'Options' : 'Start',
                      active: (_buttons & (1 << 9)) != 0,
                      onChanged: (d) => _setButtonBit(9, d),
                    ),
                  ],
                ),
              ),
              if (_editLayoutMode) ...[
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      'Drag controls • Presets: ',
                      style: TextStyle(fontSize: 11, color: PocketPadColors.outline),
                    ),
                    _PresetChip('Standard', () => widget.settings.applyLayoutSuggestion('standard')),
                    const SizedBox(width: 4),
                    _PresetChip('Claw', () => widget.settings.applyLayoutSuggestion('claw')),
                    const SizedBox(width: 4),
                    _PresetChip('Compact', () => widget.settings.applyLayoutSuggestion('compact')),
                  ],
                ),
              ],
            ],
          ),

          Expanded(
            child: LayoutBuilder(
              builder: (_, constraints) {
                final landscapeSize = math.min(
                  constraints.maxHeight - 28,
                  (constraints.maxWidth - 48) / 4,
                ).clamp(96.0, 152.0);
                final portraitSize = math.min(
                  (constraints.maxHeight - 56) / 2,
                  (constraints.maxWidth - 32) / 2,
                ).clamp(100.0, 156.0);
                return isWide
                    ? _buildLandscapeDeck(landscapeSize, ps4)
                    : _buildPortraitDeck(portraitSize, ps4);
              },
            ),
          ),

          Text(
            '${ps4 ? "PS4" : "XBOX"} LAYOUT • ${gaming ? "GAMING MODE" : "HID GAMEPAD"}',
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

  Widget _buildLandscapeDeck(double size, bool ps4) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        _wrapEditable(
          'lStick',
          _AnalogStick(
            label: 'L',
            size: size,
            disabled: _editLayoutMode,
            sensitivity: widget.settings.controllerSensitivity,
            readoutNotifier: _leftReadout,
            onChanged: (x, y) {
              _lx = x;
              _ly = y;
              _leftReadout.value = 'LX: $x  LY: $y';
              _send();
            },
          ),
        ),
        _wrapEditable('dpad', _Dpad(currentHat: _hat, size: size, onHat: _setHat)),
        _wrapEditable(
          'rStick',
          _AnalogStick(
            label: 'R',
            size: size,
            disabled: _editLayoutMode,
            sensitivity: widget.settings.controllerSensitivity,
            readoutNotifier: _rightReadout,
            onChanged: (x, y) {
              _rx = x;
              _ry = y;
              _rightReadout.value = 'RX: $x  RY: $y';
              _send();
            },
          ),
        ),
        _wrapEditable(
          'face',
          _FaceButtons(buttons: _buttons, size: size, ps4: ps4, onButton: _setButtonBit),
        ),
      ],
    );
  }

  Widget _buildPortraitDeck(double size, bool ps4) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _wrapEditable(
              'lStick',
              _AnalogStick(
                label: 'L',
                size: size,
                disabled: _editLayoutMode,
                readoutNotifier: _leftReadout,
                onChanged: (x, y) {
                  _lx = x;
                  _ly = y;
                  _leftReadout.value = 'LX: $x  LY: $y';
                  _send();
                },
              ),
            ),
            _wrapEditable(
              'face',
              _FaceButtons(buttons: _buttons, size: size, ps4: ps4, onButton: _setButtonBit),
            ),
          ],
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _wrapEditable('dpad', _Dpad(currentHat: _hat, size: size, onHat: _setHat)),
            _wrapEditable(
              'rStick',
              _AnalogStick(
                label: 'R',
                size: size,
                disabled: _editLayoutMode,
                readoutNotifier: _rightReadout,
                onChanged: (x, y) {
                  _rx = x;
                  _ry = y;
                  _rightReadout.value = 'RX: $x  RY: $y';
                  _send();
                },
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _PresetChip extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const _PresetChip(this.label, this.onTap);

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: PocketPadColors.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: PocketPadColors.outlineVariant),
        ),
        child: Text(
          label,
          style: TextStyle(fontSize: 11, color: PocketPadColors.onSurface),
        ),
      ),
    );
  }
}

class _MiniIconToggle extends StatelessWidget {
  final IconData icon;
  final bool active;
  final String tooltip;
  final VoidCallback onTap;

  const _MiniIconToggle({
    required this.icon,
    required this.active,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: active
                ? PocketPadColors.primaryContainer
                : PocketPadColors.surfaceContainerHigh,
            border: Border.all(
              color: active ? PocketPadColors.primary : PocketPadColors.outlineVariant,
            ),
          ),
          child: Icon(
            icon,
            size: 17,
            color: active ? PocketPadColors.onPrimaryContainer : PocketPadColors.onSurface,
          ),
        ),
      ),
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
    // Raw Listener bypasses gesture arena so R1/L1/R2/L2 work simultaneously with analog sticks.
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (_) => onChanged(true),
      onPointerUp: (_) => onChanged(false),
      onPointerCancel: (_) => onChanged(false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 60),
        padding: const EdgeInsets.symmetric(vertical: 11),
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
            fontWeight: FontWeight.w600,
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
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (_) => onChanged(true),
      onPointerUp: (_) => onChanged(false),
      onPointerCancel: (_) => onChanged(false),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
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
  final double size;
  final bool ps4;
  final void Function(int bit, bool down) onButton;

  const _FaceButtons({
    required this.buttons,
    required this.size,
    required this.ps4,
    required this.onButton,
  });

  @override
  Widget build(BuildContext context) {
    final btnSize = (size * 0.33).clamp(34.0, 48.0);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: size,
          height: size,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned(
                top: 0,
                child: _CircleBtn(
                  ps4 ? '△' : 'Y',
                  btnSize,
                  ps4 ? const Color(0xFF34D399) : PocketPadColors.primary,
                  ps4 ? const Color(0xFF34D399) : PocketPadColors.primaryContainer,
                  PocketPadColors.onConnected,
                  (buttons & (1 << 3)) != 0,
                  (d) => onButton(3, d),
                ),
              ),
              Positioned(
                bottom: 0,
                child: _CircleBtn(
                  ps4 ? '✕' : 'A',
                  btnSize,
                  ps4 ? const Color(0xFF60A5FA) : PocketPadColors.connected,
                  ps4 ? const Color(0xFF2563EB) : PocketPadColors.connected,
                  Colors.white,
                  (buttons & (1 << (ps4 ? 1 : 0))) != 0,
                  (d) => onButton(ps4 ? 1 : 0, d),
                ),
              ),
              Positioned(
                left: 0,
                child: _CircleBtn(
                  ps4 ? '□' : 'X',
                  btnSize,
                  ps4 ? const Color(0xFFF472B6) : PocketPadColors.secondary,
                  ps4 ? const Color(0xFFDB2777) : PocketPadColors.secondaryContainer,
                  Colors.white,
                  (buttons & (1 << (ps4 ? 0 : 2))) != 0,
                  (d) => onButton(ps4 ? 0 : 2, d),
                ),
              ),
              Positioned(
                right: 0,
                child: _CircleBtn(
                  ps4 ? '○' : 'B',
                  btnSize,
                  PocketPadColors.error,
                  PocketPadColors.errorContainer,
                  PocketPadColors.onErrorContainer,
                  (buttons & (1 << (ps4 ? 2 : 1))) != 0,
                  (d) => onButton(ps4 ? 2 : 1, d),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'ACTION',
          style: TextStyle(fontFamily: 'monospace', fontSize: 11, color: PocketPadColors.outline),
        ),
      ],
    );
  }
}

class _CircleBtn extends StatelessWidget {
  final String label;
  final double diameter;
  final Color fgColor;
  final Color activeBg;
  final Color activeFg;
  final bool active;
  final ValueChanged<bool> onChanged;

  const _CircleBtn(
    this.label,
    this.diameter,
    this.fgColor,
    this.activeBg,
    this.activeFg,
    this.active,
    this.onChanged,
  );

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (_) => onChanged(true),
      onPointerUp: (_) => onChanged(false),
      onPointerCancel: (_) => onChanged(false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 60),
        width: diameter,
        height: diameter,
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
            fontSize: (diameter * 0.36).clamp(13.0, 17.0),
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
  final double size;
  final ValueChanged<int> onHat;

  const _Dpad({required this.currentHat, required this.size, required this.onHat});

  @override
  Widget build(BuildContext context) {
    final btnSize = (size * 0.29).clamp(28.0, 42.0);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: size,
          height: size,
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: PocketPadColors.surfaceContainerLowest,
            border: Border.all(color: PocketPadColors.outlineVariant),
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned(top: 0, child: _dirBtn(Icons.keyboard_arrow_up, 0, btnSize)),
              Positioned(right: 0, child: _dirBtn(Icons.keyboard_arrow_right, 2, btnSize)),
              Positioned(bottom: 0, child: _dirBtn(Icons.keyboard_arrow_down, 4, btnSize)),
              Positioned(left: 0, child: _dirBtn(Icons.keyboard_arrow_left, 6, btnSize)),
              Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: PocketPadColors.surfaceContainer,
                  border: Border.all(color: PocketPadColors.outlineVariant),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '8-WAY HAT',
          style: TextStyle(fontFamily: 'monospace', fontSize: 11, color: PocketPadColors.outline),
        ),
      ],
    );
  }

  Widget _dirBtn(IconData icon, int hatValue, double btnSize) {
    final active = currentHat == hatValue;
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (_) => onHat(hatValue),
      onPointerUp: (_) => onHat(8),
      onPointerCancel: (_) => onHat(8),
      child: Container(
        width: btnSize,
        height: btnSize,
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
  final double size;
  final bool disabled;
  final double sensitivity;
  final ValueNotifier<String> readoutNotifier;
  final void Function(int x, int y) onChanged;

  const _AnalogStick({
    required this.label,
    required this.size,
    this.disabled = false,
    this.sensitivity = 1.2,
    required this.readoutNotifier,
    required this.onChanged,
  });

  @override
  State<_AnalogStick> createState() => _AnalogStickState();
}

class _AnalogStickState extends State<_AnalogStick> {
  final ValueNotifier<Offset> _knobNotifier = ValueNotifier<Offset>(Offset.zero);
  final ValueNotifier<bool> _activeNotifier = ValueNotifier<bool>(false);
  int? _activePointer;
  int _lastNx = 0;
  int _lastNy = 0;

  @override
  void dispose() {
    _knobNotifier.dispose();
    _activeNotifier.dispose();
    super.dispose();
  }

  void _update(Offset localPos) {
    if (widget.disabled) return;
    final radius = widget.size / 2;
    final center = Offset(radius, radius);
    var delta = localPos - center;
    // Tighter throw (0.45 * radius) + responsive curve so sticks feel snappy & fast.
    final maxTravel = radius * 0.45;
    if (delta.distance > maxTravel) {
      delta = Offset.fromDirection(delta.direction, maxTravel);
    }
    _activeNotifier.value = true;
    _knobNotifier.value = delta;

    final mag = (delta.distance / maxTravel).clamp(0.0, 1.0);
    final curvedMag = mag == 0.0
        ? 0.0
        : (math.pow(mag, 0.72).toDouble() * widget.sensitivity).clamp(0.0, 1.0);
    final dir = delta.direction;
    final nx = (math.cos(dir) * curvedMag * 127).round().clamp(-127, 127);
    final ny = (math.sin(dir) * curvedMag * 127).round().clamp(-127, 127);
    if (nx != _lastNx || ny != _lastNy) {
      _lastNx = nx;
      _lastNy = ny;
      widget.onChanged(nx, ny);
    }
  }

  void _reset() {
    _activePointer = null;
    _activeNotifier.value = false;
    _knobNotifier.value = Offset.zero;
    if (_lastNx != 0 || _lastNy != 0) {
      _lastNx = 0;
      _lastNy = 0;
      widget.onChanged(0, 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (e) {
            if (widget.disabled || _activePointer != null) return;
            _activePointer = e.pointer;
            _update(e.localPosition);
          },
          onPointerMove: (e) {
            if (e.pointer == _activePointer) _update(e.localPosition);
          },
          onPointerUp: (e) {
            if (e.pointer == _activePointer) _reset();
          },
          onPointerCancel: (e) {
            if (e.pointer == _activePointer) _reset();
          },
          child: RepaintBoundary(
            child: SizedBox(
              width: widget.size,
              height: widget.size,
              child: ValueListenableBuilder<Offset>(
                valueListenable: _knobNotifier,
                builder: (_, knob, _) => CustomPaint(
                  painter: _StickPainter(
                    knobOffset: knob,
                    active: _activeNotifier.value,
                    label: widget.label,
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        ValueListenableBuilder<String>(
          valueListenable: widget.readoutNotifier,
          builder: (_, text, _) => Text(
            text,
            style: TextStyle(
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

    canvas.drawCircle(
      center,
      outerR * 0.68,
      Paint()
        ..color = PocketPadColors.outlineVariant.withValues(alpha: 0.4)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );

    final knobCenter = center + knobOffset;
    canvas.drawCircle(
      knobCenter,
      24,
      Paint()
        ..color = active
            ? PocketPadColors.primaryContainer
            : PocketPadColors.surfaceContainerHigh,
    );
    canvas.drawCircle(
      knobCenter,
      24,
      Paint()
        ..color = active ? PocketPadColors.primary : PocketPadColors.outline
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );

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
