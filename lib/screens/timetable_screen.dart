import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:e_season/services/ticket_api.dart';
import 'package:e_season/widgets/registration_widgets.dart';

const _navy = Color(0xFF1A0533);
const _muted = Color(0xFF8A94A6);

class TimetableScreen extends StatefulWidget {
  /// True when shown inside the dashboard's Schedule tab (no app bar of its own).
  final bool embedded;
  /// Replaced in tests so no server is needed.
  final TicketApi? api;
  const TimetableScreen({super.key, this.embedded = false, this.api});

  @override
  State<TimetableScreen> createState() => _TimetableScreenState();
}

class _TimetableScreenState extends State<TimetableScreen> {
  late final TicketApi _api = widget.api ?? TicketApi.fromEnv();
  List<Station> _stations = const [];
  String? _from, _to; // station names
  DateTime _date = DateTime.now();
  bool _loadingStations = true, _searching = false;
  String? _error;
  TimetableResult? _result;

  @override
  void initState() {
    super.initState();
    _loadStations();
  }

  Future<void> _loadStations() async {
    try {
      final list = await _api.stations();
      if (!mounted) return;
      setState(() {
        _stations = list;
        _loadingStations = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadingStations = false;
        _error = 'Could not load stations. Check your connection.';
      });
    }
  }

  String get _dateText =>
      '${_date.year}-${_date.month.toString().padLeft(2, '0')}-${_date.day.toString().padLeft(2, '0')}';

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 90)),
    );
    if (d != null) setState(() => _date = d);
  }

  void _swap() => setState(() {
        final t = _from;
        _from = _to;
        _to = t;
      });

  Future<void> _search() async {
    final from = _stations.where((s) => s.name == _from).firstOrNull;
    final to = _stations.where((s) => s.name == _to).firstOrNull;
    if (from == null || to == null) {
      setState(() => _error = 'Choose where you are leaving from and going to.');
      return;
    }
    if (from.id == to.id) {
      setState(() => _error = 'From and To must be different stations.');
      return;
    }
    setState(() {
      _searching = true;
      _error = null;
      _result = null;
    });
    try {
      final r = await _api.timetable(fromId: from.id, toId: to.id, date: _dateText);
      if (!mounted) return;
      setState(() => _result = r);
    } on TicketApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not load train times. Check your connection.');
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  static String _duration(int m) => m >= 60 ? '${m ~/ 60} h ${m % 60} min' : '$m min';

  Widget _results() {
    final r = _result!;
    if (r.items.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Text('No trains found for this route on this day.',
            style: GoogleFonts.inter(color: _muted)),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (r.isSample)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
                color: const Color(0xFFFFF4DC), borderRadius: BorderRadius.circular(10)),
            child: Text(
                'Sample data. These times are made up for demonstration and are not the real Sri Lanka Railways timetable.',
                style: GoogleFonts.inter(fontSize: 12, color: _navy)),
          ),
        for (final t in r.items)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(12),
            decoration:
                BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
            child: Row(children: [
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${t.departs} → ${t.arrives}',
                    style: GoogleFonts.inter(
                        fontWeight: FontWeight.w700, fontSize: 16, color: _navy)),
                Text(_duration(t.durationMinutes),
                    style: GoogleFonts.inter(fontSize: 12, color: _muted)),
              ]),
              const Spacer(),
              Flexible(
                child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text(t.name ?? 'Train ${t.trainNo}',
                      textAlign: TextAlign.right,
                      style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600)),
                  Text([if (t.type != null) t.type!, t.trainNo].join(' · '),
                      style: GoogleFonts.inter(fontSize: 12, color: _muted)),
                ]),
              ),
            ]),
          ),
      ],
    );
  }

  Widget _search_() {
    final names = [for (final s in _stations) s.name];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (_loadingStations)
        const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator()))
      else ...[
        RegSearchPicker(
          label: 'From',
          hint: 'Leaving from',
          icon: Icons.trip_origin_rounded,
          value: _from,
          items: names,
          searchHint: 'Search stations',
          onChanged: (v) => setState(() => _from = v),
          validator: (_) => null,
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
              onPressed: _swap,
              icon: const Icon(Icons.swap_vert_rounded),
              label: const Text('Swap')),
        ),
        RegSearchPicker(
          label: 'To',
          hint: 'Going to',
          icon: Icons.place_rounded,
          value: _to,
          items: names,
          searchHint: 'Search stations',
          onChanged: (v) => setState(() => _to = v),
          validator: (_) => null,
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
            onPressed: _pickDate,
            icon: const Icon(Icons.calendar_today_rounded, size: 18),
            label: Text('Date: $_dateText')),
        const SizedBox(height: 10),
        FilledButton(
            onPressed: _searching ? null : _search,
            child: Text(_searching ? 'Searching…' : 'Show trains')),
      ],
      if (_error != null)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Text(_error!, style: GoogleFonts.inter(color: Colors.red.shade700)),
        ),
      if (_result != null) Padding(padding: const EdgeInsets.only(top: 14), child: _results()),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final list = ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _search_(),
      ],
    );
    if (widget.embedded) return list;
    return Scaffold(
      backgroundColor: const Color(0xFFF5F3F9),
      appBar: AppBar(
        title: Text('Train time table', style: GoogleFonts.inter(fontWeight: FontWeight.w700)),
        backgroundColor: Colors.white,
        foregroundColor: _navy,
        elevation: 0,
      ),
      body: list,
    );
  }
}
