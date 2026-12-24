import 'dart:async';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'services/app_settings.dart';
import 'services/input_transport.dart';
import 'services/voice_service.dart';
import 'theme/pocketpad_theme.dart';
import 'widgets/controller_tab.dart';
import 'widgets/keyboard_tab.dart';
import 'widgets/trackpad_tab.dart';

void main() {
  runApp(const PocketPadApp());
}

class PocketPadApp extends StatefulWidget {
  const PocketPadApp({super.key});

  @override
  State<PocketPadApp> createState() => _PocketPadAppState();
}

class _PocketPadAppState extends State<PocketPadApp> {
  final AppSettings _settings = AppSettings();

  @override
  void initState() {
    super.initState();
    _settings.load();
  }

  @override
  void dispose() {
    _settings.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _settings,
      builder: (_, _) {
        return MaterialApp(
          title: 'PocketPad',
          debugShowCheckedModeBanner: false,
          theme: buildPocketPadTheme(style: _settings.uiStyle),
          home: PocketPadHome(settings: _settings),
        );
      },
    );
  }
}

class PocketPadHome extends StatefulWidget {
  final AppSettings settings;

  const PocketPadHome({super.key, required this.settings});

  @override
  State<PocketPadHome> createState() => _PocketPadHomeState();
}

class _PocketPadHomeState extends State<PocketPadHome> {
  late final InputTransport _transport;
  late final VoiceService _voiceService;
  AppSettings get _settings => widget.settings;
  final ValueNotifier<int> _focusKeyboardSignal = ValueNotifier<int>(0);
  StreamSubscription<HidStatusEvent>? _sub;

  int _tabIndex = 0;
  int _previousTabIndex = 0;
  bool _openedKeyboardViaShortcut = false;
  HidConnectionState _connectionState = HidConnectionState.disconnected;
  String? _connectedName;
  String? _connectedAddress;
  bool _hidRegistered = false;

