import 'package:flutter/material.dart';
import 'package:e_season/utils/app_theme.dart';
import 'package:e_season/widgets/change_email_dialog.dart';
import 'package:e_season/widgets/home_feed.dart';
import 'package:e_season/widgets/registration_widgets.dart' show pickImageWithSheet;
import 'package:e_season/widgets/news_section.dart';
import 'package:e_season/widgets/profile_avatar.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:e_season/models/passenger_profile.dart';
import 'package:e_season/screens/change_password_screen.dart';
import 'package:e_season/screens/help_screen.dart';
import 'package:e_season/screens/my_pass_tab.dart';
import 'package:e_season/screens/timetable_screen.dart';
import 'package:e_season/screens/notifications_screen.dart';
import 'package:e_season/services/profile_repository.dart';
import 'package:e_season/services/session_store.dart';
import 'package:e_season/services/ticket_api.dart';
import 'package:e_season/utils/app_strings.dart';

const _kNavy   = Color(0xFF1A0533);
const _kGold   = Color(0xFFE8A020);
const _kBg     = Color(0xFFF5F3F9);
const _kCard   = Colors.white;
const _kMuted  = Color(0xFF8A94A6);
const _kRed    = Color(0xFFD64545);

/// Home after login. Everything shown comes from the signed-in passenger's
/// profile; until the admin has verified the account every tab shows a message
/// explaining why instead of its content.
class DashboardScreen extends StatefulWidget {
  final ProfileRepository? repo;
  final SessionStore? session;

  /// Replaced in tests so the Schedule tab needs no server.
  final TicketApi? timetableApi;
  const DashboardScreen({super.key, this.repo, this.session, this.timetableApi});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  late final ProfileRepository _repo = widget.repo ?? createProfileRepository();
  late final SessionStore _session = widget.session ?? SecureSessionStore();

