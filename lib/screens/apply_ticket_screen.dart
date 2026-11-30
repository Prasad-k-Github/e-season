import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:e_season/services/ticket_api.dart';
import 'package:e_season/utils/app_theme.dart';
import 'package:e_season/widgets/registration_widgets.dart';

// Same palette and widgets as the registration screens.
const _navy = RegColors.deepViolet;
const _muted = RegColors.muted;
const _green = RegColors.green;
const _red = Color(0xFFD64545);

const _classes = {'first': 'First class', 'second': 'Second class', 'third': 'Third class'};
const _periods = {'weekly': 'Weekly', 'monthly': 'Monthly', 'quarterly': 'Quarterly (3 months)'};
const _periodShort = {'weekly': 'Weekly', 'monthly': 'Monthly', 'quarterly': '3 months'};
const _classShort = {'first': '1st', 'second': '2nd', 'third': '3rd'};

/// Apply for a season ticket with the real backend: route, class, period and
/// start date, then a fare quote, the application and the (sandbox) payment.
/// Government employees confirmed by their institution go straight to payment
/// like everyone else; a removed employee or one with an open institution
/// move is told why they cannot apply.
class ApplyTicketScreen extends StatefulWidget {
  final TicketApi? api;

  /// When set, the form starts filled with this ticket's route, class and
  /// period and a start date right after it ends (a renewal).
  final SeasonTicket? renewFrom;
  const ApplyTicketScreen({super.key, this.api, this.renewFrom});

  @override
  State<ApplyTicketScreen> createState() => _ApplyTicketScreenState();
}

class _ApplyTicketScreenState extends State<ApplyTicketScreen> {
  late final TicketApi _api = widget.api ?? TicketApi.fromEnv();

  List<Station> _stations = const [];
  bool _loading = true;
  String? _loadError;

  String? _fromId, _toId, _class, _period;
  DateTime? _start;
  FareQuote? _quote;
  bool _busy = false;

  /// 0 = route, 1 = fare, 2 = pay. Each is its own page.
  int _step = 0;

  SeasonApplicationInfo? _created;
  String? _message; // result of the last action
  bool _messageIsError = false;

  @override
  void initState() {
    super.initState();
    final t = widget.renewFrom;
    if (t != null) {
      _fromId = t.fromStationId;
      _toId = t.toStationId;
      _class = t.ticketClass;
      _period = t.period.isEmpty ? null : t.period;
      _start = t.renewalStart();
    }
    _loadStations();
  }

