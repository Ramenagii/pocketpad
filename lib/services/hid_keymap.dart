/// USB HID Keyboard Usage IDs and modifier bitmasks (US QWERTY layout).
class HidKey {
  final int modifier;
  final int keycode;

  const HidKey(this.keycode, [this.modifier = 0]);
}

class HidModifiers {
  static const int leftCtrl = 0x01;
  static const int leftShift = 0x02;
  static const int leftAlt = 0x04;
  static const int leftGui = 0x08;
}

class HidKeyCodes {
  static const int enter = 0x28;
  static const int escape = 0x29;
  static const int backspace = 0x2A;
  static const int tab = 0x2B;
  static const int space = 0x2C;
  static const int capsLock = 0x39;
  static const int f1 = 0x3A;
  static const int printScreen = 0x46;
  static const int insert = 0x49;
  static const int home = 0x4A;
  static const int pageUp = 0x4B;
  static const int delete = 0x4C;
  static const int end = 0x4D;
  static const int pageDown = 0x4E;
  static const int rightArrow = 0x4F;
  static const int leftArrow = 0x50;
  static const int downArrow = 0x51;
  static const int upArrow = 0x52;
}

class TextDelta {
  final int backspaces;
  final String textToType;

  const TextDelta(this.backspaces, this.textToType);
}

/// Computes the minimal number of backspaces + appended characters to transform
/// [previous] into [current] (used for both IME soft-keyboard and live voice dictation).
TextDelta computeTextDelta(String previous, String current) {
  int prefixLen = 0;
  final minLen = previous.length < current.length ? previous.length : current.length;
  while (prefixLen < minLen && previous.codeUnitAt(prefixLen) == current.codeUnitAt(prefixLen)) {
    prefixLen++;
  }
  final backspaces = previous.length - prefixLen;
  final textToType = current.substring(prefixLen);
  return TextDelta(backspaces, textToType);
}

const Map<String, HidKey> _asciiToHid = {
  'a': HidKey(0x04), 'b': HidKey(0x05), 'c': HidKey(0x06), 'd': HidKey(0x07),
  'e': HidKey(0x08), 'f': HidKey(0x09), 'g': HidKey(0x0A), 'h': HidKey(0x0B),
  'i': HidKey(0x0C), 'j': HidKey(0x0D), 'k': HidKey(0x0E), 'l': HidKey(0x0F),
  'm': HidKey(0x10), 'n': HidKey(0x11), 'o': HidKey(0x12), 'p': HidKey(0x13),
  'q': HidKey(0x14), 'r': HidKey(0x15), 's': HidKey(0x16), 't': HidKey(0x17),
  'u': HidKey(0x18), 'v': HidKey(0x19), 'w': HidKey(0x1A), 'x': HidKey(0x1B),
  'y': HidKey(0x1C), 'z': HidKey(0x1D),
  'A': HidKey(0x04, HidModifiers.leftShift), 'B': HidKey(0x05, HidModifiers.leftShift),
  'C': HidKey(0x06, HidModifiers.leftShift), 'D': HidKey(0x07, HidModifiers.leftShift),
  'E': HidKey(0x08, HidModifiers.leftShift), 'F': HidKey(0x09, HidModifiers.leftShift),
  'G': HidKey(0x0A, HidModifiers.leftShift), 'H': HidKey(0x0B, HidModifiers.leftShift),
  'I': HidKey(0x0C, HidModifiers.leftShift), 'J': HidKey(0x0D, HidModifiers.leftShift),
  'K': HidKey(0x0E, HidModifiers.leftShift), 'L': HidKey(0x0F, HidModifiers.leftShift),
  'M': HidKey(0x10, HidModifiers.leftShift), 'N': HidKey(0x11, HidModifiers.leftShift),
  'O': HidKey(0x12, HidModifiers.leftShift), 'P': HidKey(0x13, HidModifiers.leftShift),
  'Q': HidKey(0x14, HidModifiers.leftShift), 'R': HidKey(0x15, HidModifiers.leftShift),
  'S': HidKey(0x16, HidModifiers.leftShift), 'T': HidKey(0x17, HidModifiers.leftShift),
  'U': HidKey(0x18, HidModifiers.leftShift), 'V': HidKey(0x19, HidModifiers.leftShift),
  'W': HidKey(0x1A, HidModifiers.leftShift), 'X': HidKey(0x1B, HidModifiers.leftShift),
  'Y': HidKey(0x1C, HidModifiers.leftShift), 'Z': HidKey(0x1D, HidModifiers.leftShift),
  '1': HidKey(0x1E), '2': HidKey(0x1F), '3': HidKey(0x20), '4': HidKey(0x21),
  '5': HidKey(0x22), '6': HidKey(0x23), '7': HidKey(0x24), '8': HidKey(0x25),
  '9': HidKey(0x26), '0': HidKey(0x27),
  '!': HidKey(0x1E, HidModifiers.leftShift), '@': HidKey(0x1F, HidModifiers.leftShift),
  '#': HidKey(0x20, HidModifiers.leftShift), r'$': HidKey(0x21, HidModifiers.leftShift),
  '%': HidKey(0x22, HidModifiers.leftShift), '^': HidKey(0x23, HidModifiers.leftShift),
  '&': HidKey(0x24, HidModifiers.leftShift), '*': HidKey(0x25, HidModifiers.leftShift),
  '(': HidKey(0x26, HidModifiers.leftShift), ')': HidKey(0x27, HidModifiers.leftShift),
  '\n': HidKey(HidKeyCodes.enter),
  '\t': HidKey(HidKeyCodes.tab),
  ' ': HidKey(HidKeyCodes.space),
  '-': HidKey(0x2D), '_': HidKey(0x2D, HidModifiers.leftShift),
  '=': HidKey(0x2E), '+': HidKey(0x2E, HidModifiers.leftShift),
  '[': HidKey(0x2F), '{': HidKey(0x2F, HidModifiers.leftShift),
  ']': HidKey(0x30), '}': HidKey(0x30, HidModifiers.leftShift),
  '\\': HidKey(0x31), '|': HidKey(0x31, HidModifiers.leftShift),
  ';': HidKey(0x33), ':': HidKey(0x33, HidModifiers.leftShift),
  "'": HidKey(0x34), '"': HidKey(0x34, HidModifiers.leftShift),
  '`': HidKey(0x35), '~': HidKey(0x35, HidModifiers.leftShift),
  ',': HidKey(0x36), '<': HidKey(0x36, HidModifiers.leftShift),
  '.': HidKey(0x37), '>': HidKey(0x37, HidModifiers.leftShift),
  '/': HidKey(0x38), '?': HidKey(0x38, HidModifiers.leftShift),
};

HidKey? charToHidKey(String ch) => _asciiToHid[ch];
