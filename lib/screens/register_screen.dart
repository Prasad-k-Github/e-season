import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:e_season/models/registration_data.dart';
import 'package:e_season/models/registration_draft.dart';
import 'package:e_season/screens/registration_flow.dart';
import 'package:e_season/services/draft_store.dart';
import 'package:e_season/services/google_auth.dart';
import 'package:e_season/services/google_sign_in_flow.dart';
import 'package:e_season/services/session_store.dart';
import 'package:e_season/services/registration_repository.dart';
import 'package:e_season/services/secure_draft_store.dart';
import 'package:e_season/services/registration_repository_factory.dart';
import 'package:e_season/utils/app_strings.dart';
import 'package:e_season/utils/validation_utils.dart';
import 'package:e_season/widgets/registration_widgets.dart';

/// Registration step 1: passenger type and common details. Later steps are
/// separate pages, see [RegistrationFlow].
class RegisterScreen extends StatefulWidget {
  final PassengerType initialType;

  /// Defaults to the repository chosen in `.env` (real API or offline mock).
  final RegistrationRepository? repository;

  /// Where the half-finished registration is kept between steps. Defaults to
  /// the device's encrypted storage.
  final DraftStore? store;

  /// Set when the person came from "Continue with Google": the form starts with the Google
  /// name and e-mail, and the e-mail needs no code because Google already proved it.
  final GoogleOutcome? google;
  final GoogleTokenSource? googleSource;
  final GoogleAuthApi? googleApi;
  final SessionStore? session;

  const RegisterScreen({
    super.key,
    this.initialType = PassengerType.general,
    this.repository,
    this.store,
    this.google,
    this.googleSource,
    this.googleApi,
    this.session,
  });

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  /// The server stores `en`, `si` or `ta`.
  static const _languages = {
    'en': AppStrings.languageEnglish,
    'si': AppStrings.languageSinhala,
    'ta': AppStrings.languageTamil,
  };

  final _formKey         = GlobalKey<FormState>();
  final _nameCtrl        = TextEditingController();
  final _addressCtrl     = TextEditingController();
  final _nicCtrl         = TextEditingController();
  final _dobCtrl         = TextEditingController();
  final _emailCtrl       = TextEditingController();
  final _phoneCtrl       = TextEditingController();
  final _employerCtrl    = TextEditingController();

  late final RegistrationFlow _flow = RegistrationFlow(
    draft: RegistrationDraft(type: widget.initialType),
    repo: widget.repository ?? createRegistrationRepository(),
    store: widget.store ?? SecureDraftStore(),
  );

  RegistrationDraft get _draft => _flow.draft;