  int _idx = 0;
  final int _passRefresh = 0; // part of the My Pass key
  bool _loading = true;
  String? _error;
  PassengerProfile? _profile;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    String? token;
    try {
      token = await _session.readToken();
    } catch (_) {
      token = null;
    }
    if (token == null) {
      _goToLogin();
      return;
    }
    final result = await _repo.fetch(token);
    if (!mounted) return;
    if (result.sessionExpired) {
      await _logout(message: result.errorMessage);
      return;
    }
    setState(() {
      _loading = false;
      _profile = result.profile;
      _error = result.profile == null ? result.errorMessage : null;
    });
  }

  void _goToLogin() {
    if (mounted) Navigator.pushNamedAndRemoveUntil(context, '/login', (r) => false);
  }

  Future<void> _logout({String? message}) async {
    try {
      await _session.clear();
    } catch (_) {}
    if (!mounted) return;
    if (message != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    }
    _goToLogin();
  }

  @override
  Widget build(BuildContext context) {
    final profile = _profile;
    return Scaffold(
      backgroundColor: _kBg,
      body: SafeArea(
        child: Column(children: [
          _Header(
              profile: profile,
              photoApi: widget.timetableApi,
              onBell: profile == null
                  ? null
                  : () => Navigator.push(context,
                      MaterialPageRoute(builder: (_) => const NotificationsScreen()))),
          Expanded(child: _body(profile)),
        ]),
      ),
      bottomNavigationBar: profile == null ? null : _bottomNav(profile),
    );
  }

  Widget _body(PassengerProfile? profile) {
    if (_loading) {
      return Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
        const CircularProgressIndicator(color: _kNavy),
        const SizedBox(height: 14),
        Text(AppStrings.dashLoading,
            style: GoogleFonts.inter(fontSize: 12, color: _kMuted)),
      ]));
    }
    if (profile == null) {
      return _Message(
        icon: Icons.cloud_off_rounded,
        color: _kRed,
        title: _error ?? AppStrings.serverUnreachable,
        message: '',
        actionLabel: AppStrings.dashRetry,
        onAction: _load,
      );
    }
    // The profile tab is always reachable so the passenger can log out.
    if (_idx == 3) return _ProfileTab(profile: profile, onLogout: _logout, onReload: _load, photoApi: widget.timetableApi);
    // Train times are public information: no verification needed.
    if (_idx == 2) return TimetableScreen(embedded: true, api: widget.timetableApi);
    if (!profile.isVerified) return _lockedMessage(profile);
    if (_idx == 0) {
      return _HomeTab(
          profile: profile,
          newsApi: widget.timetableApi,
          onOpenMyPass: () => setState(() => _idx = 1));
    }
    if (_idx == 1) {
      return MyPassTab(
        key: ValueKey('my-pass-$_passRefresh'),
        onUnauthorized: (m) => _logout(
            message: m.isEmpty || m == 'Please sign in again.' ? AppStrings.sessionExpired : m),
      );
    }
    return const SizedBox.shrink();
  }

  Widget _lockedMessage(PassengerProfile p) {
    final institution = p.verificationStatus == 'pending_institution_approval';
    final rejected = p.isRejected;
    final reason = rejected && p.rejectionReason != null
        ? '\n\n${AppStrings.dashReason}: ${p.rejectionReason}'
        : '';
    return _Message(
      icon: rejected ? Icons.cancel_outlined : Icons.hourglass_top_rounded,
      color: rejected ? _kRed : _kGold,
      title: rejected
          ? AppStrings.dashRejectedTitle
          : institution
              ? AppStrings.dashInstitutionTitle
              : AppStrings.dashPendingTitle,
      message: (rejected
              ? AppStrings.dashRejectedMessage
              : institution
                  ? AppStrings.dashInstitutionMessage
                  : AppStrings.dashPendingMessage) +
          reason,
      footer: p.referenceNumber == null ? null : 'Ref: ${p.referenceNumber}',
      actionLabel: AppStrings.dashRetry,
      onAction: _load,
    );
  }

  void _apply(PassengerProfile profile) {
    if (!profile.isVerified) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('You can apply once your account is verified.')));
      return;
    }
    Navigator.pushNamed(context, '/apply-season');
  }

  Widget _navItem(int index, IconData icon, IconData activeIcon, String label) {
    final selected = _idx == index;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _idx = index),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(selected ? activeIcon : icon,
                color: selected ? AppColors.deepViolet : _kMuted, size: 24),
            const SizedBox(height: 3),
            Text(label,
                style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
                    color: selected ? AppColors.deepViolet : _kMuted)),
            const SizedBox(height: 3),
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: selected ? 18 : 0,
              height: 3,
              decoration: BoxDecoration(
                  color: AppColors.gold, borderRadius: BorderRadius.circular(2)),
            ),
          ]),
        ),
      ),
    );
  }

  /// Four tabs with a bigger gold Apply button in the middle.
  Widget _bottomNav(PassengerProfile profile) => SafeArea(
        top: false,
        child: SizedBox(
          height: 84,
          child: Stack(children: [
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 66,
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  boxShadow: [
                    BoxShadow(
                        color: AppColors.deepViolet.withValues(alpha: 0.10),
                        blurRadius: 24,
                        offset: const Offset(0, -6)),
                  ],
                  borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(20), topRight: Radius.circular(20)),
                ),
                child: Row(children: [
                  _navItem(0, Icons.home_outlined, Icons.home_rounded, 'Home'),
                  _navItem(1, Icons.confirmation_num_outlined,
                      Icons.confirmation_num_rounded, 'My Pass'),
                  const Expanded(child: SizedBox()), // room for the Apply button
                  _navItem(2, Icons.schedule_outlined, Icons.schedule_rounded, 'Schedule'),
                  _navItem(3, Icons.person_outline_rounded, Icons.person_rounded, 'Profile'),
                ]),
              ),
            ),
            Align(
              alignment: Alignment.bottomCenter,
              child: SizedBox(
                width: 84,
                height: 84,
                child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                  Tooltip(
                    message: 'Apply for a season ticket',
                    child: Material(
                      color: Colors.transparent,
                      shape: const CircleBorder(),
                      child: InkWell(
                        key: const Key('nav-apply'),
                        customBorder: const CircleBorder(),
                        onTap: () => _apply(profile),
                        child: Container(
                          width: 60,
                          height: 60,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: const LinearGradient(
                                colors: [AppColors.lightGold, AppColors.gold],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight),
                            border: Border.all(color: Colors.white, width: 4),
                            boxShadow: [
                              BoxShadow(
                                  color: AppColors.gold.withValues(alpha: 0.5),
                                  blurRadius: 16,
                                  offset: const Offset(0, 6)),
                            ],
                          ),
                          child: const Icon(Icons.add_rounded,
                              size: 32, color: AppColors.deepViolet),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text('Apply',
                      style: GoogleFonts.inter(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: AppColors.deepViolet)),
                  const SizedBox(height: 4),
                ]),
              ),
            ),
          ]),
        ),
      );
}

