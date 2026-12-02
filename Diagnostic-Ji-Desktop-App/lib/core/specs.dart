import 'package:flutter/material.dart';

import 'app_state.dart';
import 'db.dart';
import 'perms.dart';
import 'store.dart';
import 'util.dart';
import '../widgets.dart';

// ====================================================================== record types
const tUnit = 'unit'; // branch / department: the scope a person is assigned to
const tService = 'service';
const tReferrer = 'referrer';
const tBooking = 'booking';
const tReport = 'report';
const tEquipment = 'equipment';
const tAudit = 'audit';
const tSettings = 'settings';
const entityTypes = {tUnit, tService, tReferrer, tBooking, tReport, tEquipment, tAudit, tSettings};
/// Types where the newest write simply wins (no conflict dialog).
const lastWriterWinsTypes = {tAudit, tSettings};
/// Types that must reach a new device before the records that refer to them.
const syncFirstTypes = {tUnit, tService, tReferrer, tEquipment};

// ====================================================================== field model
enum FT { text, multiline, number, money, date, time, choice, ref, multiref, flag, phone, email }

class Fld {
  final String key, label;
  final FT t;
  final List<String> opts;
  final String? ref; // record type this field points to
  final bool req;
  final String? hint;
  final String? def;
  const Fld(this.key, this.label, this.t, {this.opts = const [], this.ref, this.req = false, this.hint, this.def});
}

/// A one-tap workflow button on a record (Approve, Resolve, Check out ...): sets fields and saves.
class RecAction {
  final String label;
  final IconData icon;
  final Set<String>? roles; // null = anyone who may edit the record
  final bool Function(Rec) visible;
  final Map<String, dynamic> Function(Rec) apply;
  final String? confirm;
  const RecAction(this.label, this.icon, this.visible, this.apply, {this.roles, this.confirm});
}

/// Records of another type that point to this one (replies of a ticket, movements of an item ...), shown on the detail screen.
class ChildDef {
  final String type, refKey, label;
  const ChildDef(this.type, this.refKey, this.label);
}

typedef SpecBefore = Future<Map<String, dynamic>?> Function(Map<String, dynamic> data, Rec? existing);
typedef SpecAfter = Future<void> Function(Rec rec);

/// 0 = none, 1 = fine (green), 2 = soon (orange), 3 = overdue / expired (light red).
Color? alertTint(int level) => switch (level) { 3 => const Color(0xFFFFDADA), 2 => const Color(0xFFFFE8CC), 1 => const Color(0xFFDDF3E1), _ => null };
Color alertColor(int level) => switch (level) { 3 => const Color(0xFFE5484D), 2 => const Color(0xFFF08A24), _ => const Color(0xFF2EA66B) };

class Spec {
  final String type, title, plural;
  final IconData icon;
  final Color color;
  final List<Fld> fields;
  final String Function(Rec) titleOf;
  final String Function(Rec) subtitleOf;
  final String? statusKey; // field shown as a coloured chip
  final String? numberPrefix; // e.g. 'TKT' -> TKT-2026-001 in field `no`
  final String? dateKey; // used to sort
  final bool descending;
  final int Function(Rec)? alert; // colour coding of a row (see alertTint)
  final List<RecAction> actions;
  final List<ChildDef> children;
  final SpecBefore? beforeSave;
  final SpecAfter? afterSave;
  final int? alertRecent; // the Alerts screen only lists records of the last N days (history types)
  final String? privType; // (not used by the generated apps)
  final List<Fld> privFields;
  const Spec({
    required this.type, required this.title, required this.plural, required this.icon, required this.color, required this.fields,
    required this.titleOf, required this.subtitleOf, this.statusKey, this.numberPrefix, this.dateKey, this.descending = false,
    this.alert, this.actions = const [], this.children = const [], this.beforeSave, this.afterSave, this.alertRecent, this.privType, this.privFields = const [],
  });

  Fld? field(String k) {
    for (final f in [...fields, ...privFields]) {
      if (f.key == k) return f;
    }
    return null;
  }
}

String _s(Rec r, String k) => r.s(k);

/// 1234567.5 -> "12,34,567.50" (Indian digit grouping).
String money(num v) {
  final neg = v < 0;
  final parts = v.abs().toStringAsFixed(2).split('.');
  var i = parts[0];
  if (i.length > 3) {
    final last3 = i.substring(i.length - 3);
    var rest = i.substring(0, i.length - 3);
    final g = <String>[];
    while (rest.length > 2) {
      g.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) g.insert(0, rest);
    i = '${g.join(',')},$last3';
  }
  return '${neg ? '-' : ''}$i.${parts[1]}';
}

