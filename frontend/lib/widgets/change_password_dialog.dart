import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../app_scope.dart';

/// Change my password (US-03). Pops true when changed; other devices are signed out by the server.
class ChangePasswordDialog extends StatefulWidget {
  const ChangePasswordDialog({super.key});

  @override
  State<ChangePasswordDialog> createState() => _ChangePasswordDialogState();
}

class _ChangePasswordDialogState extends State<ChangePasswordDialog> {
  final _current = TextEditingController();
  final _new = TextEditingController();
  final _confirm = TextEditingController();
  ApiException? _error;
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [_current, _new, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await AppScope.of(context).auth.api.post('/auth/password', {
        'current_password': _current.text,
        'password': _new.text,
        'password_confirmation': _confirm.text,
      });
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    InputDecoration deco(String label, String field) =>
        InputDecoration(labelText: label, errorText: _error?.fieldError(field), errorMaxLines: 3);
    return AlertDialog(
      title: const Text('Change password'),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const Key('current-password'),
              controller: _current,
              obscureText: true,
              decoration: deco('Current password', 'current_password'),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('new-password'),
              controller: _new,
              obscureText: true,
              decoration: deco('New password (at least 10 characters)', 'password'),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('confirm-password'),
              controller: _confirm,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Repeat the new password'),
            ),
            if (_error != null && _error!.errors.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(_error!.message, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        FilledButton(key: const Key('save-password'), onPressed: _saving ? null : _save, child: const Text('Change')),
      ],
    );
  }
}
