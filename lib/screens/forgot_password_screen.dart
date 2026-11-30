import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:e_season/services/password_api.dart';
import 'package:e_season/utils/validation_utils.dart';
import 'package:e_season/widgets/registration_widgets.dart';

const _navy = RegColors.deepViolet;
const _muted = RegColors.muted;
const _green = RegColors.green;
const _red = Color(0xFFD64545);

/// Forgot password: a 6-digit code is e-mailed to the address on the account,
/// then the passenger chooses a new password with it. Pops `true` when done.
class ForgotPasswordScreen extends StatefulWidget {
  final PasswordApi? api;
  final String initialIdentifier;
  const ForgotPasswordScreen({super.key, this.api, this.initialIdentifier = ''});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  late final PasswordApi _api = widget.api ?? PasswordApi.fromEnv();
  late final TextEditingController _identifier =
      TextEditingController(text: widget.initialIdentifier);
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  final _askKey = GlobalKey<FormState>();
  final _resetKey = GlobalKey<FormState>();

  bool _codeSent = false;
  bool _busy = false;
  bool _hide = true;
  String? _devCode;
  String? _error;

  @override
  void dispose() {
    _identifier.dispose();
    _code.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  String? _validateIdentifier(String? v) {
    final t = (v ?? '').trim();
    if (t.isEmpty) return 'Enter your e-mail or mobile number';
    return null;
  }

  Future<void> _ask() async {
    if (!_askKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final r = await _api.forgot(_identifier.text);
      if (!mounted) return;
      setState(() {
        _codeSent = true;
        _devCode = r.devCode;
      });
    } on PasswordApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reset() async {
    if (!_resetKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _api.reset(
          identifier: _identifier.text,
          code: _code.text,
          newPassword: _password.text);
      if (!mounted) return;
      Navigator.pop(context, true);
    } on PasswordApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _errorNote() => _error == null
      ? const SizedBox.shrink()
      : Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          margin: const EdgeInsets.only(bottom: 14),
          decoration: BoxDecoration(
              color: _red.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10)),
          child: Text(_error!, style: const TextStyle(color: _red)),
        );

  @override
  Widget build(BuildContext context) {
    return RegistrationScaffold(
      title: 'Forgot password',
      subtitle: _codeSent ? 'Enter the code and a new password' : 'We will e-mail you a code',
      child: _codeSent ? _resetForm() : _askForm(),
    );
  }

  Widget _askForm() => Form(
        key: _askKey,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          RegCard(
            child: TextFormField(
              controller: _identifier,
              enabled: !_busy,
              keyboardType: TextInputType.emailAddress,
              validator: _validateIdentifier,
              decoration: regFieldDec('E-mail or mobile number', '', Icons.person_outline),
            ),
          ),
          const SizedBox(height: 10),
          Text(
              'The code goes to the e-mail address you registered with. It works for 10 minutes.',
              style: GoogleFonts.inter(color: _muted, fontSize: 12)),
          const SizedBox(height: 14),
          _errorNote(),
          RegPrimaryButton(label: 'Send code', loading: _busy, onPressed: _ask),
        ]),
      );

  Widget _resetForm() => Form(
        key: _resetKey,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(
              'If an account exists for ${_identifier.text.trim()}, a 6-digit code was e-mailed to it.',
              style: GoogleFonts.inter(color: _muted, fontSize: 13)),
          if (_devCode != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              margin: const EdgeInsets.only(top: 10),
              decoration: BoxDecoration(
                  color: _green.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10)),
              child: Text('Demo mode: your code is $_devCode',
                  style: const TextStyle(color: _green)),
            ),
          const SizedBox(height: 14),
          RegCard(
            child: Column(children: [
              TextFormField(
                controller: _code,
                enabled: !_busy,
                keyboardType: TextInputType.number,
                maxLength: 6,
                validator: ValidationUtils.validateOtp,
                decoration: regFieldDec('6-digit code', '', Icons.pin_outlined)
                    .copyWith(counterText: ''),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _password,
                enabled: !_busy,
                obscureText: _hide,
                validator: ValidationUtils.validatePassword,
                decoration: regFieldDec('New password', '', Icons.lock_outline).copyWith(
                  suffixIcon: IconButton(
                    icon: Icon(_hide ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                        color: _muted),
                    onPressed: () => setState(() => _hide = !_hide),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _confirm,
                enabled: !_busy,
                obscureText: _hide,
                validator: (v) => ValidationUtils.validateConfirmPassword(_password.text, v),
                decoration: regFieldDec('Confirm new password', '', Icons.lock_outline),
              ),
            ]),
          ),
          const SizedBox(height: 14),
          _errorNote(),
          RegPrimaryButton(label: 'Change password', loading: _busy, onPressed: _reset),
          TextButton(
            onPressed: _busy
                ? null
                : () => setState(() {
                      _codeSent = false;
                      _error = null;
                    }),
            child: const Text('Use a different e-mail or send a new code'),
          ),
        ]),
      );
}