/// Colour of a status chip.
Color statusColor(String s) {
  const green = {'Active', 'Approved', 'Completed', 'Resolved', 'Closed', 'Done', 'Present', 'Received', 'Valid', 'Delivered', 'Paid', 'Available', 'Verified', 'Passed', 'Fixed'};
  const orange = {'Pending', 'Planned', 'Requested', 'Submitted', 'New', 'Open', 'In progress', 'In Progress', 'On hold', 'On Hold', 'Assigned', 'Waiting', 'Late', 'Half day', 'Draft', 'Scheduled', 'Due soon', 'Low stock'};
  const red = {'Rejected', 'Cancelled', 'Inactive', 'Absent', 'Overdue', 'Expired', 'Breached', 'Urgent', 'Failed', 'Out of stock', 'Suspended'};
  if (green.contains(s)) return const Color(0xFF2E9E5B);
  if (orange.contains(s)) return const Color(0xFFE08A00);
  if (red.contains(s)) return const Color(0xFFD64545);
  return const Color(0xFF3F7FEA);
}

double num_(Rec r, String k) => double.tryParse(r.s(k)) ?? 0;
String _joinNonEmpty(Iterable<String> a, [String sep = ' · ']) => a.where((x) => x.trim().isNotEmpty).join(sep);
int daysTo(String? date) {
  final d = parseDate(date);
  return d == null ? 99999 : d.difference(today()).inDays;
}
/// Light red when the date has passed, orange when it is within [soon] days, green otherwise (0 when there is no date).
int dateAlert(String? date, [int soon = 10]) {
  if (date == null || date.isEmpty) return 0;
  final n = daysTo(date);
  return n < 0 ? 3 : (n <= soon ? 2 : 1);
}

// ====================================================================== choices
const serviceDepartment = ['X-ray', 'Ultrasound', 'CT', 'MRI', 'Pathology', 'ECG', 'Other'];
const bookingMode = ['Cash', 'UPI', 'Card', 'Bank transfer', 'Insurance', 'Other'];
const bookingStatus = ['Booked', 'Sample taken', 'Performed', 'Report ready', 'Delivered', 'Cancelled'];
const reportStatus = ['Pending', 'Signed', 'Delivered'];
const equipmentStatus = ['Working', 'Down', 'Maintenance'];

final specUnit = Spec(
  type: tUnit, title: 'Branch', plural: 'Branches', icon: Icons.apartment_rounded, color: const Color(0xFF8B6CF0),
  fields: const [
    Fld('name', 'Name', FT.text, req: true),
    Fld('code', 'Code', FT.text),
    Fld('address', 'Address / location', FT.multiline),
    Fld('head', 'Head / in-charge', FT.text),
  ],
  titleOf: (r) => _s(r, 'name'), subtitleOf: (r) => _joinNonEmpty([_s(r, 'code'), _s(r, 'head')]),
);

final specService = Spec(
  type: tService, title: 'Service', plural: 'Services and rates', icon: Icons.people_alt_rounded, color: const Color(0xFF2F6AE0),
  fields: [
    Fld('name', 'Name', FT.text, req: true),
    Fld('department', 'Department', FT.choice, opts: serviceDepartment, def: 'Pathology'),
    Fld('price', 'Price', FT.money),
    Fld('prep', 'Prep', FT.text),
    Fld('turnaroundHours', 'Turnaround hours', FT.number, def: '24'),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('name')]),
  subtitleOf: (r) => _joinNonEmpty([r.s('department'), (r.s('price').isEmpty ? '' : money(num_(r, 'price'))), r.s('prep')]),
  beforeSave: serviceBefore,
);

final specReferrer = Spec(
  type: tReferrer, title: 'Referring doctor', plural: 'Referring doctors', icon: Icons.receipt_long_rounded, color: const Color(0xFF2EA66B),
  fields: [
    Fld('name', 'Name', FT.text, req: true),
    Fld('mobile', 'Mobile', FT.phone),
    Fld('sharePct', 'Share %', FT.number),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('name')]),
  subtitleOf: (r) => _joinNonEmpty([r.s('mobile'), r.s('sharePct')]),
  
);

final specBooking = Spec(
  type: tBooking, title: 'Booking', plural: 'Bookings and bills', icon: Icons.inventory_2_rounded, color: const Color(0xFFF08A24),
  fields: [
    Fld('patient', 'Patient', FT.text, req: true),
    Fld('mobile', 'Mobile', FT.phone),
    Fld('serviceId', 'Service', FT.ref, ref: tService, req: true),
    Fld('referrerId', 'Referring doctor', FT.ref, ref: tReferrer),
    Fld('bookDate', 'Book date', FT.date, req: true),
    Fld('slot', 'Slot', FT.time),
    Fld('price', 'Price', FT.money),
    Fld('discount', 'Discount', FT.money),
    Fld('total', 'Total', FT.money),
    Fld('paid', 'Paid', FT.money),
    Fld('balance', 'Balance', FT.money),
    Fld('mode', 'Mode', FT.choice, opts: bookingMode, def: 'Cash'),
    Fld('status', 'Status', FT.choice, opts: bookingStatus, def: 'Booked'),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('no'), r.s('patient'), r.s('serviceName')]),
  subtitleOf: (r) => _joinNonEmpty([fmtDate(r.s('bookDate')), (r.s('total').isEmpty ? '' : money(num_(r, 'total'))), r.s('status')]),
  statusKey: 'status',
  numberPrefix: 'DGB',
  dateKey: 'bookDate',
  descending: true,
  alert: (r) => bookingAlert(r),
  beforeSave: bookingBefore,
  actions: [
      RecAction('Performed', Icons.biotech_rounded, (r) => r.s('status') == 'Booked' || r.s('status') == 'Sample taken', (r) => {'status': 'Performed'}, roles: {'org_admin', 'manager', 'tech'}, ),
      RecAction('Deliver report', Icons.outbox_rounded, (r) => r.s('status') == 'Report ready', (r) => {'status': 'Delivered'}, roles: {'org_admin', 'manager', 'front'}, ),
    ],
);