// ═══════════════════════════════════════════════════════════════
//  Pieces
// ═══════════════════════════════════════════════════════════════

class _Header extends StatelessWidget {
  final PassengerProfile? profile;
  final VoidCallback? onBell;
  final TicketApi? photoApi;
  const _Header({required this.profile, this.onBell, this.photoApi});

  @override
  Widget build(BuildContext context) {
    final p = profile;
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: AppColors.heroGradient,
        borderRadius: BorderRadius.only(
            bottomLeft: Radius.circular(28), bottomRight: Radius.circular(28)),
        border: Border(bottom: BorderSide(color: AppColors.gold, width: 2)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 22),
      child: Row(children: [
        ProfileAvatar(initial: p?.initial ?? '', hasPhoto: p?.hasPhoto ?? false, api: photoApi),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Welcome back',
                style: GoogleFonts.inter(fontSize: 12, color: Colors.white54)),
            Text(p == null || p.fullName.isEmpty ? '…' : p.fullName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.inter(
                    fontSize: 16, fontWeight: FontWeight.w700, color: Colors.white)),
          ]),
        ),
        if (p != null) _StatusChip(profile: p),
        if (onBell != null)
          IconButton(
            tooltip: 'Notifications',
            onPressed: onBell,
            icon: const Icon(Icons.notifications_none_rounded, color: Colors.white),
          ),
      ]),
    );
  }
}

class _StatusChip extends StatelessWidget {
  final PassengerProfile profile;
  const _StatusChip({required this.profile});

  @override
  Widget build(BuildContext context) {
    final color = profile.isVerified
        ? const Color(0xFF4CE490)
        : profile.isRejected
            ? const Color(0xFFFF8A8A)
            : _kGold;
    final label = profile.isVerified
        ? 'VERIFIED'
        : profile.isRejected
            ? 'REJECTED'
            : 'PENDING';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(label,
          style: GoogleFonts.inter(
              fontSize: 10,
              color: color,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5)),
    );
  }
}

class _HomeTab extends StatelessWidget {
  final PassengerProfile profile;
  final TicketApi? newsApi;
  final VoidCallback onOpenMyPass;
  const _HomeTab({required this.profile, required this.onOpenMyPass, this.newsApi});

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: AppColors.heroGradient,
              borderRadius: BorderRadius.circular(20),
              boxShadow: softShadow,
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const Icon(Icons.verified_user_outlined,
                    color: Color(0xFF4CE490), size: 20),
                const SizedBox(width: 8),
                Text('Account verified',
                    style: GoogleFonts.inter(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: Colors.white)),
              ]),
              const SizedBox(height: 10),
              Text('Hello ${profile.firstName}, you can now apply for a season ticket.',
                  style: GoogleFonts.inter(fontSize: 12, color: Colors.white70)),
              if (profile.referenceNumber != null) ...[
                const SizedBox(height: 10),
                Text('Ref: ${profile.referenceNumber}',
                    style: GoogleFonts.inter(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Colors.white)),
              ],
            ]),
          ),
          if (profile.employmentRemoved) ...[
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                  color: _kRed.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10)),
              child: const Text(
                  'Your institution removed you as an employee, so you cannot apply for a government season ticket. Open Profile > Employment details to rejoin.',
                  style: TextStyle(color: _kRed)),
            ),
          ],
          const SizedBox(height: 18),
          _ApplyButton(onTap: () => Navigator.pushNamed(context, '/apply-season')),
          const SizedBox(height: 26),
          HomeFeed(api: newsApi, onAction: (a) {
            if (a == HomeAction.apply) {
              Navigator.pushNamed(context, '/apply-season');
            } else if (a == HomeAction.myPass) {
              onOpenMyPass();
            }
          }),
          const SizedBox(height: 16),
          NewsSection(api: newsApi, title: 'Other train news'),
        ]),
      );
}

