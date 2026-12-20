import 'dart:io';
import 'package:flutter/services.dart';

class VoiceEvent {
  final String type; // state, partial, final, rms, error
  final bool? listening;
  final String? text;
  final double? rms;
  final String? errorMessage;

  const VoiceEvent({
    required this.type,
    this.listening,
    this.text,
    this.rms,
    this.errorMessage,
  });
}

class VoiceService {
  static const _method = MethodChannel('com.justinlorenzo.pocketpad/voice');
  static const _event = EventChannel('com.justinlorenzo.pocketpad/voice_events');

  Stream<VoiceEvent> get events {
    if (!Platform.isAndroid) return const Stream.empty();
    return _event.receiveBroadcastStream().map((raw) {
      final map = Map<String, dynamic>.from(raw as Map);
      final type = (map['type'] as String?) ?? 'unknown';
      return VoiceEvent(
        type: type,
        listening: map['listening'] as bool?,
        text: map['text'] as String?,
        rms: (map['value'] as num?)?.toDouble(),
        errorMessage: map['message'] as String?,
      );
    });
  }

  Future<bool> requestPermission() async {
    if (!Platform.isAndroid) return false;
    return (await _method.invokeMethod<bool>('requestMicPermission')) ?? false;
  }

  Future<bool> isAvailable() async {
    if (!Platform.isAndroid) return false;
    return (await _method.invokeMethod<bool>('isAvailable')) ?? false;
  }

  Future<bool> start({bool continuous = true, bool noiseCancellation = true}) async {
    if (!Platform.isAndroid) return false;
    return (await _method.invokeMethod<bool>('start', {
          'continuous': continuous,
          'noiseCancellation': noiseCancellation,
        })) ??
        false;
  }

  Future<void> stop() async {
    if (!Platform.isAndroid) return;
    await _method.invokeMethod('stop');
  }
}
