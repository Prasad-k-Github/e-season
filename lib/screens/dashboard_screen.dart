import 'dart:async';

import 'package:flutter/material.dart';
import 'package:e_season/services/push_service.dart';
import 'package:e_season/utils/app_theme.dart';
import 'package:e_season/widgets/home_feed.dart';
import 'package:e_season/widgets/registration_widgets.dart' show pickImageWithSheet;
import 'package:e_season/widgets/news_section.dart';
import 'package:e_season/widgets/profile_avatar.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:e_season/models/passenger_profile.dart';
import 'package:e_season/screens/change_password_screen.dart';
import 'package:e_season/screens/personal_details_screen.dart';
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

  /// Live notifications. Tests turn this off (or give [liveApi] a fake connection).
  final bool live;
  final TicketApi? liveApi;
  const DashboardScreen(
      {super.key, this.repo, this.session, this.timetableApi, this.live = true, this.liveApi});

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
  int _unread = 0;
  bool _liveStarted = false;
  bool _disposed = false;
  StreamSubscription<AppNotification>? _liveSub;
  Timer? _liveRetry;
  late final TicketApi _liveApi = widget.liveApi ?? TicketApi.fromEnv();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _disposed = true;
    _liveSub?.cancel();
    _liveRetry?.cancel();
    super.dispose();
  }

  /// Opens the live connection once the passenger is signed in; reconnects a few seconds
  /// after it drops (phone sleeping, server restarting, weak signal).
  Future<void> _startLive() async {
    if (!widget.live || _liveStarted) return;
    _liveStarted = true;
    _refreshUnread();
    _connectLive();
    PushService.start(_liveApi); // phone notifications while the app is closed
  }

  Future<void> _refreshUnread() async {
    try {
      final list = await _liveApi.notifications();
      if (mounted) setState(() => _unread = list.where((n) => !n.read).length);
    } catch (_) {}
  }

  void _connectLive() {
    if (_disposed) return;
    _liveSub?.cancel();
    void again() {
      if (_disposed) return;
      _liveRetry?.cancel();
      _liveRetry = Timer(const Duration(seconds: 5), _connectLive);
    }

    _liveSub = _liveApi.notificationStream().listen(_onLive, onError: (Object e) {
      if (e is TicketApiException && e.unauthorized) return; // signed out: stop trying
      again();
    }, onDone: again, cancelOnError: true);
  }

  void _onLive(AppNotification n) {
    if (!mounted) return;
    setState(() => _unread++);
    _load(silent: true); // the account may have changed (verified, photo, ticket...)
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(
      behavior: SnackBarBehavior.floating,
      backgroundColor: _kNavy,
      duration: const Duration(seconds: 6),
      content: Row(children: [
        const Icon(Icons.notifications_active_rounded, color: _kGold, size: 20),
        const SizedBox(width: 10),
        Expanded(
            child: Text(n.title,
                maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white))),
      ]),
      action: SnackBarAction(label: 'View', textColor: _kGold, onPressed: _openNotifications),
    ));
  }

  Future<void> _openNotifications() async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationsScreen()));
    if (mounted) setState(() => _unread = 0); // opening the screen marks them read
    _refreshUnread();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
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
    if (silent && result.profile == null) return; // keep what is on screen
    setState(() {
      _loading = false;
      _profile = result.profile;
      _error = result.profile == null ? result.errorMessage : null;
    });
    if (result.profile != null) _startLive();
  }

  void _goToLogin() {
    if (mounted) Navigator.pushNamedAndRemoveUntil(context, '/login', (r) => false);
  }

  Future<void> _logout({String? message}) async {
    if (widget.live) await PushService.stop(_liveApi);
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
                  : _openNotifications,
              unread: _unread),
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
  final int unread;
  const _Header({required this.profile, this.onBell, this.photoApi, this.unread = 0});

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
            icon: Badge(
              isLabelVisible: unread > 0,
              label: Text(unread > 9 ? '9+' : '$unread'),
              backgroundColor: _kGold,
              textColor: _kNavy,
              child: Icon(
                  unread > 0 ? Icons.notifications_active_rounded : Icons.notifications_none_rounded,
                  color: Colors.white),
            ),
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
          content: Text('Your profile photo was updated.')));
      ProfileAvatar.photoVersion.value++;
      onReload();
    } on TicketApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Widget _tile(BuildContext context,
          {required IconData icon,
          required String title,
          required String subtitle,
          required VoidCallback onTap}) =>
      ListTile(
        leading: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
              color: AppColors.deepViolet.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12)),
          child: Icon(icon, color: AppColors.deepViolet, size: 21),
        ),
        title: Text(title,
            style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w600, color: _kNavy)),
        subtitle: Text(subtitle, style: GoogleFonts.inter(fontSize: 12, color: _kMuted)),
        trailing: const Icon(Icons.chevron_right_rounded, color: _kMuted),
        onTap: onTap,
      );

  @override
  Widget build(BuildContext context) {
    final divider = Divider(height: 1, indent: 70, color: AppColors.border.withValues(alpha: 0.6));
    return ListView(padding: const EdgeInsets.all(20), children: [
      Center(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 8),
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
            padding: const EdgeInsets.only(bottom: 4),
            child: TextButton.icon(
                    onPressed: () => _changePhoto(context),
                    icon: const Icon(Icons.photo_camera_outlined, size: 18),
                    label: const Text('Change photo')),
          ),
        ),
      Center(
        child: Text(profile.fullName,
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(fontSize: 18, fontWeight: FontWeight.w800, color: _kNavy)),
      ),
      if (profile.referenceNumber != null)
        Center(
          child: Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
                '${profile.referenceNumber} · ${profile.isVerified ? 'Verified' : profile.isRejected ? 'Rejected' : 'Waiting for verification'}',
                style: GoogleFonts.inter(fontSize: 12, color: _kMuted)),
          ),
        ),
      const SizedBox(height: 20),
      Container(
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), boxShadow: softShadow),
        child: Material(
          color: _kCard,
          borderRadius: BorderRadius.circular(18),
          clipBehavior: Clip.antiAlias,
          child: Column(children: [
          _tile(context,
              icon: Icons.person_outline_rounded,
              title: 'Personal details',
              subtitle: 'Name, mobile, e-mail, address',
              onTap: () async {
                final changed = await Navigator.push<bool>(
                    context,
                    MaterialPageRoute(
                        builder: (_) => PersonalDetailsScreen(profile: profile, api: photoApi)));
                if (changed == true) onReload();
              }),
          if (profile.isGovernment && profile.isVerified) ...[
            divider,
            _tile(context,
                icon: Icons.work_outline_rounded,
                title: 'Employment details',
                subtitle: profile.institution ?? 'Institution, designation, employee no.',
                onTap: () async {
                  await Navigator.pushNamed(context, '/employment');
                  onReload();
                }),
          ],
          divider,
          _tile(context,
              icon: Icons.lock_reset_rounded,
              title: 'Change password',
              subtitle: 'Use a strong password',
              onTap: () async {
                final r = await Navigator.push<Object>(context,
                    MaterialPageRoute(builder: (_) => const ChangePasswordScreen()));
                if (r == 'expired') {
                  await onLogout(message: AppStrings.sessionExpired);
                } else if (r == true && context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                    content: Text('Your password was changed.'),
                    behavior: SnackBarBehavior.floating,
                  ));
                }
              }),
          divider,
          _tile(context,
              icon: Icons.help_outline_rounded,
              title: 'Help',
              subtitle: 'Common questions',
              onTap: () => Navigator.push(
                  context, MaterialPageRoute(builder: (_) => const HelpScreen()))),
          ]),
        ),
      ),
      const SizedBox(height: 16),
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