  @override
  void initState() {
    super.initState();
    _transport = createInputTransport();
    _voiceService = VoiceService();
    _sub = _transport.events.listen((ev) {
      if (!mounted) return;
      final prevState = _connectionState;
      setState(() {
        _connectionState = ev.connectionState;
        if (ev.deviceName != null) _connectedName = ev.deviceName;
        if (ev.deviceAddress != null) _connectedAddress = ev.deviceAddress;
        if (ev.registered != null) _hidRegistered = ev.registered!;
      });
      if (ev.connectionState != prevState) {
        if (ev.connectionState == HidConnectionState.connected) {
          _settings.setLastHost(ev.deviceName, ev.deviceAddress);
          _settings.addLog('Connected to ${ev.deviceName ?? ev.deviceAddress ?? "PC"}');
        } else if (ev.connectionState == HidConnectionState.disconnected &&
            prevState == HidConnectionState.connected) {
          _settings.addLog('Disconnected from ${_connectedName ?? "PC"}');
        }
      }
      if (ev.errorMessage != null && mounted) {
        _settings.addLog('Error: ${ev.errorMessage}');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(ev.errorMessage!)),
        );
      }
    });
    _initBluetooth();
  }

  Future<void> _initBluetooth() async {
    final granted = await _transport.requestPermissions();
    if (!granted) return;
    final enabled = await _transport.isBluetoothEnabled();
    if (!enabled) return;
    await _transport.register();
  }

  @override
  void dispose() {
    _sub?.cancel();
    _transport.unregister();
    _focusKeyboardSignal.dispose();
    super.dispose();
  }

  Future<void> _confirmExit() async {
    final shouldExit = await showDialog<bool>(
      context: context,
      barrierColor: PocketPadColors.surfaceContainerLowest.withValues(alpha: 0.8),
      builder: (ctx) {
        return Dialog(
          backgroundColor: PocketPadColors.surfaceContainerLow,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: PocketPadColors.outlineVariant),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 340),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Exit PocketPad?',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                      color: PocketPadColors.onSurface,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Your Bluetooth connection will disconnect. All settings and controller layouts are saved locally.',
                    style: TextStyle(fontSize: 13, color: PocketPadColors.outline),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: Text(
                          'Cancel',
                          style: TextStyle(color: PocketPadColors.onSurfaceVariant),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        style: FilledButton.styleFrom(
                          backgroundColor: PocketPadColors.errorContainer,
                          foregroundColor: PocketPadColors.onErrorContainer,
                        ),
                        child: const Text('Exit Anyway'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
    if (shouldExit == true) {
      SystemNavigator.pop();
    }
  }

  void _openSettingsDialog() {
    bool showLogs = false;
    showDialog<void>(
      context: context,
      barrierColor: PocketPadColors.surfaceContainerLowest.withValues(alpha: 0.8),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return ListenableBuilder(
          listenable: _settings,
          builder: (_, _) {
            return Dialog(
              backgroundColor: PocketPadColors.surfaceContainerLow,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
                side: BorderSide(color: PocketPadColors.outlineVariant),
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 400),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Settings',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                    color: PocketPadColors.onSurface,
                                  ),
                                ),
                                SizedBox(height: 2),
                                Text(
                                  'Customize handedness and trackpad feel.',
                                  style: TextStyle(fontSize: 12, color: PocketPadColors.outline),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            onPressed: () => Navigator.pop(ctx),
                            icon: Icon(Icons.close, size: 20, color: PocketPadColors.outline),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),

                      // UI Style Selector (PocketPad vs Apple iOS)
                      Text(
                        'UI Style',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: PocketPadColors.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: _HandOption(
                              label: 'PocketPad',
                              selected: !_settings.isAppleStyle,
                              onTap: () => _settings.setUiStyle(UiStyle.pocketpad),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _HandOption(
                              label: 'Apple iOS',
                              selected: _settings.isAppleStyle,
                              onTap: () => _settings.setUiStyle(UiStyle.apple),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),

                      // Controller Layout Preset (PS4 vs Xbox)
                      Text(
                        'Controller Layout',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: PocketPadColors.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: _HandOption(
                              label: 'PS4 (✕ ○ □ △)',
                              selected: _settings.isPs4Preset,
                              onTap: () => _settings.setControllerPreset(ControllerPreset.ps4),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _HandOption(
                              label: 'Xbox (A B X Y)',
                              selected: !_settings.isPs4Preset,
                              onTap: () => _settings.setControllerPreset(ControllerPreset.xbox),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),

                      // Dominant Hand Selector
                      Text(
                        'Dominant Hand',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: PocketPadColors.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: _HandOption(
                              label: 'Left-Handed',
                              selected: _settings.isLeftHanded,
                              onTap: () => _settings.setDominantHand(DominantHand.left),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _HandOption(
                              label: 'Right-Handed',
                              selected: !_settings.isLeftHanded,
                              onTap: () => _settings.setDominantHand(DominantHand.right),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),

                      // Trackpad Sensitivity
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Trackpad Speed',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: PocketPadColors.onSurfaceVariant,
                            ),
                          ),
                          Text(
                            '${_settings.mouseSensitivity.toStringAsFixed(1)}x',
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 12,
                              color: PocketPadColors.primary,
                            ),
                          ),
                        ],
                      ),
                      Slider(
                        value: _settings.mouseSensitivity,
                        min: 0.6,
                        max: 4.0,
                        divisions: 34,
                        onChanged: _settings.setMouseSensitivity,
                      ),

                      // Joystick Sensitivity slider
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Joystick Sensitivity',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: PocketPadColors.onSurfaceVariant,
                            ),
                          ),
                          Text(
                            '${_settings.controllerSensitivity.toStringAsFixed(1)}x',
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 12,
                              color: PocketPadColors.primary,
                            ),
                          ),
                        ],
                      ),
                      Slider(
                        value: _settings.controllerSensitivity,
                        min: 0.4,
                        max: 2.5,
                        divisions: 21,
                        onChanged: _settings.setControllerSensitivity,
                      ),

                      // Natural Scroll toggle
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          'Natural Scroll (Mobile)',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: PocketPadColors.onSurface,
                          ),
                        ),
                        value: _settings.naturalScroll,
                        activeThumbColor: PocketPadColors.primaryContainer,
                        onChanged: _settings.setNaturalScroll,
                      ),

                      // Mic Noise Cancellation toggle
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          'Mic Noise Cancellation',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: PocketPadColors.onSurface,
                          ),
                        ),
                        value: _settings.noiseCancellation,
                        activeThumbColor: PocketPadColors.primaryContainer,
                        onChanged: _settings.setNoiseCancellation,
                      ),

                      // Haptics toggle
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          'Haptic Feedback',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: PocketPadColors.onSurface,
                          ),
                        ),
                        value: _settings.hapticsEnabled,
                        activeThumbColor: PocketPadColors.primaryContainer,
                        onChanged: _settings.setHapticsEnabled,
                      ),
                      const SizedBox(height: 8),

                      // Collapsible Activity Log (hidden by default)
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          TextButton.icon(
                            onPressed: () => setModalState(() => showLogs = !showLogs),
                            style: TextButton.styleFrom(
                              padding: EdgeInsets.zero,
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            icon: Icon(
                              showLogs ? Icons.expand_less : Icons.expand_more,
                              size: 16,
                              color: PocketPadColors.outline,
                            ),
                            label: Text(
                              showLogs ? 'Hide Activity Log' : 'Show Activity Log',
                              style: TextStyle(fontSize: 12, color: PocketPadColors.outline),
                            ),
                          ),
                          if (showLogs && _settings.logs.isNotEmpty)
                            TextButton(
                              onPressed: _settings.clearLogs,
                              style: TextButton.styleFrom(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              child: Text(
                                'Clear',
                                style: TextStyle(fontSize: 11, color: PocketPadColors.outline),
                              ),
                            ),
                        ],
                      ),
                      if (showLogs) ...[
                        const SizedBox(height: 6),
                        Container(
                          height: 92,
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: PocketPadColors.surfaceContainerLowest,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: PocketPadColors.outlineVariant),
                          ),
                          child: _settings.logs.isEmpty
                              ? Center(
                                  child: Text(
                                    'No events logged yet.',
                                    style: TextStyle(
                                      fontFamily: 'monospace',
                                      fontSize: 11,
                                      color: PocketPadColors.outline,
                                    ),
                                  ),
                                )
                              : ListView.builder(
                                  itemCount: _settings.logs.length,
                                  itemBuilder: (_, i) => Text(
                                    _settings.logs[i],
                                    style: TextStyle(
                                      fontFamily: 'monospace',
                                      fontSize: 11,
                                      color: PocketPadColors.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                        ),
                      ],
                      const SizedBox(height: 10),
                      Align(
                        alignment: Alignment.centerRight,
                        child: OutlinedButton(
                          onPressed: () => Navigator.pop(ctx),
                          style: OutlinedButton.styleFrom(
                            backgroundColor: PocketPadColors.surfaceContainerHigh,
                            foregroundColor: PocketPadColors.onSurface,
                            side: BorderSide(color: PocketPadColors.outlineVariant),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: Text('Done'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
          },
        );
      },
    );
  }

  Future<void> _openConnectSheet() async {
    final granted = await _transport.requestPermissions();
    if (!granted) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Bluetooth permissions are required')),
        );
      }
      return;
    }

    if (!_hidRegistered) {
      await _transport.register();
    }

    final hosts = await _transport.getPairedDevices();
    if (!mounted) return;

    showDialog<void>(
      context: context,
      barrierColor: PocketPadColors.surfaceContainerLowest.withValues(alpha: 0.8),
      builder: (ctx) {
        return Dialog(
          backgroundColor: PocketPadColors.surfaceContainerLow,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
            side: BorderSide(color: PocketPadColors.outlineVariant),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Connect to PC',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: PocketPadColors.onSurface,
                              ),
                            ),
                            SizedBox(height: 2),
                            Text(
                              'Tap a paired PC or make phone discoverable.',
                              style: TextStyle(fontSize: 12, color: PocketPadColors.outline),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(ctx),
                        icon: Icon(Icons.close, size: 20, color: PocketPadColors.outline),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Material(
                    color: PocketPadColors.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(12),
                    child: InkWell(
                      onTap: () => _transport.requestDiscoverable(),
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: PocketPadColors.outlineVariant),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.bluetooth_searching, size: 18, color: PocketPadColors.secondary),
                            SizedBox(width: 8),
                            Text(
                              'Make Phone Discoverable',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: PocketPadColors.onSurface,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (hosts.isEmpty)
                    Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Text(
                        'No paired PCs found. Tap "Make Phone Discoverable" above, then pair from Windows Bluetooth settings.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12, color: PocketPadColors.outline),
                      ),
                    )
                  else
                    Flexible(
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: hosts.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (_, i) {
                          final h = hosts[i];
                          final isThisConnected =
                              _connectionState == HidConnectionState.connected &&
                                  _connectedAddress == h.address;
                          return Material(
                            color: PocketPadColors.surfaceContainer,
                            borderRadius: BorderRadius.circular(12),
                            child: InkWell(
                              onTap: () async {
                                Navigator.pop(ctx);
                                await _transport.connect(h.address);
                              },
                              borderRadius: BorderRadius.circular(12),
                              child: Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: isThisConnected
                                        ? PocketPadColors.connected.withValues(alpha: 0.55)
                                        : PocketPadColors.outlineVariant,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.computer,
                                      size: 22,
                                      color: isThisConnected
                                          ? PocketPadColors.connected
                                          : PocketPadColors.outline,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            h.name,
                                            style: TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.w600,
                                              color: PocketPadColors.onSurface,
                                            ),
                                          ),
                                          Text(
                                            h.address,
                                            style: TextStyle(
                                              fontFamily: 'monospace',
                                              fontSize: 12,
                                              color: PocketPadColors.outline,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (isThisConnected)
                                      Text(
                                        'Connected',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w500,
                                          color: PocketPadColors.connected,
                                        ),
                                      )
                                    else
                                      Icon(
                                        Icons.chevron_right,
                                        size: 20,
                                        color: PocketPadColors.outline,
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  const SizedBox(height: 12),
                  Text(
                    'Keep PocketPad open while pairing from Windows Bluetooth settings so the composite HID profile is discovered.',
                    style: TextStyle(fontSize: 12, color: PocketPadColors.outline),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      if (_connectionState == HidConnectionState.connected)
                        TextButton(
                          onPressed: () async {
                            await _transport.disconnect();
                            if (ctx.mounted) Navigator.pop(ctx);
                          },
                          child: Text(
                            'Disconnect',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: PocketPadColors.error,
                            ),
                          ),
                        )
                      else
                        const SizedBox(),
                      OutlinedButton(
                        onPressed: () => Navigator.pop(ctx),
                        style: OutlinedButton.styleFrom(
                          backgroundColor: PocketPadColors.surfaceContainerHigh,
                          foregroundColor: PocketPadColors.onSurface,
                          side: BorderSide(color: PocketPadColors.outlineVariant),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: Text('Close'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isLandscape = MediaQuery.of(context).size.width > 580;
    final statusColor = switch (_connectionState) {
      HidConnectionState.connected => PocketPadColors.connected,
      HidConnectionState.connecting => PocketPadColors.primaryContainer,
      HidConnectionState.disconnected =>
        _hidRegistered ? PocketPadColors.primaryContainer : PocketPadColors.outline,
    };
    final statusLabel = switch (_connectionState) {
      HidConnectionState.connected => _connectedName ?? 'Connected',
      HidConnectionState.connecting => 'Connecting...',
      HidConnectionState.disconnected => _hidRegistered ? 'Ready' : 'Offline',
    };

    return ListenableBuilder(
      listenable: _settings,
      builder: (_, _) {
        final leftHanded = _settings.isLeftHanded;
        final brandWidget = Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: isLandscape ? 28 : 32,
              height: isLandscape ? 28 : 32,
              decoration: BoxDecoration(
                color: PocketPadColors.primaryContainer,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Icon(
                Icons.gamepad,
                size: isLandscape ? 18 : 20,
                color: PocketPadColors.onPrimaryContainer,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              'PocketPad',
              style: TextStyle(
                fontSize: isLandscape ? 16 : 20,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.2,
                color: PocketPadColors.onSurface,
              ),
            ),
          ],
        );

        final statusPill = GestureDetector(
          onTap: _openConnectSheet,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: PocketPadColors.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: PocketPadColors.outlineVariant),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: statusColor,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  statusLabel,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: PocketPadColors.onSurface,
                  ),
                ),
              ],
            ),
          ),
        );

        final quickKeyboardBtn = GestureDetector(
          onTap: () {
            if (_tabIndex == 1 && _openedKeyboardViaShortcut) {
              FocusManager.instance.primaryFocus?.unfocus();
              _openedKeyboardViaShortcut = false;
              setState(() => _tabIndex = _previousTabIndex);
            } else if (_tabIndex == 1) {
              _focusKeyboardSignal.value++;
            } else {
              _previousTabIndex = _tabIndex;
              _openedKeyboardViaShortcut = true;
              setState(() => _tabIndex = 1);
              _focusKeyboardSignal.value++;
            }
          },
          child: Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _tabIndex == 1
                  ? PocketPadColors.primaryContainer
                  : PocketPadColors.surfaceContainerHigh,
              border: Border.all(
                color: _tabIndex == 1
                    ? PocketPadColors.primary
                    : PocketPadColors.outlineVariant,
              ),
            ),
            child: Icon(
              Icons.keyboard,
              size: 16,
              color: _tabIndex == 1
                  ? PocketPadColors.onPrimaryContainer
                  : PocketPadColors.onSurfaceVariant,
            ),
          ),
        );

        final settingsBtn = GestureDetector(
          onTap: _openSettingsDialog,
          child: Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: PocketPadColors.surfaceContainerHigh,
              border: Border.all(color: PocketPadColors.outlineVariant),
            ),
            child: Icon(
              Icons.tune,
              size: 16,
              color: PocketPadColors.onSurfaceVariant,
            ),
          ),
        );

        final controlsCluster = Row(
          mainAxisSize: MainAxisSize.min,
          children: leftHanded
              ? [
                  settingsBtn,
                  const SizedBox(width: 6),
                  quickKeyboardBtn,
                  const SizedBox(width: 6),
                  statusPill,
                ]
              : [
                  statusPill,
                  const SizedBox(width: 6),
                  quickKeyboardBtn,
                  const SizedBox(width: 6),
                  settingsBtn,
                ],
        );

        final modeSwitcher = Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: PocketPadColors.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: PocketPadColors.outlineVariant),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _LandscapeTabPill(
                icon: Icons.mouse,
                label: 'Mouse',
                active: _tabIndex == 0,
                onTap: () => setState(() => _tabIndex = 0),
              ),
              const SizedBox(width: 4),
              _LandscapeTabPill(
                icon: Icons.keyboard,
                label: 'Keyboard',
                active: _tabIndex == 1,
                onTap: () => setState(() => _tabIndex = 1),
              ),
              const SizedBox(width: 4),
              _LandscapeTabPill(
                icon: Icons.sports_esports,
                label: 'Controller',
                active: _tabIndex == 2,
                onTap: () => setState(() => _tabIndex = 2),
              ),
            ],
          ),
        );

        final hideChrome = _tabIndex == 2 && _settings.gamingMode;
        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) _confirmExit();
          },
          child: Scaffold(
            body: SafeArea(
              child: Column(
                children: [
                  if (!hideChrome)
                    Container(
                      height: isLandscape ? 48 : 56,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      decoration: BoxDecoration(
                        color: PocketPadColors.surface,
                        border: Border(
                          bottom: BorderSide(color: PocketPadColors.outlineVariant),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          leftHanded ? controlsCluster : brandWidget,
                          if (isLandscape) ...[
                            const SizedBox(width: 8),
                            Flexible(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: modeSwitcher,
                              ),
                            ),
                            const SizedBox(width: 8),
                          ],
                          leftHanded ? brandWidget : controlsCluster,
                        ],
                      ),
                    ),

                  Expanded(
                    child: IndexedStack(
                      index: _tabIndex,
                      children: [
                        TrackpadTab(
                          transport: _transport,
                          settings: _settings,
                        ),
                        KeyboardTab(
                          transport: _transport,
                          voiceService: _voiceService,
                          settings: _settings,
                          focusKeyboardSignal: _focusKeyboardSignal,
                        ),
                        ControllerTab(
                          transport: _transport,
                          settings: _settings,
                        ),
                      ],
                    ),
                  ),

                  if (!isLandscape && !hideChrome)
                    Container(
                      height: 64,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      decoration: BoxDecoration(
                        color: PocketPadColors.surfaceContainerLowest,
                        border: Border(
                          top: BorderSide(color: PocketPadColors.outlineVariant),
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: _BottomNavItem(
                              icon: Icons.mouse,
                              label: 'Mouse',
                              active: _tabIndex == 0,
                              onTap: () {
                                _openedKeyboardViaShortcut = false;
                                setState(() => _tabIndex = 0);
                              },
                            ),
                          ),
                          Expanded(
                            child: _BottomNavItem(
                              icon: Icons.keyboard,
                              label: 'Keyboard',
                              active: _tabIndex == 1,
                              onTap: () {
                                _openedKeyboardViaShortcut = false;
                                setState(() => _tabIndex = 1);
                              },
                            ),
                          ),
                          Expanded(
                            child: _BottomNavItem(
                              icon: Icons.sports_esports,
                              label: 'Controller',
                              active: _tabIndex == 2,
                              onTap: () {
                                _openedKeyboardViaShortcut = false;
                                setState(() => _tabIndex = 2);
                              },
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
    );
  }
}

class _HandOption extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _HandOption({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected
              ? PocketPadColors.primaryContainer
              : PocketPadColors.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? PocketPadColors.primary : PocketPadColors.outlineVariant,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: selected
                ? PocketPadColors.onPrimaryContainer
                : PocketPadColors.onSurface,
          ),
        ),
      ),
    );
  }
}

class _LandscapeTabPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _LandscapeTabPill({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          color: active ? PocketPadColors.primaryContainer : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 16,
              color: active ? PocketPadColors.onPrimaryContainer : PocketPadColors.outline,
            ),
            const SizedBox(width: 4),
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

class _BottomNavItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _BottomNavItem({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = active ? PocketPadColors.primary : PocketPadColors.outline;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            decoration: BoxDecoration(
              color: active
                  ? PocketPadColors.primaryContainer.withValues(alpha: 0.2)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Icon(icon, size: 20, color: color),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
