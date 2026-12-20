import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../services/hid_keymap.dart';
import '../services/input_transport.dart';
import '../services/voice_service.dart';

/// Keyboard tab using the phone's native soft keyboard (Gboard/system IME)
/// plus a PC special-key bar and live Mic Voice-to-Type dictation.
class KeyboardTab extends StatefulWidget {
  final InputTransport transport;
  final VoiceService voiceService;

  const KeyboardTab({
    super.key,
    required this.transport,
    required this.voiceService,
  });

  @override
  State<KeyboardTab> createState() => _KeyboardTabState();
}

class _KeyboardTabState extends State<KeyboardTab> {
  // Sentinel prefix lets us detect Backspace even when user hasn't typed anything yet.
  static const String _sentinel = '\u200B\u200B';

  late final TextEditingController _controller;
  final FocusNode _focusNode = FocusNode();
  String _lastSyncedText = _sentinel;
  int _stickyModifiers = 0;
  bool _showFnRow = false;

  // Voice dictation state
  StreamSubscription<VoiceEvent>? _voiceSub;
  bool _listening = false;
  String _liveTranscript = '';
  String _lastVoicePartial = '';

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: _sentinel);
    _controller.selection = const TextSelection.collapsed(offset: _sentinel.length);
    _voiceSub = widget.voiceService.events.listen(_handleVoiceEvent);
  }

  @override
  void dispose() {
    _voiceSub?.cancel();
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _resetImeBuffer() {
    _lastSyncedText = _sentinel;
    _controller.value = const TextEditingValue(
      text: _sentinel,
      selection: TextSelection.collapsed(offset: _sentinel.length),
    );
  }

  Future<void> _onImeChanged(String value) async {
    if (value == _lastSyncedText) return;

    // User pressed Backspace into the sentinel
    if (value.length < _sentinel.length) {
      await _sendSpecialKey(HidKeyCodes.backspace);
      _resetImeBuffer();
      return;
    }

    final delta = computeTextDelta(_lastSyncedText, value);
    for (int i = 0; i < delta.backspaces; i++) {
      await _sendSpecialKey(HidKeyCodes.backspace);
    }
    if (delta.textToType.isNotEmpty) {
      await widget.transport.typeText(delta.textToType, extraModifier: _stickyModifiers);
      if (_stickyModifiers != 0) {
        setState(() => _stickyModifiers = 0);
      }
    }

    if (value.length > 40) {
      _resetImeBuffer();
    } else {
      _lastSyncedText = value;
    }
  }

  Future<void> _sendSpecialKey(int keycode) async {
    HapticFeedback.selectionClick();
    await widget.transport.tapKey(keycode, modifier: _stickyModifiers);
    if (_stickyModifiers != 0) {
      setState(() => _stickyModifiers = 0);
    }
  }

  void _toggleModifier(int mask) {
    HapticFeedback.selectionClick();
    setState(() {
      _stickyModifiers ^= mask;
    });
  }

  Future<void> _toggleMic() async {
    HapticFeedback.mediumImpact();
    if (_listening) {
      await widget.voiceService.stop();
      setState(() {
        _listening = false;
        _lastVoicePartial = '';
      });
      return;
    }

    final granted = await widget.voiceService.requestPermission();
    if (!granted) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Microphone permission is required for Voice-to-Type')),
        );
      }
      return;
    }
    _lastVoicePartial = '';
    final ok = await widget.voiceService.start(continuous: true);
    if (mounted) {
      setState(() => _listening = ok);
    }
  }

  Future<void> _handleVoiceEvent(VoiceEvent event) async {
    if (!mounted) return;
    switch (event.type) {
      case 'state':
        setState(() => _listening = event.listening ?? false);
        break;
      case 'partial':
        final partial = event.text ?? '';
        setState(() => _liveTranscript = partial);
        final delta = computeTextDelta(_lastVoicePartial, partial);
        for (int i = 0; i < delta.backspaces; i++) {
          await widget.transport.tapKey(HidKeyCodes.backspace);
        }
        if (delta.textToType.isNotEmpty) {
          await widget.transport.typeText(delta.textToType);
        }
        _lastVoicePartial = partial;
        break;
      case 'final':
        final finalText = event.text ?? '';
        setState(() => _liveTranscript = finalText);
        final delta = computeTextDelta(_lastVoicePartial, '$finalText ');
        for (int i = 0; i < delta.backspaces; i++) {
          await widget.transport.tapKey(HidKeyCodes.backspace);
        }
        if (delta.textToType.isNotEmpty) {
          await widget.transport.typeText(delta.textToType);
        }
        _lastVoicePartial = '';
        break;
      case 'error':
        if (event.errorMessage != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Voice error: ${event.errorMessage}')),
          );
        }
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          // Voice-to-Type card
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: _listening
                  ? cs.errorContainer.withValues(alpha: 0.45)
                  : cs.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: _listening ? cs.error : cs.outlineVariant,
              ),
            ),
            child: Row(
              children: [
                IconButton.filled(
                  onPressed: _toggleMic,
                  style: IconButton.styleFrom(
                    backgroundColor: _listening ? cs.error : cs.primary,
                    foregroundColor: _listening ? cs.onError : cs.onPrimary,
                  ),
                  icon: Icon(_listening ? Icons.mic : Icons.mic_none),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _listening ? 'Listening — Speak to type on PC' : 'Mic Voice-to-Type',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      Text(
                        _liveTranscript.isEmpty
                            ? 'Tap mic to dictate directly to your PC'
                            : _liveTranscript,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: cs.onSurfaceVariant,
                            ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          // Sticky PC modifiers + quick keys
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _ModChip(
                  label: 'Ctrl',
                  active: (_stickyModifiers & HidModifiers.leftCtrl) != 0,
                  onTap: () => _toggleModifier(HidModifiers.leftCtrl),
                ),
                _ModChip(
                  label: 'Alt',
                  active: (_stickyModifiers & HidModifiers.leftAlt) != 0,
                  onTap: () => _toggleModifier(HidModifiers.leftAlt),
                ),
                _ModChip(
                  label: 'Shift',
                  active: (_stickyModifiers & HidModifiers.leftShift) != 0,
                  onTap: () => _toggleModifier(HidModifiers.leftShift),
                ),
                _ModChip(
                  label: 'Win',
                  active: (_stickyModifiers & HidModifiers.leftGui) != 0,
                  onTap: () => _toggleModifier(HidModifiers.leftGui),
                ),
                const SizedBox(width: 6),
                _QuickKey(label: 'Esc', onTap: () => _sendSpecialKey(HidKeyCodes.escape)),
                _QuickKey(label: 'Tab', onTap: () => _sendSpecialKey(HidKeyCodes.tab)),
                _QuickKey(label: 'Del', onTap: () => _sendSpecialKey(HidKeyCodes.delete)),
                _QuickKey(label: 'Home', onTap: () => _sendSpecialKey(HidKeyCodes.home)),
                _QuickKey(label: 'End', onTap: () => _sendSpecialKey(HidKeyCodes.end)),
                _QuickKey(
                  label: _showFnRow ? 'F1-12 ▲' : 'F1-12 ▼',
                  onTap: () => setState(() => _showFnRow = !_showFnRow),
                ),
              ],
            ),
          ),

          if (_showFnRow) ...[
            const SizedBox(height: 6),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: List.generate(12, (i) {
                  return _QuickKey(
                    label: 'F${i + 1}',
                    onTap: () => _sendSpecialKey(HidKeyCodes.f1 + i),
                  );
                }),
              ),
            ),
          ],

          const SizedBox(height: 8),
          // Arrow cluster + Enter/Backspace
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _QuickKey(label: '←', onTap: () => _sendSpecialKey(HidKeyCodes.leftArrow)),
              _QuickKey(label: '↑', onTap: () => _sendSpecialKey(HidKeyCodes.upArrow)),
              _QuickKey(label: '↓', onTap: () => _sendSpecialKey(HidKeyCodes.downArrow)),
              _QuickKey(label: '→', onTap: () => _sendSpecialKey(HidKeyCodes.rightArrow)),
              const SizedBox(width: 8),
              _QuickKey(label: 'Bksp', onTap: () => _sendSpecialKey(HidKeyCodes.backspace)),
              _QuickKey(label: 'Enter', onTap: () => _sendSpecialKey(HidKeyCodes.enter)),
            ],
          ),

          const SizedBox(height: 10),
          // Phone-native keyboard input area
          Expanded(
            child: GestureDetector(
              onTap: () => _focusNode.requestFocus(),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHighest.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: cs.outlineVariant),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.keyboard, size: 36, color: cs.primary),
                    const SizedBox(height: 8),
                    const Text(
                      'Tap here to type with your phone keyboard',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _controller,
                      focusNode: _focusNode,
                      maxLines: 3,
                      minLines: 1,
                      autocorrect: true,
                      enableSuggestions: true,
                      textInputAction: TextInputAction.newline,
                      onChanged: _onImeChanged,
                      onSubmitted: (_) async {
                        await _sendSpecialKey(HidKeyCodes.enter);
                        _resetImeBuffer();
                        _focusNode.requestFocus();
                      },
                      decoration: const InputDecoration(
                        border: OutlineInputBorder(),
                        hintText: 'Phone keyboard input...',
                        isDense: true,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ModChip extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _ModChip({required this.label, required this.active, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: FilterChip(
        label: Text(label),
        selected: active,
        onSelected: (_) => onTap(),
      ),
    );
  }
}

class _QuickKey extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _QuickKey({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: OutlinedButton(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          minimumSize: const Size(44, 36),
        ),
        child: Text(label),
      ),
    );
  }
}
