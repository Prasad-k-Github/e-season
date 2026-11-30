import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:e_season/services/ticket_api.dart';
import 'package:e_season/utils/app_theme.dart';
import 'package:e_season/widgets/season_countdown.dart';

/// Season tickets for a month can be bought from the 25th of the month before until the 5th of that month.
class ApplicationWindow {
  final bool open;

  /// The month the tickets are for (first of that month).
  final DateTime forMonth;

  /// While open: the last day (the 5th). While closed: the day it opens (the 25th).
  final DateTime date;
  final int days; // days until [date]; 0 means today
  const ApplicationWindow(this.open, this.forMonth, this.date, this.days);
}

ApplicationWindow applicationWindow(DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  if (today.day >= 25) {
    final forMonth = DateTime(today.year, today.month + 1, 1);
    return ApplicationWindow(true, forMonth, DateTime(forMonth.year, forMonth.month, 5),
        DateTime(forMonth.year, forMonth.month, 5).difference(today).inDays);
  }
  if (today.day <= 5) {
    final close = DateTime(today.year, today.month, 5);
    return ApplicationWindow(true, DateTime(today.year, today.month, 1), close,
        close.difference(today).inDays);
  }
  final opens = DateTime(today.year, today.month, 25);
  return ApplicationWindow(false, DateTime(today.year, today.month + 1, 1), opens,
      opens.difference(today).inDays);
}

const _months = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December'
];
String _dayMonth(DateTime d) => '${d.day} ${_months[d.month - 1]}';
String _inDays(int n) => n == 0 ? 'today' : n == 1 ? 'tomorrow' : 'in $n days';

enum HomeAction { none, myPass, apply }

class HomeCard {
  final IconData icon;
  final String title, message;
  final bool urgent;
  final String? actionLabel;
  final HomeAction action;
  const HomeCard(this.icon, this.title, this.message,
      {this.urgent = false, this.actionLabel, this.action = HomeAction.none});
}

/// What matters to this passenger right now, most urgent first. At most three cards.
List<HomeCard> personalCards({
  required List<SeasonTicket> tickets,
  required List<SeasonApplicationInfo> applications,
  required DateTime now,
}) {
  final cards = <HomeCard>[];

  for (final a in applications) {
    if (a.awaitingPayment) {
      cards.add(HomeCard(Icons.payments_outlined, 'Payment waiting',
          '${a.fromStation} → ${a.toStation} was approved. Pay to get your ticket.',
          urgent: true, actionLabel: 'Open My Pass', action: HomeAction.myPass));
      break;
    }
  }

  SeasonTicket? active;
  for (final t in tickets) {
    if (t.status == 'active') {
      final d = t.daysLeft(now);
      if (d != null && d > 0 && (active == null || d < (active.daysLeft(now) ?? 9999))) active = t;
    }
  }
  if (active != null) {
    final d = active.daysLeft(now)!;
    if (d <= 7) {
      cards.add(HomeCard(
          Icons.event_available_outlined,
          d == 1 ? 'Your ticket ends today' : 'Your ticket ends in $d days',
          '${active.fromStation} → ${active.toStation}. Renew now so you can travel without a break.',
          urgent: d <= 3, actionLabel: 'Renew', action: HomeAction.myPass));
    }
  } else if (!applications.any((a) => a.awaitingPayment || a.awaitingOfficer)) {
    cards.add(const HomeCard(Icons.confirmation_num_outlined, 'No active season ticket',
        'Apply for a season ticket to travel with your QR code.',
        actionLabel: 'Apply', action: HomeAction.apply));
  }

  final w = applicationWindow(now);
  final month = _months[w.forMonth.month - 1];
  if (w.open) {
    cards.add(HomeCard(
        Icons.calendar_month_outlined,
        'Applications for $month are open',
        w.days == 0
            ? 'Last day today (${_dayMonth(w.date)}).'
            : 'Open until ${_dayMonth(w.date)} (${_inDays(w.days)}).',
        urgent: w.days <= 1));
  } else {
    cards.add(HomeCard(Icons.calendar_month_outlined, 'Next application window',
        'Tickets for $month can be bought from ${_dayMonth(w.date)} (${_inDays(w.days)}).'));
  }
  return cards.take(3).toList();
}

