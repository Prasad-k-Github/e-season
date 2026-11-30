import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:e_season/services/ticket_api.dart';
import 'package:e_season/widgets/registration_widgets.dart';

const _navy = RegColors.deepViolet;
const _muted = RegColors.muted;
const _green = RegColors.green;
const _red = Color(0xFFD64545);
const _gold = Color(0xFFE8A020);

/// Government employees: see the job details the institution confirmed, send
/// new ones (designation, employee number) or ask to move to another
/// institution. The officer of the institution the person wants to be in
/// confirms the request; until then the old details stay.
class EmploymentScreen extends StatefulWidget {
  final TicketApi? api;
  const EmploymentScreen({super.key, this.api});

  @override
  State<EmploymentScreen> createState() => _EmploymentScreenState();
}

class _EmploymentScreenState extends State<EmploymentScreen> {
  late final TicketApi _api = widget.api ?? TicketApi.fromEnv();
  final _designation = TextEditingController();
  final _employeeNo = TextEditingController();

  EmploymentInfo? _info;
  List<InstitutionInfo> _institutions = const [];
  String? _institutionId;
  bool _loading = true;
  bool _busy = false;
  String? _loadError;
  String? _message;
  bool _messageIsError = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _designation.dispose();
    _employeeNo.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final info = await _api.employment();
      final list = await _api.institutions();
      if (!mounted) return;
      setState(() {
        _info = info;
        _institutions = list;
        _institutionId = info.institutionId;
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

  void _show(String text, {bool error = false}) {
    _message = text;
    _messageIsError = error;
  }

  Future<void> _send() async {
    final info = _info;
    if (info == null) return;
    final moving = _institutionId != null && _institutionId != info.institutionId;
    final designation = _designation.text.trim();
    final employeeNo = _employeeNo.text.trim();
    final changesDesignation = designation.isNotEmpty && designation != (info.designation ?? '');
    final changesNumber = employeeNo.isNotEmpty && employeeNo != (info.employeeNo ?? '');
    if (!info.isRemoved && !moving && !changesDesignation && !changesNumber) {
      setState(() => _show('Change at least one detail first.', error: true));
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final updated = await _api.requestEmploymentChange(
        institutionId: moving || info.isRemoved ? _institutionId : null,
        designation: designation,
        employeeNo: employeeNo,
      );
      if (!mounted) return;
      setState(() {
        _info = updated;
        _designation.clear();
        _employeeNo.clear();
        _show('Sent. The officer of the institution will confirm it.');
      });
    } on TicketApiException catch (e) {
      if (!mounted) return;
      setState(() => _show(e.message, error: true));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancel() async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final updated = await _api.cancelEmploymentChange();
      if (!mounted) return;
      setState(() {
        _info = updated;
        _institutionId = updated.institutionId;
        _show('Request cancelled.');
      });
    } on TicketApiException catch (e) {
      if (!mounted) return;
      setState(() => _show(e.message, error: true));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return RegistrationScaffold(
      title: 'Employment details',
      subtitle: 'Your job details are confirmed by your institution',
      child: _loading
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 40),
              child: Center(child: CircularProgressIndicator(color: _navy)))
          : _loadError != null
              ? _errorView()
              : _content(_info!),
    );
  }

  Widget _errorView() => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.cloud_off_rounded, color: _red, size: 40),
            const SizedBox(height: 12),
            Text(_loadError!, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            RegPrimaryButton(label: 'Retry', showArrow: false, onPressed: _load),
          ]),
        ),
      );

  Widget _card(Widget child) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: RegCard(child: child),
      );

  Widget _note(String text, Color color) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        margin: const EdgeInsets.only(bottom: 14),
        decoration: BoxDecoration(
            color: color.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(10)),
        child: Text(text, style: TextStyle(color: color)),
      );

  Widget _line(String label, String? value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
              width: 110,
              child: Text(label,
                  style: GoogleFonts.inter(fontSize: 12, color: _muted))),
          Expanded(
              child: Text(value == null || value.isEmpty ? '–' : value,
                  style: GoogleFonts.inter(
                      fontSize: 14, fontWeight: FontWeight.w600, color: _navy))),
        ]),
      );

  Widget _content(EmploymentInfo info) {
    final pending = info.pendingChange;
    final last = info.lastDecision;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _line('Institution', info.institution),
        _line('Designation', info.designation),
        _line('Employee no.', info.employeeNo),
        _line('Status', info.isRemoved ? 'Removed by your institution' : 'Confirmed'),
      ])),
      if (info.isRemoved)
        _note(
            'Your institution removed you as an employee'
            '${info.removedReason == null ? '' : ': ${info.removedReason}'}. '
            'You cannot apply for a government season ticket until an officer confirms you again. '
            'Send your details below to rejoin.',
            _red),
      if (_message != null) _note(_message!, _messageIsError ? _red : _green),
      if (pending != null) _pendingCard(pending) else ...[
        if (last != null && last.status == 'rejected')
          _note(
              'Your last request (${last.kindLabel}) was not approved'
              '${last.reason == null ? '' : ': ${last.reason}'}.',
              _red),
        _form(info),
      ],
    ]);
  }

  Widget _pendingCard(EmploymentChange c) => _card(
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.hourglass_top_rounded, color: _gold),
            const SizedBox(width: 8),
            Expanded(
                child: Text('Waiting for confirmation',
                    style: GoogleFonts.inter(
                        fontSize: 15, fontWeight: FontWeight.w700, color: _navy))),
          ]),
          const SizedBox(height: 8),
          Text(c.kindLabel, style: GoogleFonts.inter(fontWeight: FontWeight.w600)),
          if (c.newDesignation != null) _line('Designation', c.newDesignation),
          if (c.newEmployeeNo != null) _line('Employee no.', c.newEmployeeNo),
          const SizedBox(height: 8),
          Text(
              c.kind == 'transfer'
                  ? 'Your current details stay until the new institution confirms. You cannot apply for a season ticket while the move is waiting.'
                  : 'Your current details stay until an officer confirms the change.',
              style: GoogleFonts.inter(color: _muted, fontSize: 12)),
          const SizedBox(height: 12),
          OutlinedButton(
              onPressed: _busy ? null : _cancel, child: const Text('Cancel request')),
        ]),
      );

  Widget _form(EmploymentInfo info) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _card(Column(children: [
        DropdownButtonFormField<String>(
          value: _institutionId, // ignore: deprecated_member_use
          isExpanded: true,
          decoration: regFieldDec('Institution', '', Icons.account_balance_outlined),
          style: GoogleFonts.inter(fontSize: 14, color: _navy),
          borderRadius: BorderRadius.circular(12),
          items: [
            for (final i in _institutions)
              DropdownMenuItem(
                  value: i.id, child: Text(i.name, overflow: TextOverflow.ellipsis)),
          ],
          onChanged: _busy ? null : (v) => setState(() => _institutionId = v),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _designation,
          enabled: !_busy,
          decoration: regFieldDec('New designation', info.designation ?? '', Icons.badge_outlined),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _employeeNo,
          enabled: !_busy,
          decoration: regFieldDec('New employee no.', info.employeeNo ?? '', Icons.numbers_rounded),
        ),
      ])),
      Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Text(
            'Pick another institution if you moved. Only the officer of the institution you choose sees this request and confirms it.',
            style: GoogleFonts.inter(color: _muted, fontSize: 12)),
      ),
      RegPrimaryButton(
        label: info.isRemoved ? 'Ask to rejoin' : 'Send for confirmation',
        loading: _busy,
        onPressed: _send,
      ),
    ]);
  }
}
