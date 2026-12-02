import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/perms.dart';
import '../core/store.dart';
import '../core/util.dart';
import '../ui.dart';
import 'forms.dart';
import 'notifications_screen.dart';
import 'reports_screen.dart';
import 'users_screen.dart';
import 'backup_screen.dart';


/// One module of the app (a tile on the phone dashboard, an entry in the Windows sidebar).
class Module {
  final IconData icon;
  final String label;
  final Color color;
  final bool Function() visible;
  final Widget Function() build;
  final bool badge; // pending-approval badge
  const Module(this.icon, this.label, this.color, this.visible, this.build, {this.badge = false});
}

List<Module> allModules() => [
      Module(Icons.people_alt_rounded, 'Services and rates', const Color(0xFF2F6AE0), () => Perms.canRead(tService), () => EntityListScreen(spec: specService)),
      Module(Icons.receipt_long_rounded, 'Referring doctors', const Color(0xFF2EA66B), () => Perms.canRead(tReferrer), () => EntityListScreen(spec: specReferrer)),
      Module(Icons.inventory_2_rounded, 'Bookings and bills', const Color(0xFFF08A24), () => Perms.canRead(tBooking), () => EntityListScreen(spec: specBooking, prefill: {'bookDate': dateStr(today())})),
      Module(Icons.event_note_rounded, 'Reports', const Color(0xFF8B6CF0), () => Perms.canRead(tReport), () => EntityListScreen(spec: specReport)),
      Module(Icons.assignment_rounded, 'Equipment', const Color(0xFFE5484D), () => Perms.canRead(tEquipment), () => EntityListScreen(spec: specEquipment)),

      Module(Icons.apartment_rounded, 'Branches', const Color(0xFF8B6CF0), () => Perms.canRead(tUnit), () => EntityListScreen(spec: specUnit)),
      Module(Icons.notifications_active_rounded, 'Alerts', accentViolet, () => true, () => const NotificationsScreen()),
      Module(Icons.insights_rounded, 'Reports', accentSky, () => Perms.reports, () => const ReportsScreen()),
      Module(Icons.manage_accounts_rounded, 'Users', accentViolet, () => AppState.instance.isAdmin, () => const UsersScreen()),
      Module(Icons.how_to_reg_rounded, 'Approvals', accentPink, () => AppState.instance.isAdmin, () => const UsersScreen(), badge: true),
      Module(Icons.backup_rounded, 'Backup', accentGreen, () => true, () => const BackupScreen()),
    ];

List<Module> visibleModules() => [for (final m in allModules()) if (m.visible()) m];

/// "+" shortcuts. Only what this person's roles may add.
List<(IconData, String, Color, Widget Function())> quickAddItems() => [
      if (Perms.canWrite(tService)) (Icons.people_alt_rounded, 'Add service', const Color(0xFF2F6AE0), () => EntityEditScreen(spec: specService)),
      if (Perms.canWrite(tReferrer)) (Icons.receipt_long_rounded, 'Add referring doctor', const Color(0xFF2EA66B), () => EntityEditScreen(spec: specReferrer)),
      if (Perms.canWrite(tBooking)) (Icons.inventory_2_rounded, 'Add booking', const Color(0xFFF08A24), () => EntityEditScreen(spec: specBooking, prefill: {'bookDate': dateStr(today())})),
      if (Perms.canWrite(tReport)) (Icons.event_note_rounded, 'Add report', const Color(0xFF8B6CF0), () => EntityEditScreen(spec: specReport)),
      if (Perms.canWrite(tEquipment)) (Icons.assignment_rounded, 'Add equipment', const Color(0xFFE5484D), () => EntityEditScreen(spec: specEquipment)),

    ];