  @override
  void initState() {
    super.initState();
    _nameCtrl.text    = _draft.fullName;
    _addressCtrl.text = _draft.address;
    _nicCtrl.text     = _draft.nic;
    _emailCtrl.text   = _draft.email;
    _phoneCtrl.text   = _draft.phone;
    _employerCtrl.text = _draft.employerName;
    final date = _draft.dateOfBirth;
    if (date != null) _dobCtrl.text = _formatDate(date);
    final g = widget.google;
    if (g != null) {
      _applyGoogle(g);
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) => _offerResume());
    }
  }

  /// If an earlier registration was left unfinished on this device, offer to
  /// carry on from the last completed page.
  Future<void> _offerResume() async {
    SavedRegistration? saved;
    try {
      saved = await _flow.store.load();
    } catch (_) {
      return; // storage unavailable: just start a new registration
    }
    if (saved == null || !mounted) return;

    final resume = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: Text(AppStrings.resumeTitle,
            style: GoogleFonts.inter(fontWeight: FontWeight.w700)),
        content: Text(AppStrings.resumeMessage, style: GoogleFonts.inter()),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text(AppStrings.resumeStartOver),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(AppStrings.resumeContinue),
          ),
        ],
      ),
    );
    if (!mounted) return;

    if (resume != true) {
      await _flow.store.clear();
      return;
    }
    setState(() {
      _draft.copyFrom(saved!.draft);
      _nameCtrl.text    = _draft.fullName;
      _addressCtrl.text = _draft.address;
      _nicCtrl.text     = _draft.nic;
      _emailCtrl.text   = _draft.email;
      _phoneCtrl.text   = _draft.phone;
      _employerCtrl.text = _draft.employerName;
      final date = _draft.dateOfBirth;
      _dobCtrl.text = date == null ? '' : _formatDate(date);
    });
    _flow.resume(context, saved.step);
  }

  @override
  void dispose() {
    _nameCtrl.dispose(); _addressCtrl.dispose(); _nicCtrl.dispose();
    _dobCtrl.dispose(); _emailCtrl.dispose(); _phoneCtrl.dispose();
    _employerCtrl.dispose();
    super.dispose();
  }

  static String _formatDate(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  Future<void> _pickDateOfBirth(FormFieldState<String> field) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _draft.dateOfBirth ?? DateTime(now.year - 30),
      firstDate: DateTime(1920),
      lastDate: now,
    );
    if (picked == null || !mounted) return;
    _dobCtrl.text = _formatDate(picked);
    field.didChange(_dobCtrl.text);
    setState(() => _draft.dateOfBirth = picked);
  }

  void _clearDateOfBirth(FormFieldState<String> field) {
    _dobCtrl.clear();
    field.didChange('');
    setState(() => _draft.dateOfBirth = null);
  }

  void _next() {
    if (!_formKey.currentState!.validate()) return;
    _draft
      ..fullName = _nameCtrl.text
      ..address  = _addressCtrl.text
      ..nic      = _nicCtrl.text
      ..email    = _emailCtrl.text
      ..phone    = _phoneCtrl.text
      ..employerName = _draft.isGovernment ? '' : _employerCtrl.text;
    _flow.pushNext(context, RegStep.details);
  }

  bool _googleLocked = false;

  /// Starts the form from a Google account: name filled in, e-mail verified and locked.
  void _applyGoogle(GoogleOutcome g) {
    _googleLocked = true;
    if (_nameCtrl.text.trim().isEmpty && (g.name ?? '').isNotEmpty) _nameCtrl.text = g.name!;
    _emailCtrl.text = g.email ?? '';
    _draft
      ..email = g.email ?? ''
      ..registrationToken = g.registrationToken
      ..verifiedEmail = g.email;
  }

  Future<void> _googleRegister() => continueWithGoogle(
        context,
        source: widget.googleSource ?? PluginGoogleTokenSource(),
        api: widget.googleApi ?? GoogleAuthApi.fromEnv(),
        session: widget.session ?? SecureSessionStore(),
        onNewAccount: (g) => setState(() => _applyGoogle(g)),
      );

  @override
  Widget build(BuildContext context) {
    return RegistrationScaffold(
      title: AppStrings.createAccount,
      subtitle: AppStrings.stepDetails,
      step: _flow.numberOf(RegStep.details),
      totalSteps: _flow.total,
      child: Form(
        key: _formKey,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        child: Column(children: [
          // Passenger type
          RegCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const RegSectionTitle(AppStrings.passengerType),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: _TypeOption(
                  label: AppStrings.typeGovernment,
                  icon: Icons.badge_outlined,
                  selected: _draft.isGovernment,
                  onTap: () => setState(
                      () => _draft.setType(PassengerType.government)),
                )),
                const SizedBox(width: 10),
                Expanded(child: _TypeOption(
                  label: AppStrings.typeGeneral,
                  icon: Icons.person_outline_rounded,
                  selected: !_draft.isGovernment,
                  onTap: () => setState(
                      () => _draft.setType(PassengerType.general)),
                )),
              ]),
            ]),
          ),
          const SizedBox(height: 16),

          // Common details
          RegCard(
            child: Column(children: [
              RegField(controller: _nameCtrl, label: AppStrings.fullNameLabel, hint: AppStrings.fullNameHint, icon: Icons.person_outline_rounded, type: TextInputType.name, validator: ValidationUtils.validateName),
              const SizedBox(height: 12),
              RegField(controller: _addressCtrl, label: AppStrings.addressLabel, hint: AppStrings.addressHint, icon: Icons.home_outlined, type: TextInputType.streetAddress, validator: ValidationUtils.validateAddress),
              const SizedBox(height: 12),
              RegField(controller: _nicCtrl, label: AppStrings.nicLabel, hint: AppStrings.nicHint, icon: Icons.credit_card_outlined, validator: ValidationUtils.validateNIC),
              const SizedBox(height: 12),
              RegField(controller: _phoneCtrl, label: AppStrings.mobileLabel, hint: AppStrings.mobileHint, icon: Icons.phone_outlined, type: TextInputType.phone, validator: ValidationUtils.validatePhone),
              const SizedBox(height: 12),
              FormField<String>(
                validator: (_) =>
                    ValidationUtils.validateDateOfBirth(_draft.dateOfBirth),
                builder: (field) => TextField(
                  controller: _dobCtrl,
                  readOnly: true,
                  onTap: () => _pickDateOfBirth(field),
                  decoration: regFieldDec(AppStrings.dateOfBirthLabel,
                          AppStrings.dateOfBirthHint, Icons.cake_outlined)
                      .copyWith(
                    errorText: field.errorText,
                    suffixIcon: _draft.dateOfBirth == null
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.close_rounded,
                                size: 18, color: RegColors.muted),
                            onPressed: () => _clearDateOfBirth(field),
                          ),
                  ),
                  style: GoogleFonts.inter(
                      fontSize: 14, color: RegColors.deepViolet),
                ),
              ),
              const SizedBox(height: 12),
              RegField(controller: _emailCtrl, label: AppStrings.emailLabel, hint: AppStrings.emailHint, icon: Icons.email_outlined, type: TextInputType.emailAddress, readOnly: _googleLocked, validator: (v) => ValidationUtils.validateEmail(v?.trim())),
              const SizedBox(height: 12),
              RegDropdown(
                label: AppStrings.languageLabel,
                hint: AppStrings.languageHint,
                icon: Icons.language_rounded,
                value: _languages[_draft.preferredLanguage],
                items: _languages.values.toList(),
                onChanged: (v) => setState(() => _draft.preferredLanguage =
                    _languages.entries
                        .firstWhere((e) => e.value == v,
                            orElse: () => const MapEntry('en', ''))
                        .key),
                validator: (_) => null,
              ),
              if (!_draft.isGovernment) ...[
                const SizedBox(height: 12),
                RegField(controller: _employerCtrl, label: AppStrings.employerLabel, hint: AppStrings.employerHint, icon: Icons.business_outlined, validator: ValidationUtils.validateOptionalText),
              ],
            ]),
          ),
          const SizedBox(height: 20),

          RegPrimaryButton(label: AppStrings.next, onPressed: _next),
          const SizedBox(height: 20),

          Row(children: [
            const Expanded(child: Divider(color: RegColors.border, thickness: 1)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(AppStrings.or,
                  style: GoogleFonts.inter(
                      fontSize: 12, color: RegColors.muted)),
            ),
            const Expanded(child: Divider(color: RegColors.border, thickness: 1)),
          ]),
          const SizedBox(height: 20),

          // Google sign up
          SizedBox(
            width: double.infinity, height: 50,
            child: OutlinedButton.icon(
              onPressed: _googleRegister,
              icon: Image.asset('assets/images/google_logo.png', height: 20),
              label: Text(AppStrings.signUpWithGoogle,
                  style: GoogleFonts.inter(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: RegColors.deepViolet)),
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: RegColors.border, width: 1.5),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
                backgroundColor: Colors.white,
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

// ─── Passenger type option ───────────────────────────────────────────
class _TypeOption extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;
  const _TypeOption({required this.label, required this.icon,
    required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
          decoration: BoxDecoration(
            color: selected ? RegColors.deepViolet : RegColors.bg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
                color: selected ? RegColors.deepViolet : RegColors.border,
                width: 1.5),
          ),
          child: Column(children: [
            Icon(icon, size: 22,
                color: selected ? RegColors.gold : RegColors.muted),
            const SizedBox(height: 6),
            Text(label,
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                    fontSize: 12, fontWeight: FontWeight.w600,
                    color: selected ? Colors.white : RegColors.deepViolet)),
          ]),
        ),
      );
}
