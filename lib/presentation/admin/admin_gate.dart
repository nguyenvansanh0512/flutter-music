import 'dart:async';
import 'package:flutter/material.dart';
import 'package:spotify/data/services/admin_workspace_service.dart';
import 'package:spotify/service_locator.dart';

class AdminGate extends StatefulWidget {
  final Widget child;
  const AdminGate({super.key, required this.child});
  @override
  State<AdminGate> createState() => _AdminGateState();
}

class _AdminGateState extends State<AdminGate> {
  StreamSubscription<String?>? subscription;
  int generation = 0;
  bool? allowed;
  @override
  void initState() {
    super.initState();
    if (sl.isRegistered<AdminWorkspaceService>()) {
      final service = sl<AdminWorkspaceService>();
      var current = service.owner;
      subscription = service.changes.distinct().listen((owner) {
        if (owner != current) {
          current = owner;
          check();
        }
      });
    }
    check();
  }

  Future<void> check() async {
    final request = ++generation;
    if (mounted) setState(() => allowed = null);
    bool ok = false;
    try {
      if (sl.isRegistered<AdminWorkspaceService>()) {
        ok = await sl<AdminWorkspaceService>().authorized();
      }
    } catch (_) {
      ok = false;
    }
    if (mounted && request == generation) setState(() => allowed = ok);
  }

  @override
  void dispose() {
    ++generation;
    subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => allowed == true
      ? widget.child
      : Scaffold(
          appBar: AppBar(title: const Text('Admin workspace')),
          body: Center(
              child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: allowed == null
                      ? const CircularProgressIndicator()
                      : Column(mainAxisSize: MainAxisSize.min, children: [
                          const Icon(Icons.lock_outline, size: 48),
                          const SizedBox(height: 16),
                          const Text('Admin permission required',
                              textAlign: TextAlign.center),
                          const SizedBox(height: 12),
                          FilledButton(
                              onPressed: check,
                              child: const Text('Check access again'))
                        ]))));
}
