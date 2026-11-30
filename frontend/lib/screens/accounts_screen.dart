import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../app_scope.dart';

/// Admin: create, lock, deactivate and reset staff accounts (US-02). Locking, deactivating and resetting sign the
/// user out everywhere; every change is audit-logged by the server.
class AccountsScreen extends StatefulWidget {
  const AccountsScreen({super.key});

  @override
  State<AccountsScreen> createState() => _AccountsScreenState();
}

class _AccountsScreenState extends State<AccountsScreen> {
  List<Map<String, dynamic>>? _users;
  String? _error;

  ApiClient get _api => AppScope.of(context).auth.api;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    try {
      final j = await _api.get('/users', query: {'per_page': '100'});
      setState(() {
        _users = [for (final u in j['data'] as List) u as Map<String, dynamic>];
        _error = null;
      });
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    }
  }

  Future<void> _change(Map<String, dynamic> u, Map<String, dynamic> body, String done) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await _api.patch('/users/${u['id']}', body);
      messenger.showSnackBar(SnackBar(content: Text(done)));
      _load();
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _act(Map<String, dynamic> u, String action) async {
    final name = u['name'];
    switch (action) {
      case 'lock':
        final until = DateTime.now().add(const Duration(days: 1)).toUtc().toIso8601String();
        return _change(u, {'locked_until': until}, '$name is locked for 24 hours and signed out.');
      case 'unlock':
        return _change(u, {'locked_until': null}, '$name is unlocked.');
      case 'deactivate':
        final ok = await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: Text('Deactivate $name?'),
            content: const Text('They are signed out at once and cannot sign in until reactivated.'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
              FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Deactivate')),
            ],
          ),
        );
        if (ok == true) return _change(u, {'is_active': false}, '$name is deactivated.');
      case 'activate':
        return _change(u, {'is_active': true}, '$name is active again.');
      case 'reset':
        final pw = await _askPassword('Reset password for $name');
        if (pw != null) return _change(u, {'password': pw}, 'Password reset. Give $name the temporary password.');
    }
  }

  Future<String?> _askPassword(String title) {
    final c = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          key: const Key('temp-password'),
          controller: c,
          decoration: const InputDecoration(labelText: 'Temporary password (min. 10 characters)'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => c.text.length >= 10 ? Navigator.pop(ctx, c.text) : null,
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  Future<void> _create() async {
    final created = await showDialog<bool>(context: context, builder: (_) => const _CreateAccountDialog());
    if (created == true) _load();
  }

  @override
  Widget build(BuildContext context) {
    final users = _users;
    return Scaffold(
      appBar: AppBar(title: const Text('Accounts')),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'new-account',
        onPressed: _create,
        icon: const Icon(Icons.person_add),
        label: const Text('New account'),
      ),
      body: _error != null
          ? Center(child: Text(_error!))
          : users == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              children: [
                for (final u in users)
                  ListTile(
                    leading: Icon(u['is_active'] == true ? Icons.person : Icons.person_off),
                    title: Text('${u['name']}'),
                    subtitle: Text('${u['email']} · ${u['role']}${_status(u)}'),
                    trailing: PopupMenuButton<String>(
                      key: Key('user-menu-${u['id']}'),
                      onSelected: (a) => _act(u, a),
                      itemBuilder: (_) => [
                        if (_locked(u))
                          const PopupMenuItem(value: 'unlock', child: Text('Unlock'))
                        else
                          const PopupMenuItem(value: 'lock', child: Text('Lock for 24 hours')),
                        if (u['is_active'] == true)
                          const PopupMenuItem(value: 'deactivate', child: Text('Deactivate'))
                        else
                          const PopupMenuItem(value: 'activate', child: Text('Reactivate')),
                        const PopupMenuItem(value: 'reset', child: Text('Reset password')),
                      ],
                    ),
                  ),
                const SizedBox(height: 80),
              ],
            ),
    );
  }

  static bool _locked(Map<String, dynamic> u) {
    final until = u['locked_until'] as String?;
    return until != null && DateTime.parse(until).isAfter(DateTime.now());
  }

  static String _status(Map<String, dynamic> u) {
    if (u['is_active'] != true) return ' · deactivated';
    if (_locked(u)) return ' · locked';
    return '';
  }
}

class _CreateAccountDialog extends StatefulWidget {
  const _CreateAccountDialog();

  @override
  State<_CreateAccountDialog> createState() => _CreateAccountDialogState();
}

class _CreateAccountDialogState extends State<_CreateAccountDialog> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  String _role = 'teacher';
  Map<String, List<String>> _errors = {};
  String? _error;
  bool _saving = false;

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await AppScope.of(context).auth.api.post('/users', {
        'name': _name.text.trim(),
        'email': _email.text.trim(),
        'role': _role,
        'password': _password.text,
      });
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      setState(() {
        _errors = e.errors;
        _error = e.errors.isEmpty ? e.message : null;
        _saving = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('New account'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            key: const Key('new-name'),
            controller: _name,
            decoration: InputDecoration(labelText: 'Name', errorText: _errors['name']?.first),
          ),
          TextField(
            key: const Key('new-email'),
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            decoration: InputDecoration(labelText: 'Email', errorText: _errors['email']?.first),
          ),
          DropdownButtonFormField<String>(
            initialValue: _role,
            decoration: const InputDecoration(labelText: 'Role'),
            items: const [
              DropdownMenuItem(value: 'teacher', child: Text('Teacher / adviser')),
              DropdownMenuItem(value: 'guidance', child: Text('Guidance')),
              DropdownMenuItem(value: 'admin', child: Text('Admin')),
            ],
            onChanged: (v) => setState(() => _role = v!),
          ),
          TextField(
            key: const Key('new-password'),
            controller: _password,
            decoration: InputDecoration(
              labelText: 'Temporary password (min. 10 characters)',
              errorText: _errors['password']?.first,
            ),
          ),
          if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
        ],
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
      FilledButton(onPressed: _saving ? null : _save, child: const Text('Create')),
    ],
  );
}