  Future<void> _loadStations() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final s = await _api.stations();
      if (!mounted) return;
      setState(() {
        _stations = s;
        _loading = false;
      });
    } on TicketApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loadError = e.message;
        _loading = false;
      });
    }
  }

  String _iso(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  bool get _formComplete =>
      _fromId != null &&
      _toId != null &&
      _fromId != _toId &&
      _class != null &&
      _period != null &&
      _start != null;

  void _invalidateQuote() {
    _quote = null;
    _message = null;
  }

  void _show(String text, {bool error = false}) {
    _message = text;
    _messageIsError = error;
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _start ?? now,
      firstDate: now,
      lastDate: now.add(const Duration(days: 120)),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _start = picked;
      _invalidateQuote();
    });
  }

  Future<void> _getQuote() async {
    setState(() => _busy = true);
    try {
      final q = await _api.quote(
          fromId: _fromId!, toId: _toId!, ticketClass: _class!, period: _period!);
      if (!mounted) return;
      setState(() {
        _quote = q;
        _message = null;
        _step = 1;
      });
    } on TicketApiException catch (e) {
      if (!mounted) return;
      setState(() => _show(e.message, error: true));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submit() async {
    setState(() => _busy = true);
    try {
      final app = await _api.apply(
          fromId: _fromId!,
          toId: _toId!,
          ticketClass: _class!,
          period: _period!,
          startDate: _iso(_start!));
      if (!mounted) return;
      setState(() {
        _created = app;
        _message = null;
        _step = 2;
      });
    } on TicketApiException catch (e) {
      if (!mounted) return;
      setState(() => _show(e.message, error: true));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pay({bool fail = false}) async {
    final app = _created;
    if (app == null) return;
    setState(() => _busy = true);
    try {
      final r = await _api.pay(app.id, simulateFailure: fail);
      if (!mounted) return;
      if (r.paid) {
        Navigator.pop(context, true); // the caller refreshes "My Pass"
      } else {
        setState(() => _show(r.message ?? 'Payment declined. Try again.', error: true));
      }
    } on TicketApiException catch (e) {
      if (!mounted) return;
      setState(() => _show(e.message, error: true));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String? _nameOf(String? id) {
    if (id == null) return null;
    for (final s in _stations) {
      if (s.id == id) return s.name;
    }
    return null;
  }

  String? _idOf(String? name) {
    if (name == null) return null;
    for (final s in _stations) {
      if (s.name == name) return s.id;
    }
    return null;
  }

  /// 0 = route, 1 = fare, 2 = pay
  int get _stage => _step;

  /// Back from the fare page returns to the route page with everything still filled in.
  void _back() {
    if (_step == 1 && !_busy) {
      setState(() {
        _step = 0;
        _message = null;
      });
    } else {
      Navigator.pop(context, _step == 2 ? true : null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _step != 1,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
      backgroundColor: AppColors.bg,
      body: Column(children: [
        _header(),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator(color: AppColors.gold))
              : _loadError != null
                  ? _errorView()
                  : SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 22, 20, 32),
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 250),
                        child: KeyedSubtree(
                          key: ValueKey(_step),
                          child: _step == 2 && _created != null
                              ? _afterApply(_created!)
                              : _step == 1 && _quote != null
                                  ? _fareStep(_quote!)
                                  : _form(),
                        ),
                      ),
                    ),
        ),
      ]),
      ),
    );
  }

  Widget _header() {
    const labels = ['Route', 'Fare', 'Pay'];
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: AppColors.heroGradient,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
        border: Border(bottom: BorderSide(color: AppColors.gold, width: 2)),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 20, 20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              IconButton(
                icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18, color: Colors.white),
                onPressed: _back,
              ),
              Expanded(
                child: Text(widget.renewFrom == null ? 'Apply for Season' : 'Renew season ticket',
                    style: GoogleFonts.inter(
                        fontSize: 20, fontWeight: FontWeight.w800, color: Colors.white)),
              ),
            ]),
            Padding(
              padding: const EdgeInsets.only(left: 12, top: 2, bottom: 16),
              child: Text('Choose your route, class and season type',
                  style: GoogleFonts.inter(fontSize: 12, color: Colors.white60)),
            ),
            Padding(
              padding: const EdgeInsets.only(left: 12),
              child: Row(children: [
                for (var i = 0; i < labels.length; i++) ...[
                  _stepDot(i, labels[i]),
                  if (i < labels.length - 1)
                    Expanded(
                      child: Container(
                        height: 2,
                        margin: const EdgeInsets.symmetric(horizontal: 8),
                        color: i < _stage ? AppColors.gold : Colors.white24,
                      ),
                    ),
                ],
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _stepDot(int i, String label) {
    final done = i < _stage, current = i == _stage;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Container(
        width: 24,
        height: 24,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: done || current ? AppColors.gold : Colors.transparent,
          border: Border.all(color: done || current ? AppColors.gold : Colors.white38, width: 1.5),
        ),
        child: done
            ? const Icon(Icons.check_rounded, size: 15, color: AppColors.deepViolet)
            : Text('${i + 1}',
                style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: current ? AppColors.deepViolet : Colors.white54)),
      ),
      const SizedBox(width: 6),
      Text(label,
          style: GoogleFonts.inter(
              fontSize: 12,
              fontWeight: current ? FontWeight.w700 : FontWeight.w500,
              color: done || current ? Colors.white : Colors.white54)),
    ]);
  }

  Widget _errorView() => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.cloud_off_rounded, color: _red, size: 40),
            const SizedBox(height: 12),
            Text(_loadError!, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            RegPrimaryButton(label: 'Retry', showArrow: false, onPressed: _loadStations),
          ]),
        ),
      );

  Widget _card(Widget child) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
            color: Colors.white, borderRadius: BorderRadius.circular(20), boxShadow: softShadow),
        child: child,
      );

  Widget _sectionTitle(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(text,
            style: GoogleFonts.inter(
                fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.deepViolet)),
      );

  Widget _banner() {
    if (_message == null) return const SizedBox.shrink();
    final color = _messageIsError ? _red : _green;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(_messageIsError ? Icons.error_outline_rounded : Icons.check_circle_outline_rounded,
            color: color, size: 18),
        const SizedBox(width: 8),
        Expanded(child: Text(_message!, style: TextStyle(color: color, fontSize: 13))),
      ]),
    );
  }

  /// A row of big tappable choices (class, season type).
  Widget _choices(Map<String, String> items, String? selected, ValueChanged<String> onPick,
      {Map<String, String>? short}) {
    return Row(children: [
      for (final e in items.entries) ...[
        Expanded(
          child: GestureDetector(
            onTap: _busy ? null : () => onPick(e.key),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
              decoration: BoxDecoration(
                color: selected == e.key ? AppColors.deepViolet : AppColors.bg,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                    color: selected == e.key ? AppColors.gold : AppColors.border,
                    width: selected == e.key ? 2 : 1),
              ),
              child: Column(children: [
                if (short != null)
                  Text(short[e.key] ?? '',
                      style: GoogleFonts.inter(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: selected == e.key ? AppColors.lightGold : AppColors.deepViolet)),
                Text(e.value,
                    textAlign: TextAlign.center,
                    style: GoogleFonts.inter(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: selected == e.key ? Colors.white : AppColors.muted)),
              ]),
            ),
          ),
        ),
        if (e.key != items.keys.last) const SizedBox(width: 8),
      ],
    ]);
  }

  Widget _form() {
    final names = [for (final s in _stations) s.name];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _sectionTitle('Where are you travelling?'),
        RegSearchPicker(
          label: 'From station',
          hint: 'Leaving from',
          icon: Icons.trip_origin_rounded,
          value: _nameOf(_fromId),
          items: names,
          searchHint: 'Search stations',
          onChanged: (v) => setState(() {
            _fromId = _idOf(v);
            _invalidateQuote();
          }),
          validator: (_) => null,
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: _busy
                ? null
                : () => setState(() {
                      final t = _fromId;
                      _fromId = _toId;
                      _toId = t;
                      _invalidateQuote();
                    }),
            icon: const Icon(Icons.swap_vert_rounded, size: 18),
            label: const Text('Swap'),
          ),
        ),
        RegSearchPicker(
          label: 'To station',
          hint: 'Going to',
          icon: Icons.place_outlined,
          value: _nameOf(_toId),
          items: names,
          searchHint: 'Search stations',
          onChanged: (v) => setState(() {
            _toId = _idOf(v);
            _invalidateQuote();
          }),
          validator: (_) => null,
          forcedError: _fromId != null && _fromId == _toId ? 'Choose two different stations.' : null,
        ),
      ])),
      _card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _sectionTitle('Class'),
        _choices(_classes, _class, (v) => setState(() {
              _class = v;
              _invalidateQuote();
            }), short: _classShort),
        const SizedBox(height: 18),
        _sectionTitle('Season type'),
        _choices({for (final e in _periods.entries) e.key: e.value.split(' (').first}, _period,
            (v) => setState(() {
                  _period = v;
                  _invalidateQuote();
                }),
            short: {'weekly': '7', 'monthly': '30', 'quarterly': '90'}),
        const SizedBox(height: 6),
        Text('The big number is the days of travel.',
            style: GoogleFonts.inter(fontSize: 11, color: _muted)),
      ])),
      _card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _sectionTitle('Start date'),
        InkWell(
          onTap: _busy ? null : _pickDate,
          borderRadius: BorderRadius.circular(12),
          child: InputDecorator(
            decoration: regFieldDec('Start date', '', Icons.calendar_today_outlined),
            child: Text(_start == null ? 'Choose a date' : _iso(_start!),
                style: GoogleFonts.inter(fontSize: 14, color: RegColors.deepViolet)),
          ),
        ),
      ])),
      _banner(),
      RegPrimaryButton(
        label: 'Get fare',
        loading: _busy,
        onPressed: _formComplete ? _getQuote : null,
      ),
    ]);
  }

  Widget _summaryRow(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
              width: 96,
              child: Text(label, style: GoogleFonts.inter(fontSize: 13, color: _muted))),
          Expanded(
            child: Text(value,
                style: GoogleFonts.inter(
                    fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.deepViolet)),
          ),
        ]),
      );

  /// Page 2: check the details and the fare, then submit.
  Widget _fareStep(FareQuote q) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _fareCard(q),
      _card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _sectionTitle('Check your details'),
        _summaryRow('From', _nameOf(_fromId) ?? ''),
        _summaryRow('To', _nameOf(_toId) ?? ''),
        _summaryRow('Class', _classes[_class] ?? ''),
        _summaryRow('Season type', _periods[_period] ?? ''),
        _summaryRow('Starts', _start == null ? '' : _iso(_start!)),
      ])),
      _banner(),
      RegPrimaryButton(
        label: 'Submit application',
        loading: _busy,
        onPressed: _submit,
      ),
      TextButton(
        onPressed: _busy ? null : _back,
        child: const Text('Change details'),
      ),
    ]);
  }

  /// The fare shown like a small ticket stub.
  Widget _fareCard(FareQuote q) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
            gradient: AppColors.heroGradient,
            borderRadius: BorderRadius.circular(20),
            boxShadow: softShadow),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${_nameOf(_fromId) ?? ''} → ${_nameOf(_toId) ?? ''}',
              style: GoogleFonts.inter(
                  fontSize: 15, fontWeight: FontWeight.w700, color: Colors.white)),
          const SizedBox(height: 2),
          Text('${_classes[_class] ?? ''} · ${_periodShort[_period] ?? ''} · from ${_start == null ? '' : _iso(_start!)}',
              style: GoogleFonts.inter(fontSize: 12, color: Colors.white60)),
          const SizedBox(height: 14),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('Fare', style: GoogleFonts.inter(color: AppColors.lightGold, fontSize: 13)),
            Text('LKR ${q.fareLkr}',
                style: GoogleFonts.inter(
                    fontSize: 28, fontWeight: FontWeight.w800, color: Colors.white)),
          ]),
        ]),
      );

  Widget _afterApply(SeasonApplicationInfo app) {
    return Column(children: [
      _card(Column(children: [
        Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
              shape: BoxShape.circle, color: _green.withValues(alpha: 0.12)),
          child: const Icon(Icons.check_rounded, color: _green, size: 38),
        ),
        const SizedBox(height: 12),
        Text('Application submitted',
            style: GoogleFonts.inter(
                fontSize: 18, fontWeight: FontWeight.w800, color: _navy)),
        const SizedBox(height: 14),
        Text('${app.fromStation} → ${app.toStation}',
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(fontWeight: FontWeight.w700, fontSize: 15)),
        const SizedBox(height: 2),
        Text('${_classes[app.ticketClass] ?? app.ticketClass} · ${app.startDate} to ${app.endDate}',
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(color: _muted, fontSize: 13)),
        const SizedBox(height: 12),
        Text('LKR ${app.fareLkr}',
            style: GoogleFonts.inter(
                fontSize: 28, fontWeight: FontWeight.w800, color: _navy)),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          decoration: BoxDecoration(
              color: AppColors.gold.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(20)),
          child: Text(app.statusLabel,
              style: GoogleFonts.inter(
                  fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.deepViolet)),
        ),
      ])),
      _banner(),
      if (app.awaitingOfficer)
        _card(const Text(
            'Your institution must approve this application first. Check "My Pass" later to pay.')),
      if (app.awaitingPayment) ...[
        RegPrimaryButton(
          label: 'Pay now (sandbox)',
          loading: _busy,
          showArrow: false,
          onPressed: () => _pay(),
        ),
        TextButton(
          onPressed: _busy ? null : () => _pay(fail: true),
          child: const Text('Demo: simulate a declined payment'),
        ),
        const Padding(
          padding: EdgeInsets.only(top: 4),
          child: Text('Sandbox payment: no card details are collected.',
              textAlign: TextAlign.center,
              style: TextStyle(color: _muted, fontSize: 12)),
        ),
      ],
      const SizedBox(height: 8),
      TextButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Back to dashboard')),
    ]);
  }
}
