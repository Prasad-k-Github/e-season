import 'package:flutter/material.dart';

import 'package:e_season/services/password_api.dart';
import 'package:e_season/utils/validation_utils.dart';
import 'package:e_season/widgets/registration_widgets.dart';

const _muted = RegColors.muted;
const _red = Color(0xFFD64545);

/// Signed-in passenger changes their password. Pops `true` when done and
/// `'expired'` when the session is no longer valid.
class ChangePasswordScreen extends StatefulWidget {
  final PasswordApi? api;
  const ChangePasswordScreen({super.key, this.api});

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  late final PasswordApi _api = widget.api ?? PasswordApi.fromEnv();
  final _current = TextEditingController();
  final _new = TextEditingController();
  final _confirm = TextEditingController();
  final _key = GlobalKey<FormState>();
  bool _busy = false;
  bool _hide = true;
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _new.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_key.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _api.change(currentPassword: _current.text, newPassword: _new.text);
      if (!mounted) return;
      Navigator.pop(context, true);
    } on PasswordApiException catch (e) {
      if (!mounted) return;
      if (e.unauthorized) {
        Navigator.pop(context, 'expired');
        return;
      }
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  InputDecoration _dec(String label) => regFieldDec(label, '', Icons.lock_outline).copyWith(
        suffixIcon: IconButton(
          icon: Icon(_hide ? Icons.visibility_off_outlined : Icons.visibility_outlined,
              color: _muted),
          onPressed: () => setState(() => _hide = !_hide),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return RegistrationScaffold(
      title: 'Change password',
      subtitle: 'Enter your current password and a new one',
      child: Form(
        key: _key,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          RegCard(
            child: Column(children: [
              TextFormField(
                controller: _current,
                enabled: !_busy,
                obscureText: _hide,
                validator: ValidationUtils.validateLoginPassword,
                decoration: _dec('Current password'),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _new,
                enabled: !_busy,
                obscureText: _hide,
                validator: ValidationUtils.validatePassword,
                decoration: _dec('New password'),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _confirm,
                enabled: !_busy,
                obscureText: _hide,
                validator: (v) => ValidationUtils.validateConfirmPassword(_new.text, v),
                decoration: regFieldDec('Confirm new password', '', Icons.lock_outline),
              ),
            ]),
          ),
          const SizedBox(height: 14),
          if (_error != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              margin: const EdgeInsets.only(bottom: 14),
              decoration: BoxDecoration(
                  color: _red.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10)),
              child: Text(_error!, style: const TextStyle(color: _red)),
            ),
          RegPrimaryButton(label: 'Change password', loading: _busy, onPressed: _save),
        ]),
      ),
    );
  }
}
