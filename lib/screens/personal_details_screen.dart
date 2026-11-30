import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:e_season/models/passenger_profile.dart';
import 'package:e_season/services/ticket_api.dart';
import 'package:e_season/utils/app_theme.dart';
import 'package:e_season/widgets/change_email_dialog.dart';

/// Name, mobile number and address can be changed here, but only after a code that was e-mailed to the
/// passenger's own address is typed in. The e-mail address itself is changed with a code sent to the new one.
/// Pops with `true` when anything was changed, so the caller can reload the profile.
class PersonalDetailsScreen extends StatefulWidget {
  final PassengerProfile profile;

  /// Replaced in tests.
  final TicketApi? api;
  const PersonalDetailsScreen({super.key, required this.profile, this.api});

  @override
  State<PersonalDetailsScreen> createState() => _PersonalDetailsScreenState();
}

class _PersonalDetailsScreenState extends State<PersonalDetailsScreen> {
  late final TicketApi _api = widget.api ?? TicketApi.fromEnv();
  late final _name = TextEditingController(text: widget.profile.fullName);
  late final _phone = TextEditingController(text: widget.profile.phone ?? '');
  late final _address = TextEditingController(text: widget.profile.address ?? '');
  late final String? _email = widget.profile.email;
  bool _busy = false, _changed = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _address.dispose();
    super.dispose();
  }

  bool get _dirty =>
      _name.text.trim() != widget.profile.fullName ||
      _phone.text.trim() != (widget.profile.phone ?? '') ||
      _address.text.trim() != (widget.profile.address ?? '');

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final req = await _api.requestDetailsChange(
        fullName: _name.text.trim() != widget.profile.fullName ? _name.text : null,
        phone: _phone.text.trim() != (widget.profile.phone ?? '') ? _phone.text : null,
        address: _address.text.trim() != (widget.profile.address ?? '') ? _address.text : null,
      );
      if (!mounted) return;
      final ok = await showDialog<bool>(
          context: context, builder: (_) => _CodeDialog(api: _api, request: req));
      if (ok == true && mounted) {
        _changed = true;
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Your details were changed.')));
        Navigator.pop(context, true);
      }
    } on TicketApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _changeEmail() async {
    final changed = await showDialog<bool>(context: context, builder: (_) => ChangeEmailDialog(api: _api));
    if (changed == true && mounted) {
      _changed = true;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('E-mail address changed.')));
      Navigator.pop(context, true);
    }
  }

  Widget _field(String label, TextEditingController c, IconData icon,
          {TextInputType? type, int lines = 1, int? max}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: TextField(
          controller: c,
          enabled: !_busy,
          keyboardType: type,
          maxLines: lines,
          maxLength: max,
          onChanged: (_) => setState(() => _error = null),
          decoration: InputDecoration(
              labelText: label, prefixIcon: Icon(icon, size: 20), counterText: ''),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _changed);
      },
      child: Scaffold(
        backgroundColor: AppColors.bg,
        appBar: AppBar(
          title: const Text('Personal details'),
          leading: BackButton(onPressed: () => Navigator.pop(context, _changed)),
        ),
        body: ListView(padding: const EdgeInsets.all(20), children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
                color: Colors.white, borderRadius: BorderRadius.circular(20), boxShadow: softShadow),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _field('Full name', _name, Icons.person_outline, max: 255),
              _field('Mobile number', _phone, Icons.phone_outlined, type: TextInputType.phone, max: 15),
              _field('Address', _address, Icons.home_outlined, lines: 2, max: 500),
              Text('To save a change we e-mail a 6-digit code to your own address.',
                  style: GoogleFonts.inter(fontSize: 12, color: AppColors.muted)),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(_error!, style: const TextStyle(color: AppColors.red, fontSize: 13)),
                ),
              const SizedBox(height: 14),
              ElevatedButton(
                onPressed: _busy || !_dirty ? null : _save,
                style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.gold, foregroundColor: AppColors.deepViolet),
                child: Text(_busy ? 'Please wait…' : 'Save changes'),
              ),
            ]),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
                color: Colors.white, borderRadius: BorderRadius.circular(20), boxShadow: softShadow),
            child: Row(children: [
              const Icon(Icons.mail_outline, color: AppColors.deepViolet),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('E-mail', style: GoogleFonts.inter(fontSize: 11, color: AppColors.muted)),
                  Text(_email ?? 'Not added',
                      style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w600)),
                ]),
              ),
              TextButton(
                  onPressed: _busy ? null : _changeEmail,
                  child: Text(_email == null ? 'Add' : 'Change')),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Asks for the code e-mailed by [TicketApi.requestDetailsChange] and applies the change.
class _CodeDialog extends StatefulWidget {
  final TicketApi api;
  final DetailsChangeRequest request;
  const _CodeDialog({required this.api, required this.request});

  @override
  State<_CodeDialog> createState() => _CodeDialogState();
}

class _CodeDialogState extends State<_CodeDialog> {
  final _code = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    final code = _code.text.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      setState(() => _error = 'The code has 6 digits.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.api.confirmDetailsChange(widget.request.token, code);
      if (mounted) Navigator.pop(context, true);
    } on TicketApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Enter the code'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('We sent a code to ${widget.request.sentTo}. It works for a few minutes.',
              style: GoogleFonts.inter(fontSize: 12, color: AppColors.muted)),
          const SizedBox(height: 12),
          TextField(
            controller: _code,
            keyboardType: TextInputType.number,
            maxLength: 6,
            autofocus: true,
            enabled: !_busy,
            decoration: const InputDecoration(labelText: '6-digit code', counterText: ''),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_error!, style: const TextStyle(color: AppColors.red, fontSize: 13)),
            ),
        ]),
        actions: [
          TextButton(
              onPressed: _busy ? null : () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          ElevatedButton(
            onPressed: _busy ? null : _confirm,
            style: ElevatedButton.styleFrom(minimumSize: const Size(110, 44)),
            child: Text(_busy ? 'Please wait…' : 'Confirm'),
          ),
        ],
      );
}