class _ProfileTab extends StatelessWidget {
  final PassengerProfile profile;
  final Future<void> Function({String? message}) onLogout;
  final VoidCallback onReload;
  final TicketApi? photoApi;
  const _ProfileTab({required this.profile, required this.onLogout, required this.onReload, this.photoApi});

  Future<void> _changePhoto(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final path = await pickImageWithSheet(context);
    if (path == null) return;
    try {
      await (photoApi ?? TicketApi.fromEnv()).requestPhotoChange(path);
      messenger.showSnackBar(const SnackBar(
          content: Text('New photo sent. It shows after an admin approves it.')));
      onReload();
    } on TicketApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _changeEmail(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final changed = await showDialog<bool>(
        context: context, builder: (_) => ChangeEmailDialog(api: photoApi));
    if (changed == true) {
      messenger.showSnackBar(const SnackBar(content: Text('E-mail address changed.')));
      onReload();
    }
  }

  Future<void> _editAddress(BuildContext context) async {
    final controller = TextEditingController(text: profile.address ?? '');
    final messenger = ScaffoldMessenger.of(context);
    final saved = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Change address'),
        content: TextField(
          controller: controller,
          maxLines: 3,
          maxLength: 500,
          decoration: const InputDecoration(hintText: 'Street, town'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
              onPressed: () => Navigator.pop(ctx, controller.text.trim()),
              child: const Text('Save')),
        ],
      ),
    );
    if (saved == null || saved.length < 3) return;
    try {
      await TicketApi.fromEnv().updateAddress(saved);
      messenger.showSnackBar(const SnackBar(content: Text('Address saved.')));
      onReload();
    } on TicketApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget row(IconData icon, String label, String? value) => value == null
        ? const SizedBox.shrink()
        : ListTile(
            leading: Icon(icon, color: _kNavy),
            title: Text(label,
                style: GoogleFonts.inter(fontSize: 11, color: _kMuted)),
            subtitle: Text(value,
                style: GoogleFonts.inter(
                    fontSize: 14, fontWeight: FontWeight.w600, color: _kNavy)),
          );
    return ListView(padding: const EdgeInsets.all(20), children: [
      Center(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: ProfileAvatar(
              initial: profile.initial,
              hasPhoto: profile.hasPhoto,
              radius: 46,
              api: photoApi),
        ),
      ),
      if (profile.isVerified)
        Center(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: profile.pendingPhoto
                ? Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                        color: const Color(0xFFFFF4DC),
                        borderRadius: BorderRadius.circular(20)),
                    child: Text('New photo waiting for approval',
                        style: GoogleFonts.inter(fontSize: 12, color: _kNavy)),
                  )
                : TextButton.icon(
                    onPressed: () => _changePhoto(context),
                    icon: const Icon(Icons.photo_camera_outlined, size: 18),
                    label: const Text('Change photo')),
          ),
        ),
      Container(
        decoration: BoxDecoration(
            color: _kCard, borderRadius: BorderRadius.circular(16)),
        child: Column(children: [
          row(Icons.person_outline, 'Name', profile.fullName),
          row(Icons.phone_outlined, 'Mobile', profile.phone),
          row(Icons.mail_outline, 'Email', profile.email),
          row(Icons.tag, 'Reference', profile.referenceNumber),
          row(Icons.home_outlined, 'Address', profile.address ?? 'Not added'),
          if (profile.isGovernment) ...[
            row(Icons.account_balance_outlined, 'Institution', profile.institution),
            row(Icons.badge_outlined, 'Designation', profile.designation),
            row(Icons.numbers_rounded, 'Employee no.', profile.employeeNo),
          ],
          row(
              Icons.verified_outlined,
              'Status',
              profile.isVerified
                  ? 'Verified'
                  : profile.isRejected
                      ? 'Rejected'
                      : 'Waiting for verification'),
        ]),
      ),
      const SizedBox(height: 20),
      if (profile.isGovernment && profile.isVerified) ...[
        OutlinedButton.icon(
          onPressed: () async {
            await Navigator.pushNamed(context, '/employment');
            onReload();
          },
          icon: const Icon(Icons.work_outline_rounded),
          label: const Text('Employment details'),
        ),
        const SizedBox(height: 10),
      ],
      OutlinedButton.icon(
        onPressed: () => _changeEmail(context),
        icon: const Icon(Icons.alternate_email_rounded),
        label: const Text('Change e-mail'),
      ),
      const SizedBox(height: 10),
      OutlinedButton.icon(
        onPressed: () => _editAddress(context),
        icon: const Icon(Icons.edit_location_alt_outlined),
        label: const Text('Change address'),
      ),
      const SizedBox(height: 10),
      OutlinedButton.icon(
        onPressed: () => Navigator.push(
            context, MaterialPageRoute(builder: (_) => const HelpScreen())),
        icon: const Icon(Icons.help_outline_rounded),
        label: const Text('Help'),
      ),
      const SizedBox(height: 10),
      OutlinedButton.icon(
        onPressed: () async {
          final r = await Navigator.push<Object>(
              context, MaterialPageRoute(builder: (_) => const ChangePasswordScreen()));
          if (r == 'expired') {
            await onLogout(message: AppStrings.sessionExpired);
          } else if (r == true && context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text('Your password was changed.'),
              behavior: SnackBarBehavior.floating,
            ));
          }
        },
        icon: const Icon(Icons.lock_reset_rounded),
        label: const Text('Change password'),
      ),
      const SizedBox(height: 10),
      OutlinedButton.icon(
        onPressed: () => onLogout(),
        icon: const Icon(Icons.logout_rounded),
        label: const Text(AppStrings.dashLogout),
      ),
    ]);
  }
}

