import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:e_season/services/ticket_api.dart';
import 'package:e_season/utils/app_theme.dart';

/// Days, hours, minutes and seconds in a [Duration] (never negative).
({int days, int hours, int minutes, int seconds}) countdownParts(Duration d) {
  final s = d.isNegative ? 0 : d.inSeconds;
  return (days: s ~/ 86400, hours: (s % 86400) ~/ 3600, minutes: (s % 3600) ~/ 60, seconds: s % 60);
}

DateTime? _day(String text) =>
    DateTime.tryParse(text.length >= 10 ? text.substring(0, 10) : text);

/// The ticket works from the start of the first day to the end of the last day.
DateTime? seasonStart(SeasonTicket t) => _day(t.validFrom);
DateTime? seasonEnd(SeasonTicket t) {
  final d = _day(t.validTo);
  return d == null ? null : DateTime(d.year, d.month, d.day + 1); // the moment the last day is over
}

/// 0.0 at the start of the season, 1.0 once it is over.
double seasonProgress(SeasonTicket t, DateTime now) {
  final a = seasonStart(t), b = seasonEnd(t);
  if (a == null || b == null) return 0;
  final total = b.difference(a).inSeconds;
  if (total <= 0) return 1;
  return (now.difference(a).inSeconds / total).clamp(0.0, 1.0);
}

/// Live count down to the end of a season ticket, with a bar showing how much of the season is used.
/// Turns amber in the last 7 days and red in the last 3.
class SeasonCountdown extends StatefulWidget {
  final SeasonTicket ticket;

  /// Draw on a dark card (inside the ticket) instead of as a white card of its own.
  final bool onDark;

  /// Replaced in tests.
  final DateTime Function() clock;
  const SeasonCountdown(
      {super.key, required this.ticket, this.onDark = false, this.clock = DateTime.now});

  @override
  State<SeasonCountdown> createState() => _SeasonCountdownState();
}

class _SeasonCountdownState extends State<SeasonCountdown> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.ticket;
    final dark = widget.onDark;
    final now = widget.clock();
    final start = seasonStart(t), end = seasonEnd(t);
    if (start == null || end == null) return const SizedBox.shrink();

    final notStarted = now.isBefore(start);
    final over = !now.isBefore(end);
    final target = notStarted ? start : end;
    final p = countdownParts(target.difference(now));
    final daysLeft = end.difference(now).inDays;
    final accent = over || (!notStarted && daysLeft < 3)
        ? (dark ? const Color(0xFFFF8A8A) : AppColors.red)
        : (!notStarted && daysLeft < 7
            ? (dark ? AppColors.lightGold : AppColors.gold)
            : (dark ? AppColors.lightGold : AppColors.green));
    final heading = over
        ? 'This season has ended'
        : notStarted
            ? 'Season starts in'
            : 'Season ends in';

    Widget box(int value, String label) => Expanded(
          child: Container(
            padding: EdgeInsets.symmetric(vertical: dark ? 6 : 10),
            decoration: BoxDecoration(
                color: dark ? Colors.white.withValues(alpha: 0.10) : AppColors.bg,
                borderRadius: BorderRadius.circular(12)),
            child: Column(children: [
              Text(value.toString().padLeft(2, '0'),
                  style: GoogleFonts.inter(
                      fontSize: dark ? 18 : 24,
                      fontWeight: FontWeight.w800,
                      color: dark ? Colors.white : AppColors.deepViolet)),
              Text(label,
                  style: GoogleFonts.inter(
                      fontSize: dark ? 9.5 : 10.5, color: dark ? Colors.white60 : AppColors.muted)),
            ]),
          ),
        );

    return Semantics(
      container: true,
      label: over ? heading : '$heading ${p.days} days ${p.hours} hours ${p.minutes} minutes',
      child: Container(
        width: double.infinity,
        padding: dark ? EdgeInsets.zero : const EdgeInsets.all(16),
        decoration: dark
            ? null
            : BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                boxShadow: softShadow),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(over ? Icons.event_busy_rounded : Icons.timer_outlined, color: accent, size: 20),
            const SizedBox(width: 8),
            Text(heading,
                style: GoogleFonts.inter(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: dark ? Colors.white : AppColors.deepViolet)),
          ]),
          if (!over) ...[
            SizedBox(height: dark ? 8 : 12),
            Row(children: [
              box(p.days, 'days'),
              const SizedBox(width: 8),
              box(p.hours, 'hours'),
              const SizedBox(width: 8),
              box(p.minutes, 'minutes'),
              const SizedBox(width: 8),
              box(p.seconds, 'seconds'),
            ]),
          ],
          if (!notStarted) ...[
            SizedBox(height: dark ? 10 : 14),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: seasonProgress(t, now),
                minHeight: dark ? 6 : 8,
                backgroundColor: dark ? Colors.white.withValues(alpha: 0.15) : AppColors.bg,
                valueColor: AlwaysStoppedAnimation(accent),
              ),
            ),
            if (!dark) ...[
            const SizedBox(height: 6),
            Text('${t.validFrom.substring(0, 10)}  →  ${t.validTo.substring(0, 10)}',
                style: GoogleFonts.inter(fontSize: 11, color: AppColors.muted)),
            ],
          ],
        ]),
      ),
    );
  }
}

/// A compact countdown for the home screen: route on the left, time left on the right.
class SeasonCountdownMini extends StatefulWidget {
  final SeasonTicket ticket;
  final VoidCallback? onTap;

  /// Replaced in tests.
  final DateTime Function() clock;
  const SeasonCountdownMini({super.key, required this.ticket, this.onTap, this.clock = DateTime.now});

  /// "12 d 05 h 30 m" while a day or more is left, otherwise "05 h 30 m 12 s".
  static String format(Duration left) {
    final p = countdownParts(left);
    String two(int v) => v.toString().padLeft(2, '0');
    return p.days > 0
        ? '${p.days} d ${two(p.hours)} h ${two(p.minutes)} m'
        : '${two(p.hours)} h ${two(p.minutes)} m ${two(p.seconds)} s';
  }

  @override
  State<SeasonCountdownMini> createState() => _SeasonCountdownMiniState();
}

class _SeasonCountdownMiniState extends State<SeasonCountdownMini> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final end = seasonEnd(widget.ticket);
    final now = widget.clock();
    if (end == null || !now.isBefore(end)) return const SizedBox.shrink();
    final left = end.difference(now);
    final urgent = left.inDays < 3;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
          gradient: AppColors.heroGradient,
          borderRadius: BorderRadius.circular(16),
          boxShadow: softShadow),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: widget.onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(children: [
              Icon(Icons.timer_outlined,
                  color: urgent ? const Color(0xFFFF8A8A) : AppColors.lightGold, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Season ends in',
                      style: GoogleFonts.inter(fontSize: 11, color: Colors.white60)),
                  Text('${widget.ticket.fromStation} → ${widget.ticket.toStation}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(
                          fontSize: 13, fontWeight: FontWeight.w600, color: Colors.white)),
                ]),
              ),
              Text(SeasonCountdownMini.format(left),
                  style: GoogleFonts.inter(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: urgent ? const Color(0xFFFF8A8A) : AppColors.lightGold)),
            ]),
          ),
        ),
      ),
    );
  }
}
