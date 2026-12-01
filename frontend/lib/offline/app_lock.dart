import 'package:flutter/material.dart';
import 'package:local_auth/local_auth.dart';

/// Asks for the phone's own screen lock (PIN, pattern, password or fingerprint).
abstract class DeviceUnlock {
  /// True when unlocked, or when the phone has no screen lock to ask for.
  Future<bool> unlock();
}

class LocalAuthUnlock implements DeviceUnlock {
  final _auth = LocalAuthentication();

  @override
  Future<bool> unlock() async {
    try {
      if (!await _auth.isDeviceSupported()) return true; // no screen lock set on this phone
      return await _auth.authenticate(localizedReason: 'Unlock Anecnotes', persistAcrossBackgrounding: true);
    } catch (e) {
      debugPrint('Device unlock failed: $e');
      return false;
    }
  }
}

/// Keeps a remembered sign-in behind the phone's screen lock: asked when the app opens with a saved session and
/// when it comes back after [relockAfter] in the background. Student records stay hidden until unlocked.
class AppLockGate extends StatefulWidget {
  const AppLockGate({
    super.key,
    required this.unlock,
    required this.lockedAtStart,
    required this.child,
    this.relockAfter = const Duration(minutes: 5),
  });

  final DeviceUnlock unlock;
  final bool lockedAtStart;
  final Widget child;
  final Duration relockAfter;

  @override
  State<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends State<AppLockGate> with WidgetsBindingObserver {
  late bool _locked = widget.lockedAtStart;
  bool _asking = false;
  DateTime? _leftAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (_locked) WidgetsBinding.instance.addPostFrameCallback((_) => _ask());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_asking) return; // the unlock prompt itself pauses the app
    if (state == AppLifecycleState.paused) _leftAt = DateTime.now();
    if (state == AppLifecycleState.resumed && _leftAt != null) {
      if (DateTime.now().difference(_leftAt!) >= widget.relockAfter) {
        setState(() => _locked = true);
        _ask();
      }
      _leftAt = null;
    }
  }

  Future<void> _ask() async {
    if (_asking) return;
    _asking = true;
    final ok = await widget.unlock.unlock();
    _asking = false;
    if (mounted && ok) setState(() => _locked = false);
  }

  @override
  Widget build(BuildContext context) {
    if (!_locked) return widget.child;
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.lock_outline, size: 56),
              const SizedBox(height: 12),
              Text('Anecnotes is locked', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 8),
              const Text('Use your phone\'s screen lock to open it.', textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton.icon(
                key: const Key('unlock'),
                onPressed: _ask,
                icon: const Icon(Icons.lock_open),
                label: const Text('Unlock'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