final specReport = Spec(
  type: tReport, title: 'Report', plural: 'Reports', icon: Icons.event_note_rounded, color: const Color(0xFF8B6CF0),
  fields: [
    Fld('bookingId', 'Booking', FT.ref, ref: tBooking, req: true),
    Fld('performedBy', 'Performed by', FT.text),
    Fld('machine', 'Machine', FT.text),
    Fld('reportLink', 'Report link', FT.text),
    Fld('findings', 'Findings', FT.multiline),
    Fld('impression', 'Impression', FT.multiline),
    Fld('signedBy', 'Signed by', FT.text),
    Fld('status', 'Status', FT.choice, opts: reportStatus, def: 'Pending'),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('bookingName')]),
  subtitleOf: (r) => _joinNonEmpty([r.s('signedBy'), r.s('status')]),
  statusKey: 'status',
  actions: [
      RecAction('Sign off', Icons.draw_rounded, (r) => r.s('status') == 'Pending', (r) => {'status': 'Signed', 'signedBy': AppState.instance.userName}, roles: {'org_admin', 'manager', 'reporter'}, ),
    ],
);

final specEquipment = Spec(
  type: tEquipment, title: 'Equipment', plural: 'Equipment', icon: Icons.assignment_rounded, color: const Color(0xFFE5484D),
  fields: [
    Fld('name', 'Name', FT.text, req: true),
    Fld('lastCalibration', 'Last calibration', FT.date),
    Fld('nextCalibration', 'Next calibration', FT.date),
    Fld('downtimeNote', 'Downtime note', FT.text),
    Fld('status', 'Status', FT.choice, opts: equipmentStatus, def: 'Working'),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('name')]),
  subtitleOf: (r) => _joinNonEmpty([fmtDate(r.s('lastCalibration')), fmtDate(r.s('nextCalibration')), r.s('downtimeNote')]),
  statusKey: 'status',
  dateKey: 'lastCalibration',
  descending: true,
  alert: (r) => equipmentAlert(r),
);

final Map<String, Spec> specs = {
  tUnit: specUnit,
  tService: specService,
  tReferrer: specReferrer,
  tBooking: specBooking,
  tReport: specReport,
  tEquipment: specEquipment,
};

/// Choices a person may pick (approvals can only be given by the right roles; the spreadsheet script refuses them from anyone else).
List<String> domainOptions(Spec spec, Fld f, Map<String, dynamic> v) {
  if (spec.type == tReport && f.key == 'status' && !Perms.hasAny({'org_admin', 'manager', 'reporter'})) return [for (final o in f.opts) if (o != 'Signed') o];
  return f.opts;
}

/// Called when a field changes in a form (dependent choices).
void domainOnChange(Spec spec, String key, Map<String, dynamic> v) {
}

void _say(String m) {
  final c = navKey.currentContext;
  if (c != null) toast(c, m);
}

double _r2(double v) => double.parse(v.toStringAsFixed(2));

double _nv(dynamic v) => double.tryParse('${v ?? ''}') ?? 0;


Future<Map<String, dynamic>?> serviceBefore(Map<String, dynamic> data, Rec? existing) async {
  final d = data;
  if (existing == null && '${d['name'] ?? ''}'.isNotEmpty) {
    if ((await Store.list(tService)).any((x) => x.s('name').toLowerCase() == '${d['name'] ?? ''}'.toLowerCase())) {
      _say('This name already exists.');
      return null;
    }
  }
  return d;
}

int bookingAlert(Rec r) {
  if ({'Delivered', 'Cancelled'}.contains(r.s('status'))) return 1;
  if (num_(r, 'balance') <= 0.5) return 1;
  return dateAlert(r.s('bookDate'), 0);
}

Map<String, dynamic> _calcBooking(Map<String, dynamic> d) {
  d['total'] = double.parse((_nv(d['price'])-_nv(d['discount'])).toStringAsFixed(2));
  d['balance'] = double.parse((_nv(d['total'])-_nv(d['paid'])).toStringAsFixed(2));
  return d;
}

Future<Map<String, dynamic>?> bookingBefore(Map<String, dynamic> data, Rec? existing) async {
  final d = data;
  if (_nv(d['discount']) > _nv(d['price'])) {
    _say('Discount cannot be more than the price.');
    return null;
  }
  _calcBooking(d);
  return d;
}

int equipmentAlert(Rec r) {
  return dateAlert(r.s('nextCalibration'), 15);
}