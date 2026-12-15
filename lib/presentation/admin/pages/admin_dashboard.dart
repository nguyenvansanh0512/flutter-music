import 'package:flutter/material.dart';
import 'package:spotify/presentation/admin/admin_gate.dart';
import 'admin_workspace.dart';

class AdminDashboardPage extends StatelessWidget {
  const AdminDashboardPage({super.key});
  @override
  Widget build(BuildContext context) =>
      const AdminGate(child: AdminWorkspace(initialSection: 5));
}
