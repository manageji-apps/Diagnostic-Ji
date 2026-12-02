import 'db.dart';
import 'store.dart';
import 'util.dart';

class ReportTable {
  final String title;
  final List<String> headers;
  final List<List<String>> rows;
  final List<String> notes;
  ReportTable(this.title, this.headers, this.rows, {this.notes = const []});
}

class DateRange {
  final DateTime from, to; // inclusive
  const DateRange(this.from, this.to);
  bool has(String? s) {
    final d = parseDate(s);
    return d != null && !d.isBefore(from) && !d.isAfter(to);
  }

  String get label => '${fmtDate(dateStr(from))} to ${fmtDate(dateStr(to))}';
}

String _n(num v) => v % 1 == 0 ? '${v.toInt()}' : v.toStringAsFixed(1);
String d(Rec x, String k) => x.s(k).isEmpty ? '' : fmtDate(x.s(k));

/// The reports of the requirements document. Every figure is calculated from the recorded data, not typed in.
const reportNames = ['Services and rates', 'Referring doctors', 'Bookings and bills', 'Bookings and bills by status', 'Bookings and bills by service', 'Overdue bookings and bills', 'Reports', 'Reports by status', 'Equipment', 'Equipment by status', 'Overdue equipment'];

Future<ReportTable> buildReport(String name, DateRange r) async {
  switch (name) {
    case 'Services and rates':
      final rows = [for (final x in await Store.sorted(tService)) if (true) [x.s('name'), x.s('department'), x.s('price'), x.s('prep'), x.s('turnaroundHours')]];
      return ReportTable(name, ['Name', 'Department', 'Price', 'Prep', 'Turnaround hours'], rows, notes: []);
    case 'Referring doctors':
      final rows = [for (final x in await Store.sorted(tReferrer)) if (true) [x.s('name'), x.s('mobile'), x.s('sharePct')]];
      return ReportTable(name, ['Name', 'Mobile', 'Share %'], rows, notes: []);
    case 'Bookings and bills':
      final rows = [for (final x in await Store.sorted(tBooking)) if (r.has(x.s('bookDate'))) [x.s('no'), x.s('patient'), x.s('mobile'), x.s('serviceName'), x.s('referrerName'), d(x, 'bookDate'), x.s('slot')]];
      return ReportTable(name, ['No', 'Patient', 'Mobile', 'Service', 'Referring doctor', 'Book date', 'Slot'], rows, notes: []);
    case 'Bookings and bills by status':
      final rs = [for (final x in await Store.list(tBooking)) if (r.has(x.s('bookDate'))) x];
      final by = <String, int>{};
      for (final x in rs) {
        final k = x.s('status').isEmpty ? '(none)' : x.s('status');
        by[k] = (by[k] ?? 0) + 1;
      }
      final rows = [for (final e in by.entries) [e.key, '${e.value}']];
      rows.sort((a, b) => a[0].compareTo(b[0]));
      return ReportTable(name, ['Status', 'Count'], rows, notes: [r.label]);
    case 'Bookings and bills by service':
      final rs = [for (final x in await Store.list(tBooking)) if (r.has(x.s('bookDate'))) x];
      final by = <String, List<Rec>>{};
      for (final x in rs) {
        by.putIfAbsent(x.s('serviceName').isEmpty ? '(none)' : x.s('serviceName'), () => []).add(x);
      }
      final rows = [for (final e in by.entries) [e.key, '${e.value.length}', _n(e.value.fold<double>(0, (a, x) => a + (double.tryParse(x.s('total')) ?? 0)))]];
      rows.sort((a, b) => a[0].compareTo(b[0]));
      return ReportTable(name, ['Service', 'Count', 'Total'], rows, notes: [r.label]);
    case 'Overdue bookings and bills':
      final rows = [for (final x in await Store.sorted(tBooking)) if (r.has(x.s('bookDate')) && (bookingAlert(x) == 3)) [x.s('no'), x.s('patient'), x.s('mobile'), x.s('serviceName'), x.s('referrerName'), d(x, 'bookDate'), x.s('slot')]];
      return ReportTable(name, ['No', 'Patient', 'Mobile', 'Service', 'Referring doctor', 'Book date', 'Slot'], rows, notes: ['Records whose date has passed and which are not finished.']);
    case 'Reports':
      final rows = [for (final x in await Store.sorted(tReport)) if (true) [x.s('bookingName'), x.s('performedBy'), x.s('machine'), x.s('reportLink'), x.s('signedBy'), x.s('status')]];
      return ReportTable(name, ['Booking', 'Performed by', 'Machine', 'Report link', 'Signed by', 'Status'], rows, notes: []);
    case 'Reports by status':
      final rs = [for (final x in await Store.list(tReport)) x];
      final by = <String, int>{};
      for (final x in rs) {
        final k = x.s('status').isEmpty ? '(none)' : x.s('status');
        by[k] = (by[k] ?? 0) + 1;
      }
      final rows = [for (final e in by.entries) [e.key, '${e.value}']];
      rows.sort((a, b) => a[0].compareTo(b[0]));
      return ReportTable(name, ['Status', 'Count'], rows, notes: [r.label]);
    case 'Equipment':
      final rows = [for (final x in await Store.sorted(tEquipment)) if (r.has(x.s('lastCalibration'))) [x.s('name'), d(x, 'lastCalibration'), d(x, 'nextCalibration'), x.s('downtimeNote'), x.s('status')]];
      return ReportTable(name, ['Name', 'Last calibration', 'Next calibration', 'Downtime note', 'Status'], rows, notes: []);
    case 'Equipment by status':
      final rs = [for (final x in await Store.list(tEquipment)) if (r.has(x.s('lastCalibration'))) x];
      final by = <String, int>{};
      for (final x in rs) {
        final k = x.s('status').isEmpty ? '(none)' : x.s('status');
        by[k] = (by[k] ?? 0) + 1;
      }
      final rows = [for (final e in by.entries) [e.key, '${e.value}']];
      rows.sort((a, b) => a[0].compareTo(b[0]));
      return ReportTable(name, ['Status', 'Count'], rows, notes: [r.label]);
    case 'Overdue equipment':
      final rows = [for (final x in await Store.sorted(tEquipment)) if (r.has(x.s('lastCalibration')) && (equipmentAlert(x) == 3)) [x.s('name'), d(x, 'lastCalibration'), d(x, 'nextCalibration'), x.s('downtimeNote'), x.s('status')]];
      return ReportTable(name, ['Name', 'Last calibration', 'Next calibration', 'Downtime note', 'Status'], rows, notes: ['Records whose date has passed and which are not finished.']);
  }
  return ReportTable(name, ['Report'], const [], notes: ['Unknown report']);
}