/// Home screen feed: cards about this passenger, then notices from the admins.
class HomeFeed extends StatefulWidget {
  final TicketApi? api;
  final DateTime? now; // tests
  final void Function(HomeAction action) onAction;
  const HomeFeed({super.key, this.api, this.now, required this.onAction});

  @override
  State<HomeFeed> createState() => _HomeFeedState();
}

class _HomeFeedState extends State<HomeFeed> {
  late final TicketApi _api = widget.api ?? TicketApi.fromEnv();
  List<SeasonTicket> _tickets = const [];
  List<SeasonApplicationInfo> _apps = const [];
  List<Announcement> _notices = const [];
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<T> _safe<T>(Future<T> f, T fallback) async {
    try {
      return await f;
    } catch (_) {
      return fallback;
    }
  }

  Future<void> _load() async {
    final r = await Future.wait<Object>([
      _safe<List<SeasonTicket>>(_api.tickets(), const []),
      _safe<List<SeasonApplicationInfo>>(_api.applications(), const []),
      _safe<List<Announcement>>(_api.announcements(), const []),
    ]);
    if (!mounted) return;
    setState(() {
      _tickets = r[0] as List<SeasonTicket>;
      _apps = r[1] as List<SeasonApplicationInfo>;
      _notices = r[2] as List<Announcement>;
      _loaded = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final cards = personalCards(
        tickets: _tickets, applications: _apps, now: widget.now ?? DateTime.now());
    final now = widget.now ?? DateTime.now();
    SeasonTicket? running;
    for (final t in _tickets) {
      final end = seasonEnd(t);
      if (t.status == 'active' && end != null && end.isAfter(now)) {
        if (running == null || end.isBefore(seasonEnd(running)!)) running = t;
      }
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (_loaded) ...[
        if (running != null)
          SeasonCountdownMini(
              ticket: running,
              clock: () => widget.now ?? DateTime.now(),
              onTap: () => widget.onAction(HomeAction.myPass)),
        for (final c in cards) _card(c),
        if (_notices.isNotEmpty) ...[
          const SizedBox(height: 10),
          _heading('Announcements'),
          for (final n in _notices) _notice(n),
        ],
      ],
    ]);
  }

  Widget _heading(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(children: [
          Container(
              width: 4,
              height: 16,
              decoration: BoxDecoration(
                  color: AppColors.gold, borderRadius: BorderRadius.circular(2))),
          const SizedBox(width: 8),
          Text(text,
              style: GoogleFonts.inter(
                  fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.deepViolet)),
        ]),
      );

  Widget _card(HomeCard c) {
    final accent = c.urgent ? AppColors.red : AppColors.gold;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: softShadow,
          border: Border(left: BorderSide(color: accent, width: 4))),
      padding: const EdgeInsets.all(14),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(c.icon, color: accent, size: 24),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(c.title,
                style: GoogleFonts.inter(
                    fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.deepViolet)),
            const SizedBox(height: 3),
            Text(c.message,
                style: GoogleFonts.inter(fontSize: 12.5, color: AppColors.muted, height: 1.35)),
            if (c.actionLabel != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: GestureDetector(
                  onTap: () => widget.onAction(c.action),
                  child: Text(c.actionLabel!,
                      style: GoogleFonts.inter(
                          fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.midViolet)),
                ),
              ),
          ]),
        ),
      ]),
    );
  }

  Widget _notice(Announcement n) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
            color: n.pinned ? const Color(0xFFFFF4DC) : Colors.white,
            borderRadius: BorderRadius.circular(14),
            boxShadow: softShadow),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(n.pinned ? Icons.push_pin_rounded : Icons.campaign_outlined,
                size: 18, color: AppColors.gold),
            const SizedBox(width: 8),
            Expanded(
              child: Text(n.title,
                  style: GoogleFonts.inter(
                      fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.deepViolet)),
            ),
          ]),
          const SizedBox(height: 6),
          Text(n.body,
              style: GoogleFonts.inter(fontSize: 13, color: AppColors.deepViolet, height: 1.4)),
        ]),
      );
}
