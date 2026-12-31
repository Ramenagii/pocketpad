import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../services/app_settings.dart';
import '../services/hid_keymap.dart';
import '../services/input_transport.dart';
import '../services/voice_service.dart';
import '../theme/pocketpad_theme.dart';

/// Keyboard & Voice tab matching the PocketPad Stitch UI/UX Redesign.
class KeyboardTab extends StatefulWidget {
  final InputTransport transport;
  final VoiceService voiceService;
  final AppSettings settings;
  final ValueNotifier<int>? focusKeyboardSignal;

  const KeyboardTab({
    super.key,
    required this.transport,
    required this.voiceService,
    required this.settings,
    this.focusKeyboardSignal,
  });

  @override
  State<KeyboardTab> createState() => _KeyboardTabState();
}

class _KeyboardTabState extends State<KeyboardTab> {
  static const String _sentinel = '\u200B\u200B';

  late final TextEditingController _controller;
  final FocusNode _focusNode = FocusNode();
  String _lastSyncedText = _sentinel;
  int _stickyModifiers = 0;
  bool _showFnRow = false;
  bool _landscapeControlsFace = false;

  StreamSubscription<VoiceEvent>? _voiceSub;
  bool _listening = false;
  bool _acceptingVoiceText = false;
  int _voiceSessionId = 0;
  String _liveTranscript = '';
  int _committedWordCount = 0;
  Future<void> _voiceTypeQueue = Future<void>.value();

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: _sentinel);
    _controller.selection = const TextSelection.collapsed(offset: _sentinel.length);
    _voiceSub = widget.voiceService.events.listen(_handleVoiceEvent);
    widget.focusKeyboardSignal?.addListener(_onFocusKeyboardSignal);
  }

  void _onFocusKeyboardSignal() {
    if (!mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    widget.focusKeyboardSignal?.removeListener(_onFocusKeyboardSignal);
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
    setState(() => _stickyModifiers ^= mask);
  }

  Future<void> _toggleMic() async {
    HapticFeedback.mediumImpact();
    if (_listening) {
      _voiceSessionId++;
      _acceptingVoiceText = false;
      _committedWordCount = 0;
      await widget.voiceService.stop();
      if (mounted) {
        setState(() => _listening = false);
      }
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
    _voiceSessionId++;
    _acceptingVoiceText = true;
    _committedWordCount = 0;
    final ok = await widget.voiceService.start(
      continuous: true,
      noiseCancellation: widget.settings.noiseCancellation,
    );
    if (mounted) {
      setState(() => _listening = ok);
      if (!ok) _acceptingVoiceText = false;
    }
  }

  void _enqueueVoiceChunk(int sessionId, String chunk) {
    if (chunk.isEmpty) return;
    _voiceTypeQueue = _voiceTypeQueue.then((_) async {
      if (!_acceptingVoiceText || sessionId != _voiceSessionId) return;
      await widget.transport.typeText(chunk);
    });
  }

  Future<void> _handleVoiceEvent(VoiceEvent event) async {
    if (!mounted) return;
    switch (event.type) {
      case 'state':
        final isNowListening = event.listening ?? false;
        setState(() => _listening = isNowListening);
        if (!isNowListening) {
          _acceptingVoiceText = false;
          _committedWordCount = 0;
        }
        break;
      case 'partial':
        // Real-time 1:1 word-by-word streaming: commit every completed word
        // (all words before the currently-forming last word) immediately over HID.
        if (!_acceptingVoiceText) return;
        final partialText = (event.text ?? '').trim();
        setState(() => _liveTranscript = partialText);
        if (partialText.isEmpty) return;
        final words = partialText.split(RegExp(r'\s+'));
        final stableCount = words.length - 1;
        if (stableCount > _committedWordCount) {
          final newWords = words.sublist(_committedWordCount, stableCount).join(' ');
          _committedWordCount = stableCount;
          _enqueueVoiceChunk(_voiceSessionId, '$newWords ');
        }
        break;
      case 'final':
        if (!_acceptingVoiceText) return;
        final finalText = (event.text ?? '').trim();
        setState(() => _liveTranscript = finalText);
        if (finalText.isNotEmpty) {
          final words = finalText.split(RegExp(r'\s+'));
          if (words.length > _committedWordCount) {
            final remaining = words.sublist(_committedWordCount).join(' ');
            _enqueueVoiceChunk(_voiceSessionId, '$remaining ');
          }
        }
        _committedWordCount = 0;
        break;
      case 'error':
        _committedWordCount = 0;
        if (event.errorMessage != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Voice error: ${event.errorMessage}')),
          );
        }
        break;
    }
  }

  Widget _buildModifierRow({bool compact = false}) {
    return Row(
      children: [
        Expanded(
          child: _ModKey(
            label: 'Ctrl',
            compact: compact,
            active: (_stickyModifiers & HidModifiers.leftCtrl) != 0,
            onTap: () => _toggleModifier(HidModifiers.leftCtrl),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: _ModKey(
            label: 'Alt',
            compact: compact,
            active: (_stickyModifiers & HidModifiers.leftAlt) != 0,
            onTap: () => _toggleModifier(HidModifiers.leftAlt),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: _ModKey(
            label: 'Shift',
            compact: compact,
            active: (_stickyModifiers & HidModifiers.leftShift) != 0,
            onTap: () => _toggleModifier(HidModifiers.leftShift),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: _ModKey(
            label: 'Win',
            compact: compact,
            active: (_stickyModifiers & HidModifiers.leftGui) != 0,
            onTap: () => _toggleModifier(HidModifiers.leftGui),
          ),
        ),
      ],
    );
  }

  Widget _buildPcSpecialKeys({bool alwaysShowFn = false}) {
    return Column(
      children: [
        Row(
          children: [
            Expanded(child: _PcKey(label: 'Esc', onTap: () => _sendSpecialKey(HidKeyCodes.escape))),
            const SizedBox(width: 4),
            Expanded(child: _PcKey(label: 'Tab', onTap: () => _sendSpecialKey(HidKeyCodes.tab))),
            const SizedBox(width: 4),
            Expanded(child: _PcKey(label: 'Del', onTap: () => _sendSpecialKey(HidKeyCodes.delete))),
            const SizedBox(width: 4),
            Expanded(child: _PcKey(label: 'Home', onTap: () => _sendSpecialKey(HidKeyCodes.home))),
            const SizedBox(width: 4),
            Expanded(child: _PcKey(label: 'End', onTap: () => _sendSpecialKey(HidKeyCodes.end))),
            if (!alwaysShowFn) ...[
              const SizedBox(width: 4),
              Expanded(
                child: _PcKey(
                  label: 'Fn',
                  accent: true,
                  active: _showFnRow,
                  onTap: () => setState(() => _showFnRow = !_showFnRow),
                ),
              ),
            ],
          ],
        ),
        if (_showFnRow || alwaysShowFn) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: PocketPadColors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: PocketPadColors.outlineVariant),
            ),
            child: Column(
              children: [
                Row(
                  children: List.generate(6, (i) {
                    return Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(right: i < 5 ? 4 : 0),
                        child: _PcKey(
                          label: 'F${i + 1}',
                          compact: true,
                          onTap: () => _sendSpecialKey(HidKeyCodes.f1 + i),
                        ),
                      ),
                    );
                  }),
                ),
                const SizedBox(height: 4),
                Row(
                  children: List.generate(6, (i) {
                    return Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(right: i < 5 ? 4 : 0),
                        child: _PcKey(
                          label: 'F${i + 7}',
                          compact: true,
                          onTap: () => _sendSpecialKey(HidKeyCodes.f1 + 6 + i),
                        ),
                      ),
                    );
                  }),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildArrowAndActionRow() {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            flex: 7,
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(child: SizedBox()),
                    const SizedBox(width: 4),
                    Expanded(
                      child: _PcIconKey(
                        icon: Icons.keyboard_arrow_up,
                        onTap: () => _sendSpecialKey(HidKeyCodes.upArrow),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Expanded(child: SizedBox()),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Expanded(
                      child: _PcIconKey(
                        icon: Icons.keyboard_arrow_left,
                        onTap: () => _sendSpecialKey(HidKeyCodes.leftArrow),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: _PcIconKey(
                        icon: Icons.keyboard_arrow_down,
                        onTap: () => _sendSpecialKey(HidKeyCodes.downArrow),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: _PcIconKey(
                        icon: Icons.keyboard_arrow_right,
                        onTap: () => _sendSpecialKey(HidKeyCodes.rightArrow),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 5,
            child: Column(
              children: [
                Expanded(
                  child: _PcKey(
                    label: 'Bksp',
                    icon: Icons.backspace_outlined,
                    onTap: () => _sendSpecialKey(HidKeyCodes.backspace),
                  ),
                ),
                const SizedBox(height: 4),
                Expanded(
                  child: _PcKey(
                    label: 'Enter',
                    icon: Icons.keyboard_return,
                    elevated: true,
                    onTap: () => _sendSpecialKey(HidKeyCodes.enter),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVoiceCard({bool expandTranscript = false}) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: PocketPadColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: _listening ? PocketPadColors.error : PocketPadColors.outlineVariant,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Voice-to-Type',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: PocketPadColors.onSurface,
                      ),
                    ),
                    Text(
                      'Live Android SpeechRecognizer',
                      style: TextStyle(fontSize: 12, color: PocketPadColors.outline),
                    ),
                  ],
                ),
              ),
              GestureDetector(
                onTap: _toggleMic,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: _listening
                        ? PocketPadColors.errorContainer
                        : PocketPadColors.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: _listening ? PocketPadColors.error : PocketPadColors.outlineVariant,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _listening ? Icons.mic : Icons.mic_none,
                        size: 18,
                        color: _listening
                            ? PocketPadColors.onErrorContainer
                            : PocketPadColors.secondary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        _listening ? 'Listening' : 'Dictate',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: _listening
                              ? PocketPadColors.onErrorContainer
                              : PocketPadColors.secondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (expandTranscript)
            Expanded(
              child: _TranscriptWell(text: _liveTranscript),
            )
          else
            _TranscriptWell(text: _liveTranscript),
        ],
      ),
    );
  }

  Widget _buildImeWell() {
    return GestureDetector(
      onTap: () => _focusNode.requestFocus(),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: PocketPadColors.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: _focusNode.hasFocus
                ? PocketPadColors.primary
                : PocketPadColors.outlineVariant,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Tap to Type',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: PocketPadColors.onSurface,
                  ),
                ),
                Text(
                  'Gboard / System IME',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 12,
                    color: PocketPadColors.outline,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _controller,
              focusNode: _focusNode,
              maxLines: 2,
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
              style: TextStyle(fontSize: 14, color: PocketPadColors.onSurface),
              decoration: InputDecoration(
                isDense: true,
                border: InputBorder.none,
                contentPadding: EdgeInsets.zero,
                hintText: 'Swipe or type here to send keystrokes...',
                hintStyle: TextStyle(color: PocketPadColors.outline),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isLandscape = MediaQuery.of(context).size.width > 580;
    if (isLandscape) {
      return Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: PocketPadColors.surfaceContainerLowest,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: PocketPadColors.outlineVariant),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _FacePill(
                        label: 'Keyboard & Voice',
                        icon: Icons.keyboard,
                        active: !_landscapeControlsFace,
                        onTap: () => setState(() => _landscapeControlsFace = false),
                      ),
                      const SizedBox(width: 4),
                      _FacePill(
                        label: 'PC Controls & Fn',
                        icon: Icons.tune,
                        active: _landscapeControlsFace,
                        onTap: () => setState(() => _landscapeControlsFace = true),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(child: _buildModifierRow(compact: true)),
              ],
            ),
            const SizedBox(height: 8),
            Expanded(
              child: _landscapeControlsFace
                  ? SingleChildScrollView(
                      child: Column(
                        children: [
                          _buildPcSpecialKeys(alwaysShowFn: true),
                          const SizedBox(height: 8),
                          _buildArrowAndActionRow(),
                        ],
                      ),
                    )
                  : Row(
                      children: [
                        Expanded(
                          flex: 7,
                          child: Column(
                            children: [
                              Expanded(child: _buildImeWell()),
                              const SizedBox(height: 8),
                              SizedBox(
                                height: 46,
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: _PcKey(
                                        label: 'Space',
                                        onTap: () => _sendSpecialKey(HidKeyCodes.space),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: _PcKey(
                                        label: 'Bksp',
                                        icon: Icons.backspace_outlined,
                                        onTap: () => _sendSpecialKey(HidKeyCodes.backspace),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: _PcKey(
                                        label: 'Enter',
                                        icon: Icons.keyboard_return,
                                        elevated: true,
                                        onTap: () => _sendSpecialKey(HidKeyCodes.enter),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 5,
                          child: _buildVoiceCard(expandTranscript: true),
                        ),
                      ],
                    ),
            ),
          ],
        ),
      );
    }

    // Portrait layout matching Keyboard & Voice Stitch screen
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildModifierRow(),
          const SizedBox(height: 12),
          _buildPcSpecialKeys(),
          const SizedBox(height: 12),
          _buildArrowAndActionRow(),
          const SizedBox(height: 12),
          _buildVoiceCard(),
          const SizedBox(height: 12),
          _buildImeWell(),
        ],
      ),
    );
  }
}

class _TranscriptWell extends StatelessWidget {
  final String text;
  const _TranscriptWell({required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 56),
      padding: const EdgeInsets.all(12),
      alignment: Alignment.centerLeft,
      decoration: BoxDecoration(
        color: PocketPadColors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: PocketPadColors.outlineVariant),
      ),
      child: Text(
        text.isEmpty ? 'Tap Dictate to speak and type live onto your PC.' : text,
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 14,
          color: PocketPadColors.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _FacePill extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool active;
  final VoidCallback onTap;

  const _FacePill({
    required this.label,
    required this.icon,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: active ? PocketPadColors.primaryContainer : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 15,
              color: active ? PocketPadColors.onPrimaryContainer : PocketPadColors.outline,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: active ? PocketPadColors.onPrimaryContainer : PocketPadColors.outline,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ModKey extends StatelessWidget {
  final String label;
  final bool active;
  final bool compact;
  final VoidCallback onTap;

  const _ModKey({
    required this.label,
    required this.active,
    this.compact = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 80),
        padding: EdgeInsets.symmetric(vertical: compact ? 6 : 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active
              ? PocketPadColors.primaryContainer
              : PocketPadColors.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(compact ? 6 : 12),
          border: Border.all(
            color: active ? PocketPadColors.primary : PocketPadColors.outlineVariant,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: 'monospace',
            fontSize: compact ? 12 : 13,
            fontWeight: FontWeight.w500,
            color: active ? PocketPadColors.onPrimaryContainer : PocketPadColors.onSurface,
          ),
        ),
      ),
    );
  }
}

class _PcKey extends StatelessWidget {
  final String label;
  final IconData? icon;
  final bool accent;
  final bool active;
  final bool elevated;
  final bool compact;
  final VoidCallback onTap;

  const _PcKey({
    required this.label,
    this.icon,
    this.accent = false,
    this.active = false,
    this.elevated = false,
    this.compact = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final bg = active
        ? PocketPadColors.primaryContainer
        : (accent || elevated
            ? PocketPadColors.surfaceContainerHigh
            : PocketPadColors.surfaceContainer);
    final fg = active
        ? PocketPadColors.onPrimaryContainer
        : (accent ? PocketPadColors.primary : PocketPadColors.onSurface);

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(6),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        splashColor: PocketPadColors.primaryContainer.withValues(alpha: 0.35),
        child: Container(
          padding: EdgeInsets.symmetric(vertical: compact ? 6 : 9, horizontal: 4),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: active ? PocketPadColors.primary : PocketPadColors.outlineVariant,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 15, color: fg),
                const SizedBox(width: 4),
              ],
              Text(
                label,
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: fg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PcIconKey extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  const _PcIconKey({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: PocketPadColors.surfaceContainer,
      borderRadius: BorderRadius.circular(6),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        splashColor: PocketPadColors.primaryContainer.withValues(alpha: 0.35),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: PocketPadColors.outlineVariant),
          ),
          child: Icon(icon, size: 18, color: PocketPadColors.onSurface),
        ),
      ),
    );
  }
}
