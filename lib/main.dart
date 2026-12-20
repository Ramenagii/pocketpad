import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'services/input_transport.dart';
import 'services/voice_service.dart';
import 'theme/pocketpad_theme.dart';
import 'widgets/controller_tab.dart';
import 'widgets/keyboard_tab.dart';
import 'widgets/trackpad_tab.dart';

void main() {
  runApp(const PocketPadApp());
}

class PocketPadApp extends StatelessWidget {
  const PocketPadApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'PocketPad',
      debugShowCheckedModeBanner: false,
      theme: buildPocketPadTheme(),
      home: const PocketPadHome(),
    );
  }
}

class PocketPadHome extends StatefulWidget {
  const PocketPadHome({super.key});

  @override
  State<PocketPadHome> createState() => _PocketPadHomeState();
}

class _PocketPadHomeState extends State<PocketPadHome> {
  late final InputTransport _transport;
  late final VoiceService _voiceService;
  StreamSubscription<HidStatusEvent>? _sub;

  int _tabIndex = 0;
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
      setState(() {
        _connectionState = ev.connectionState;
        if (ev.deviceName != null) _connectedName = ev.deviceName;
        if (ev.deviceAddress != null) _connectedAddress = ev.deviceAddress;
        if (ev.registered != null) _hidRegistered = ev.registered!;
      });
      if (ev.errorMessage != null && mounted) {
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
    super.dispose();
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
            side: const BorderSide(color: PocketPadColors.outlineVariant),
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
                      const Expanded(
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
                        icon: const Icon(Icons.close, size: 20, color: PocketPadColors.outline),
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
                        child: const Row(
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
                    const Padding(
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
                                            style: const TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.w600,
                                              color: PocketPadColors.onSurface,
                                            ),
                                          ),
                                          Text(
                                            h.address,
                                            style: const TextStyle(
                                              fontFamily: 'monospace',
                                              fontSize: 12,
                                              color: PocketPadColors.outline,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (isThisConnected)
                                      const Text(
                                        'Connected',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w500,
                                          color: PocketPadColors.connected,
                                        ),
                                      )
                                    else
                                      const Icon(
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
                  const Text(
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
                          child: const Text(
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
                          side: const BorderSide(color: PocketPadColors.outlineVariant),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: const Text('Close'),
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

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            // Persistent Top App Bar (Portrait + Landscape adaptive)
            Container(
              height: isLandscape ? 48 : 56,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: const BoxDecoration(
                color: PocketPadColors.surface,
                border: Border(
                  bottom: BorderSide(color: PocketPadColors.outlineVariant),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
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
                  ),
                  if (isLandscape)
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
                    ),
                  GestureDetector(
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
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: PocketPadColors.onSurface,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),

            Expanded(
              child: IndexedStack(
                index: _tabIndex,
                children: [
                  TrackpadTab(transport: _transport),
                  KeyboardTab(transport: _transport, voiceService: _voiceService),
                  ControllerTab(transport: _transport),
                ],
              ),
            ),

            if (!isLandscape)
              Container(
                height: 64,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                decoration: const BoxDecoration(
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
                        onTap: () => setState(() => _tabIndex = 0),
                      ),
                    ),
                    Expanded(
                      child: _BottomNavItem(
                        icon: Icons.keyboard,
                        label: 'Keyboard',
                        active: _tabIndex == 1,
                        onTap: () => setState(() => _tabIndex = 1),
                      ),
                    ),
                    Expanded(
                      child: _BottomNavItem(
                        icon: Icons.sports_esports,
                        label: 'Controller',
                        active: _tabIndex == 2,
                        onTap: () => setState(() => _tabIndex = 2),
                      ),
                    ),
                  ],
                ),
              ),
          ],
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
