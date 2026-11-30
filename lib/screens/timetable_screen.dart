import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:e_season/services/ticket_api.dart';
import 'package:e_season/utils/app_theme.dart';
import 'package:e_season/widgets/registration_widgets.dart';

const _navy = AppColors.deepViolet;
const _muted = AppColors.muted;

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

  bool get _isToday {
    final n = DateTime.now();
    return _date.year == n.year && _date.month == n.month && _date.day == n.day;
  }

  bool get _isTomorrow {
    final t = DateTime.now().add(const Duration(days: 1));
    return _date.year == t.year && _date.month == t.month && _date.day == t.day;
  }

  void _setDay(int plus) {
    final n = DateTime.now().add(Duration(days: plus));
    setState(() => _date = DateTime(n.year, n.month, n.day));
  }

  static const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  static const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  /// First train still to leave when looking at today; null for other days.
  int? _nextIndex(List<TrainTime> items) {
    if (!_isToday) return null;
    final n = DateTime.now();
    final now = n.hour * 60 + n.minute;
    for (var i = 0; i < items.length; i++) {
      final p = items[i].departs.split(':');
      if (p.length < 2) continue;
      final m = (int.tryParse(p[0]) ?? 0) * 60 + (int.tryParse(p[1]) ?? 0);
      if (m >= now) return i;
    }
    return null;
  }

  Widget _chip(String label, bool selected, VoidCallback onTap, {IconData? icon}) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: Material(
          color: selected ? AppColors.gold : Colors.white.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(20),
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (icon != null) ...[
                  Icon(icon, size: 15, color: selected ? _navy : Colors.white),
                  const SizedBox(width: 6),
                ],
                Text(label,
                    style: GoogleFonts.inter(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: selected ? _navy : Colors.white)),
              ]),
            ),
          ),
        ),
      );

  Widget _hero() {
    final custom = !_isToday && !_isTomorrow;
    final customLabel = '${_days[_date.weekday - 1]}, ${_date.day} ${_months[_date.month - 1]}';
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 56),
      decoration: const BoxDecoration(
        gradient: AppColors.heroGradient,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
                color: AppColors.gold.withValues(alpha: 0.2), shape: BoxShape.circle),
            child: const Icon(Icons.train_rounded, color: AppColors.lightGold, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Find your train',
                  style: GoogleFonts.inter(
                      fontSize: 20, fontWeight: FontWeight.w800, color: Colors.white)),
              Text('Pick a route and a day to see the trains',
                  style: GoogleFonts.inter(fontSize: 12, color: Colors.white70)),
            ]),
          ),
        ]),
        const SizedBox(height: 16),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            _chip('Today', _isToday, () => _setDay(0)),
            _chip('Tomorrow', _isTomorrow, () => _setDay(1)),
            _chip(custom ? customLabel : 'Pick a date', custom, _pickDate,
                icon: Icons.calendar_today_rounded),
          ]),
        ),
      ]),
    );
  }

  Widget _searchCard() {
    final names = [for (final s in _stations) s.name];
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
          color: Colors.white, borderRadius: BorderRadius.circular(22), boxShadow: softShadow),
      child: _loadingStations
          ? const Padding(
              padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator()))
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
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
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(children: [
                  const SizedBox(width: 12),
                  Container(width: 2, height: 22, color: AppColors.border),
                  const Spacer(),
                  Tooltip(
                    message: 'Swap',
                    child: Material(
                      color: AppColors.gold.withValues(alpha: 0.15),
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: _swap,
                        child: const Padding(
                          padding: EdgeInsets.all(8),
                          child: Icon(Icons.swap_vert_rounded, color: AppColors.gold),
                        ),
                      ),
                    ),
                  ),
                ]),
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
              const SizedBox(height: 16),
              FilledButton(
                  style: FilledButton.styleFrom(
                      backgroundColor: AppColors.gold,
                      foregroundColor: _navy,
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                  onPressed: _searching ? null : _search,
                  child: Text(_searching ? 'Searching…' : 'Show trains',
                      style: GoogleFonts.inter(fontWeight: FontWeight.w800, fontSize: 15))),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(_error!, style: GoogleFonts.inter(color: AppColors.red)),
                ),
            ]),
    );
  }

  Widget _emptyHint({required IconData icon, required String title, required String text}) => Padding(
        padding: const EdgeInsets.fromLTRB(32, 36, 32, 24),
        child: Column(children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
                color: AppColors.deepViolet.withValues(alpha: 0.06), shape: BoxShape.circle),
            child: Icon(icon, size: 34, color: AppColors.midViolet),
          ),
          const SizedBox(height: 14),
          Text(title,
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.w700, color: _navy)),
          const SizedBox(height: 4),
          Text(text,
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(fontSize: 13, color: _muted)),
        ]),
      );

  Widget _trainCard(TrainTime t, {required bool next}) {
    final times = GoogleFonts.inter(fontSize: 22, fontWeight: FontWeight.w800, color: _navy);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: softShadow,
        border: next ? Border.all(color: AppColors.gold, width: 1.5) : null,
      ),
      child: Column(children: [
        if (next)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 5),
            decoration: const BoxDecoration(
              color: AppColors.gold,
              borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
            ),
            child: Text('Next train',
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w800, color: _navy)),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Column(children: [
            Row(children: [
              Text(t.departs, style: times),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Column(children: [
                    Text(_duration(t.durationMinutes),
                        style: GoogleFonts.inter(fontSize: 11, color: _muted)),
                    const SizedBox(height: 2),
                    Row(children: [
                      const Icon(Icons.circle, size: 7, color: AppColors.midViolet),
                      Expanded(child: Container(height: 1.5, color: AppColors.border)),
                      const Icon(Icons.train_rounded, size: 16, color: AppColors.gold),
                      Expanded(child: Container(height: 1.5, color: AppColors.border)),
                      const Icon(Icons.circle, size: 7, color: AppColors.midViolet),
                    ]),
                  ]),
                ),
              ),
              Text(t.arrives, style: times),
            ]),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(
                child: Text(t.name ?? 'Train ${t.trainNo}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600, color: _navy)),
              ),
              if (t.type != null)
                Container(
                  margin: const EdgeInsets.only(right: 8),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                      color: AppColors.midViolet.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(8)),
                  child: Text(t.type!,
                      style: GoogleFonts.inter(
                          fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.midViolet)),
                ),
              Text(t.trainNo, style: GoogleFonts.inter(fontSize: 12, color: _muted)),
            ]),
          ]),
        ),
      ]),
    );
  }

  Widget _results() {
    final r = _result!;
    if (r.items.isEmpty) {
      return _emptyHint(
          icon: Icons.search_off_rounded,
          title: 'No trains on this day',
          text: 'No trains found for this route on this day. Try another date or route.');
    }
    final next = _nextIndex(r.items);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 22, 16, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${r.items.length} ${r.items.length == 1 ? 'train' : 'trains'} · ${_days[_date.weekday - 1]}, ${_date.day} ${_months[_date.month - 1]}',
            style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w700, color: _navy)),
        const SizedBox(height: 10),
        if (r.isSample)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
                color: const Color(0xFFFFF4DC), borderRadius: BorderRadius.circular(12)),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Icon(Icons.info_outline_rounded, size: 18, color: AppColors.gold),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                    'Sample data. These times are made up for demonstration and are not the real Sri Lanka Railways timetable.',
                    style: GoogleFonts.inter(fontSize: 12, color: _navy)),
              ),
            ]),
          ),
        for (var i = 0; i < r.items.length; i++) _trainCard(r.items[i], next: i == next),
      ]),
    );
  }

  Widget _body() {
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        Stack(children: [
          _hero(),
          // the search card overlaps the bottom of the banner
          Padding(padding: const EdgeInsets.only(top: 112), child: _searchCard()),
        ]),
        if (_result != null)
          _results()
        else if (!_searching)
          _emptyHint(
              icon: Icons.alt_route_rounded,
              title: 'Where to today?',
              text: 'Choose where you are leaving from and going to, then tap Show trains.'),
        if (_searching)
          const Padding(padding: EdgeInsets.all(28), child: Center(child: CircularProgressIndicator())),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final list = _body();
    if (widget.embedded) return list;
    return Scaffold(
      backgroundColor: AppColors.bg,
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
