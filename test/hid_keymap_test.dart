import 'package:flutter_test/flutter_test.dart';
import 'package:pocketpad/services/hid_keymap.dart';

void main() {
  group('charToHidKey', () {
    test('maps lowercase and uppercase letters with Shift modifier', () {
      final a = charToHidKey('a');
      expect(a, isNotNull);
      expect(a!.keycode, 0x04);
      expect(a.modifier, 0);

      final upperA = charToHidKey('A');
      expect(upperA, isNotNull);
      expect(upperA!.keycode, 0x04);
      expect(upperA.modifier, HidModifiers.leftShift);
    });

    test('maps digits, symbols, and whitespace', () {
      expect(charToHidKey('1')?.keycode, 0x1E);
      expect(charToHidKey('!')?.modifier, HidModifiers.leftShift);
      expect(charToHidKey(' ')?.keycode, HidKeyCodes.space);
      expect(charToHidKey('\n')?.keycode, HidKeyCodes.enter);
      expect(charToHidKey('\t')?.keycode, HidKeyCodes.tab);
    });
  });

  group('computeTextDelta', () {
    test('handles pure append', () {
      final d = computeTextDelta('hel', 'hello');
      expect(d.backspaces, 0);
      expect(d.textToType, 'lo');
    });

    test('handles backspace and correction', () {
      final d = computeTextDelta('helo', 'hello');
      expect(d.backspaces, 1);
      expect(d.textToType, 'lo');
    });

    test('handles pure deletion', () {
      final d = computeTextDelta('hello', 'he');
      expect(d.backspaces, 3);
      expect(d.textToType, '');
    });

    test('handles identical strings', () {
      final d = computeTextDelta('same', 'same');
      expect(d.backspaces, 0);
      expect(d.textToType, '');
    });
  });
}
