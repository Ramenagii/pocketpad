# PocketPad

Turn your Android phone into a **Bluetooth Keyboard, Mouse, and Game Controller**—with **phone-native keyboard typing** and **Mic Voice-to-Type**—using Android's native `BluetoothHidDevice` API (no PC software required).

## Features
- **Mouse & Trackpad:** 1-finger cursor move, tap to left-click, 2-finger tap to right-click, 2-finger drag to scroll, physical L/M/R buttons, and sensitivity slider.
- **Phone-Native Keyboard + PC Bar:** Opens your phone's own keyboard (Gboard / system IME) with swipe & autocorrect support, topped by sticky `Ctrl` / `Alt` / `Shift` / `Win`, `Esc`, `Tab`, `Del`, `Home`, `End`, `F1–F12`, and Arrow keys.
- **Mic Voice-to-Type:** Tap the mic to transcribe speech via Android `SpeechRecognizer` and type it live onto your PC.
- **Game Controller:** Dual virtual analog sticks, 8-way D-pad (Hat Switch), `A/B/X/Y`, `LB/RB`, `LT/RT`, `Start/Select`, haptic feedback, and landscape lock.

## First-Time Pairing (Windows / macOS / Linux)
1. Open **PocketPad** and grant Bluetooth + Notification permissions.
2. Tap the status chip (`Ready (Tap to Connect)`) -> **Make Phone Discoverable (Pair New PC)**.
3. Pair with your phone from Windows **Settings -> Bluetooth & devices** while PocketPad is open so Windows discovers the composite HID profile.
4. Next time, just tap your PC in PocketPad's device list to reconnect.

## Build Locally
```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release
flutter build appbundle --release
```

For Google Play Store signing, copy `android/key.properties.example` to `android/key.properties` and point `storeFile` to your `.jks` release keystore.
