import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:e_season/services/ticket_api.dart';
import 'package:e_season/utils/app_theme.dart';

/// Two steps: type the new e-mail address, then the 6-digit code that was sent to it.
/// Pops with `true` when the address was changed.
class ChangeEmailDialog extends StatefulWidget {
  /// Replaced in tests.
  final TicketApi? api;
  const ChangeEmailDialog({super.key, this.api});

  @override
  State<ChangeEmailDialog> createState() => _ChangeEmailDialogState();
}

class _ChangeEmailDialogState extends State<ChangeEmailDialog> {
  late final TicketApi _api = widget.api ?? TicketApi.fromEnv();
  final _email = TextEditingController();
  final _code = TextEditingController();
  bool _sent = false, _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    super.dispose();
  }

  static final _emailRe = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  Future<void> _send() async {
    final email = _email.text.trim();
    if (!_emailRe.hasMatch(email)) {
      setState(() => _error = 'Enter a valid e-mail address.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _api.requestEmailChange(email);
      if (mounted) setState(() => _sent = true);
    } on TicketApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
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
      await _api.confirmEmailChange(_email.text, code);
      if (mounted) Navigator.pop(context, true);
    } on TicketApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(_sent ? 'Enter the code' : 'Change e-mail'),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (!_sent) ...[
          Text('We will send a 6-digit code to the new address to check that it is yours.',
              style: GoogleFonts.inter(fontSize: 12, color: AppColors.muted)),
          const SizedBox(height: 12),
          TextField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            autofocus: true,
            enabled: !_busy,
            decoration: const InputDecoration(labelText: 'New e-mail address'),
          ),
        ] else ...[
          Text('A code was sent to ${_email.text.trim()}. It works for a few minutes.',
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
        ],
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
          onPressed: _busy ? null : (_sent ? _confirm : _send),
          style: ElevatedButton.styleFrom(minimumSize: const Size(110, 44)),
          child: Text(_busy ? 'Please wait…' : (_sent ? 'Confirm' : 'Send code')),
        ),
      ],
    );
  }
}
