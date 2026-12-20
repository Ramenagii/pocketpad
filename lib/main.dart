import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'services/input_transport.dart';
import 'services/voice_service.dart';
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
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF4F8CFF),
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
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

    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Text(
                      'Connect to PC',
                      style: Theme.of(ctx).textTheme.titleMedium,
                    ),
                    const Spacer(),
                    if (_connectionState == HidConnectionState.connected)
                      TextButton(
                        onPressed: () async {
                          await _transport.disconnect();
                          if (ctx.mounted) Navigator.pop(ctx);
                        },
                        child: const Text('Disconnect'),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                OutlinedButton.icon(
                  onPressed: () => _transport.requestDiscoverable(),
                  icon: const Icon(Icons.bluetooth_searching),
                  label: const Text('Make Phone Discoverable (Pair New PC)'),
                ),
                const SizedBox(height: 8),
                if (hosts.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Text(
                      'No paired PCs found. Tap "Make Phone Discoverable" above, then pair from Windows Bluetooth settings.',
                      textAlign: TextAlign.center,
                    ),
                  )
                else
                  Flexible(
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: hosts.length,
                      itemBuilder: (_, i) {
                        final h = hosts[i];
                        return ListTile(
                          leading: const Icon(Icons.computer),
                          title: Text(h.name),
                          subtitle: Text(h.address),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () async {
                            Navigator.pop(ctx);
                            await _transport.connect(h.address);
                          },
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final statusColor = switch (_connectionState) {
      HidConnectionState.connected => Colors.green,
      HidConnectionState.connecting => Colors.orange,
      HidConnectionState.disconnected => cs.outline,
    };
    final statusLabel = switch (_connectionState) {
      HidConnectionState.connected => _connectedName ?? 'Connected',
      HidConnectionState.connecting => 'Connecting...',
      HidConnectionState.disconnected => _hidRegistered ? 'Ready (Tap to Connect)' : 'Offline',
    };

    return Scaffold(
      appBar: AppBar(
        title: const Text('PocketPad'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: ActionChip(
              avatar: Icon(Icons.circle, size: 10, color: statusColor),
              label: Text(statusLabel),
              onPressed: _openConnectSheet,
            ),
          ),
        ],
      ),
      body: IndexedStack(
        index: _tabIndex,
        children: [
          TrackpadTab(transport: _transport),
          KeyboardTab(transport: _transport, voiceService: _voiceService),
          ControllerTab(transport: _transport),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex,
        onDestinationSelected: (i) => setState(() => _tabIndex = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.mouse), label: 'Mouse'),
          NavigationDestination(icon: Icon(Icons.keyboard), label: 'Keyboard'),
          NavigationDestination(icon: Icon(Icons.sports_esports), label: 'Controller'),
        ],
      ),
    );
  }
}
