import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'api/anecdote_repository.dart';
import 'api/api_client.dart';
import 'app_scope.dart';
import 'auth/auth_controller.dart';
import 'offline/app_lock.dart';
import 'offline/connection_bar.dart';
import 'offline/offline_sync.dart';
import 'screens/home_shell.dart';
import 'screens/login_screen.dart';

Future<void> main() async {
  // Secure storage uses a platform channel, which needs the binding before runApp.
  WidgetsFlutterBinding.ensureInitialized();
  final api = ApiClient();
  // Android: offline mode and a changeable server address. The web app is served by the server itself.
  final sync = kIsWeb ? null : OfflineSync(api, SecureLocalStore());
  await sync?.load();
  final auth = AuthController(api, SecureTokenStore())..restore();
  runApp(
    AnecnotesApp(
      auth: auth,
      anecdotes: AnecdoteRepository(api),
      sync: sync,
      unlock: kIsWeb ? null : LocalAuthUnlock(),
    ),
  );
}

const brandColor = Color(0xFF1F3864);

class AnecnotesApp extends StatelessWidget {
  AnecnotesApp({super.key, required this.auth, required this.anecdotes, this.sync, this.unlock});

  final AuthController auth;
  final AnecdoteRepository anecdotes;
  final OfflineSync? sync;

  /// Android: the phone's screen lock guards a remembered sign-in. Null on the web and in most tests.
  final DeviceUnlock? unlock;
  final _navigatorKey = GlobalKey<NavigatorState>();

  @override
  Widget build(BuildContext context) {
    return AppScope(
      auth: auth,
      anecdotes: anecdotes,
      sync: sync,
      child: MaterialApp(
        navigatorKey: _navigatorKey,
        title: 'Anecnotes',
        // Android: the connection bar sits under every screen, including sign-in.
        builder: sync == null
            ? null
            : (context, child) => Column(
                children: [
                  Expanded(child: MediaQuery.removePadding(context: context, removeBottom: true, child: child!)),
                  ConnectionBar(sync: sync!, navigatorKey: _navigatorKey),
                ],
              ),
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: brandColor),
          appBarTheme: const AppBarTheme(backgroundColor: brandColor, foregroundColor: Colors.white),
          inputDecorationTheme: const InputDecorationTheme(border: OutlineInputBorder()),
        ),
        home: ListenableBuilder(
          listenable: auth,
          builder: (context, _) => switch (auth.status) {
            AuthStatus.unknown => const Scaffold(body: Center(child: CircularProgressIndicator())),
            AuthStatus.signedOut => const LoginScreen(),
            AuthStatus.signedIn =>
              unlock == null
                  ? const HomeShell()
                  : AppLockGate(unlock: unlock!, lockedAtStart: auth.restoredFromStorage, child: const HomeShell()),
            AuthStatus.needsConnection => _NeedsConnection(auth: auth),
          },
        ),
      ),
    );
  }
}

/// Offline for longer than the school allows: nothing is deleted, but the app needs the server once.
class _NeedsConnection extends StatelessWidget {
  const _NeedsConnection({required this.auth});

  final AuthController auth;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off, size: 56),
            const SizedBox(height: 12),
            Text('Connect to continue', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(
              'This phone has not reached the server for more than ${auth.offlineDays} days, the limit set by '
              'your school. Connect to the internet to keep using Anecnotes. Nothing on this phone was deleted.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton(key: const Key('retry-connection'), onPressed: auth.restore, child: const Text('Try again')),
          ],
        ),
      ),
    ),
  );
}