class _Message extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title, message;
  final String? footer, actionLabel;
  final VoidCallback? onAction;
  const _Message({
    required this.icon,
    required this.color,
    required this.title,
    required this.message,
    this.footer,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12), shape: BoxShape.circle),
              child: Icon(icon, color: color, size: 38),
            ),
            const SizedBox(height: 18),
            Text(title,
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                    fontSize: 17, fontWeight: FontWeight.w800, color: _kNavy)),
            if (message.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(message,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.inter(
                      fontSize: 13, color: _kMuted, height: 1.5)),
            ],
            if (footer != null) ...[
              const SizedBox(height: 12),
              Text(footer!,
                  style: GoogleFonts.inter(
                      fontSize: 12, fontWeight: FontWeight.w700, color: _kNavy)),
            ],
            if (actionLabel != null) ...[
              const SizedBox(height: 18),
              TextButton(onPressed: onAction, child: Text(actionLabel!)),
            ],
          ]),
        ),
      );
}

/// The main call to action on Home: big, gold and impossible to miss.
class _ApplyButton extends StatelessWidget {
  final VoidCallback onTap;
  const _ApplyButton({required this.onTap});

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        child: Container(
          decoration: BoxDecoration(
            gradient: const LinearGradient(
                colors: [AppColors.lightGold, AppColors.gold],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight),
            borderRadius: BorderRadius.circular(18),
            boxShadow: [
              BoxShadow(
                  color: AppColors.gold.withValues(alpha: 0.45),
                  blurRadius: 22,
                  offset: const Offset(0, 8)),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(18),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
                child: Row(children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                        color: AppColors.deepViolet, borderRadius: BorderRadius.circular(14)),
                    child: const Icon(Icons.confirmation_num_rounded,
                        color: AppColors.lightGold, size: 24),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(AppStrings.applySeasonCta,
                          style: GoogleFonts.inter(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: AppColors.deepViolet)),
                      Text('Choose your route and pay in minutes',
                          style: GoogleFonts.inter(
                              fontSize: 12, color: AppColors.deepViolet.withValues(alpha: 0.75))),
                    ]),
                  ),
                  const Icon(Icons.arrow_forward_rounded, color: AppColors.deepViolet),
                ]),
              ),
            ),
          ),
        ),
      );
}

