import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'conflict_screen.dart';
import 'offline_sync.dart';

/// Bottom strip on every screen of the Android app: online state, unsynced items, "Sync now" and the server
/// address, which can be changed here because the temporary tunnel URL changes when the server restarts.
class ConnectionBar extends StatelessWidget {
  const ConnectionBar({super.key, required this.sync, required this.navigatorKey});

  final OfflineSync sync;

  /// The bar sits outside the app's navigator, so dialogs open through this key.
  final GlobalKey<NavigatorState> navigatorKey;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: sync,
      builder: (context, _) {
        final status = [
          sync.online ? 'Online' : 'Offline',
          if (sync.syncing)
            'syncing…'
          else if (sync.pending > 0)
            '${sync.pending} waiting to sync'
          else if (sync.lastSync != null)
            'synced ${DateFormat.jm().format(sync.lastSync!)}',
        ].join(' · ');
        return Material(
          color: sync.online ? theme.colorScheme.surfaceContainerHighest : theme.colorScheme.errorContainer,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(
                children: [
                  Icon(sync.online ? Icons.cloud_done_outlined : Icons.cloud_off, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(status, key: const Key('sync-status'), style: theme.textTheme.labelMedium),
                        Text(sync.serverLabel, style: theme.textTheme.labelSmall, overflow: TextOverflow.ellipsis),
                      ],
                    ),
                  ),
                  if (sync.conflicts.isNotEmpty)
                    TextButton.icon(
                      key: const Key('conflicts'),
                      icon: Icon(Icons.call_split, color: theme.colorScheme.error),
                      label: Text('${sync.conflicts.length} conflict${sync.conflicts.length == 1 ? '' : 's'}'),
                      onPressed: () => navigatorKey.currentState?.push(
                        MaterialPageRoute<void>(builder: (_) => ConflictScreen(sync: sync)),
                      ),
                    ),
                  if (sync.needsStaleReview)
                    TextButton(key: const Key('review-old'), onPressed: _reviewOld, child: const Text('Review')),
                  if (sync.failures.isNotEmpty)
                    IconButton(
                      // No tooltips here: the bar sits outside the navigator's overlay.
                      icon: Icon(Icons.warning_amber, color: theme.colorScheme.error, semanticLabel: 'Items the server refused'),
                      onPressed: () => _showFailures(),
                    ),
                  if (sync.pending > 0 && !sync.syncing && !sync.needsStaleReview)
                    TextButton(key: const Key('sync-now'), onPressed: sync.syncNow, child: const Text('Sync now')),
                  IconButton(
                    key: const Key('server-address'),
                    icon: const Icon(Icons.edit_location_alt_outlined, semanticLabel: 'Server address'),
                    onPressed: () => _editServer(),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  void _editServer() {
    final context = navigatorKey.currentContext;
    if (context != null) showDialog<void>(context: context, builder: (_) => ServerDialog(sync: sync));
  }

  /// Unsent records older than a few days (e.g. a phone found again): send them, or drop them for the server's data.
  void _reviewOld() {
    final context = navigatorKey.currentContext;
    final oldest = sync.oldestQueued;
    if (context == null || oldest == null) return;
    showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Old records on this phone'),
        content: Text(
          'This phone has ${sync.pending} record(s) that never reached the server, the oldest from '
          '${DateFormat('MMM d, h:mm a').format(oldest)}.\n\n'
          'Send them: new anecdotes are added; anything changed on the server since will be shown as a conflict '
          'for you to decide.\n\nDiscard them: the server\'s data stays as it is.',
        ),
        actions: [
          TextButton(
            key: const Key('discard-old'),
            onPressed: () {
              sync.discardQueue();
              Navigator.pop(c);
            },
            child: const Text('Discard them'),
          ),
          FilledButton(
            key: const Key('send-old'),
            onPressed: () {
              sync.approveStale();
              Navigator.pop(c);
            },
            child: const Text('Send them'),
          ),
        ],
      ),
    );
  }

  void _showFailures() {
    final context = navigatorKey.currentContext;
    if (context == null) return;
    showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Not synced'),
        content: SingleChildScrollView(
          child: Text(
            'The server refused these items. They were not saved; enter them again if needed.\n\n'
            '${sync.failures.join('\n\n')}',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              sync.clearFailures();
              Navigator.pop(c);
            },
            child: const Text('Clear'),
          ),
        ],
      ),
    );
  }
}

/// Type or paste the server address, test it, save it.
class ServerDialog extends StatefulWidget {
  const ServerDialog({super.key, required this.sync});

  final OfflineSync sync;

  @override
  State<ServerDialog> createState() => _ServerDialogState();
}

class _ServerDialogState extends State<ServerDialog> {
  late final _address = TextEditingController(text: widget.sync.serverLabel);
  String? _result;
  bool _ok = false;
  bool _busy = false;

  Uri? _parse() {
    try {
      return OfflineSync.normalizeServer(_address.text);
    } on FormatException catch (e) {
      setState(() => _result = e.message);
      return null;
    }
  }

  Future<void> _test() async {
    final uri = _parse();
    if (uri == null) return;
    setState(() => _busy = true);
    final problem = await widget.sync.testServer(uri);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _ok = problem == null;
      _result = problem ?? 'Connected.';
    });
  }

  Future<void> _save() async {
    final uri = _parse();
    if (uri == null) return;
    await widget.sync.setServer(uri);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Server address'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Ask your administrator for the current address. It changes when the server restarts.'),
        const SizedBox(height: 12),
        TextField(
          key: const Key('server-field'),
          controller: _address,
          keyboardType: TextInputType.url,
          autocorrect: false,
          decoration: const InputDecoration(labelText: 'Address', hintText: 'abc.trycloudflare.com'),
          onChanged: (_) => setState(() => _result = null),
        ),
        if (_result != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              _result!,
              style: TextStyle(color: _ok ? Colors.green.shade700 : Theme.of(context).colorScheme.error),
            ),
          ),
      ],
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
      TextButton(onPressed: _busy ? null : _test, child: const Text('Test')),
      FilledButton(key: const Key('server-save'), onPressed: _save, child: const Text('Save')),
    ],
  );
}
