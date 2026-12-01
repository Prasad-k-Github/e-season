import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:e_season/utils/app_theme.dart';
import 'package:e_season/widgets/season_countdown.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'package:e_season/screens/apply_ticket_screen.dart';
import 'package:e_season/screens/payments_screen.dart';
import 'package:e_season/screens/scan_history_screen.dart';
import 'package:e_season/services/ticket_api.dart';

const _navy = Color(0xFF1A0533);
const _gold = Color(0xFFE8A020);
const _muted = Color(0xFF8A94A6);
const _green = Color(0xFF1DA462);
const _red = Color(0xFFD64545);

/// "My Pass" tab: the active season ticket as a QR code (works offline once
/// loaded, the station app checks it against the public key), plus the
/// passenger's applications and past tickets.
class MyPassTab extends StatefulWidget {
  final TicketApi? api;
  /// Called when the session is no longer valid; [message] says why.
  final void Function(String message)? onUnauthorized;
  const MyPassTab({super.key, this.api, this.onUnauthorized});

  @override
  State<MyPassTab> createState() => _MyPassTabState();
}

class _MyPassTabState extends State<MyPassTab> {
  late final TicketApi _api = widget.api ?? TicketApi.fromEnv();

  bool _loading = true;
  String? _error;
  List<SeasonTicket> _tickets = const [];
  List<SeasonApplicationInfo> _apps = const [];
  String? _busyId;
  final GlobalKey _ticketKey = GlobalKey();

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
    try {
      final tickets = await _api.tickets();
      final apps = await _api.applications();
      if (!mounted) return;
      setState(() {
        _tickets = tickets;
        _apps = apps;
        _loading = false;
      });
    } on TicketApiException catch (e) {
      if (!mounted) return;
      if (e.unauthorized) widget.onUnauthorized?.call(e.message);
      setState(() {
        _error = e.message;
        _loading = false;
      });
    }
  }

  void _snack(String text) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(text)));

  Future<void> _pay(SeasonApplicationInfo a) async {
    setState(() => _busyId = a.id);
    try {
      final r = await _api.pay(a.id);
      if (!mounted) return;
      _snack(r.paid ? 'Payment successful. Your ticket is ready.' : (r.message ?? 'Payment declined.'));
      await _load();
    } on TicketApiException catch (e) {
      if (mounted) _snack(e.message);
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  Future<void> _cancel(SeasonApplicationInfo a) async {
    setState(() => _busyId = a.id);
    try {
      await _api.cancel(a.id);
      if (!mounted) return;
      await _load();
    } on TicketApiException catch (e) {
      if (mounted) _snack(e.message);
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  Future<void> _openApply({SeasonTicket? renewFrom}) async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
          builder: (_) => ApplyTicketScreen(api: _api, renewFrom: renewFrom)),
    );
    if (changed == true) _load();
  }

  void _openPayments() => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => PaymentsScreen(api: _api)),
      );

  /// Saves the ticket card as a picture and opens the share sheet (save to
  /// Photos/Files, send by message, print).
  Future<void> _shareTicket(SeasonTicket t) async {
    try {
      final boundary = _ticketKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) return;
      final image = await boundary.toImage(pixelRatio: 3);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      if (bytes == null) return;
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/season-ticket-${t.validTo}.png');
      await file.writeAsBytes(bytes.buffer.asUint8List(), flush: true);
      await SharePlus.instance.share(ShareParams(
        files: [XFile(file.path)],
        text: 'Season ticket ${t.fromStation} to ${t.toStation}, valid until ${t.validTo}',
      ));
    } catch (_) {
      if (mounted) _snack('Could not save the ticket. Try again.');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: _navy));
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.cloud_off_rounded, color: _red, size: 40),
            const SizedBox(height: 12),
            Text(_error!, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            ElevatedButton(onPressed: _load, child: const Text('Retry')),
          ]),
        ),
      );
    }

    SeasonTicket? active;
    for (final t in _tickets) {
      if (t.isActive) {
        active = t;
        break;
      }
    }
    final past = _tickets.where((t) => t != active).toList();

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (active != null) ...[
            RepaintBoundary(key: _ticketKey, child: _ticketCard(active)),
            _ticketActions(active),
          ] else
            _noTicket(),
          if (active == null) ..._renewExpired(past),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _openPayments,
              icon: const Icon(Icons.receipt_long_rounded),
              label: const Text('Payments and receipts'),
            ),
          ),
          const SizedBox(height: 8),
          if (_apps.isNotEmpty) ...[
            _heading('Applications'),
            for (final a in _apps) _appTile(a),
          ],
          if (past.isNotEmpty) ...[
            const SizedBox(height: 8),
            _heading('Past tickets'),
            for (final t in past) _pastTile(t),
          ],
        ],
      ),
    );
  }

  Widget _ticketActions(SeasonTicket t) {
    final left = t.daysLeft();
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(children: [
        if (t.canRenew())
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
                color: const Color(0xFFFFF4DD),
                borderRadius: BorderRadius.circular(12)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                  left != null && left > 1
                      ? 'This ticket ends in $left days.'
                      : 'This ticket ends today.',
                  style: GoogleFonts.inter(fontWeight: FontWeight.w700, color: _navy)),
              const SizedBox(height: 6),
              ElevatedButton(
                onPressed: () => _openApply(renewFrom: t),
                style: ElevatedButton.styleFrom(
                    backgroundColor: _gold, foregroundColor: _navy),
                child: const Text('Renew this ticket'),
              ),
            ]),
          ),
        OutlinedButton.icon(
          onPressed: () => _shareTicket(t),
          icon: const Icon(Icons.ios_share_rounded),
          label: const Text('Save or share ticket'),
        ),
        TextButton.icon(
          onPressed: () => Navigator.push(context,
              MaterialPageRoute(builder: (_) => ScanHistoryScreen(ticket: t, api: _api))),
          icon: const Icon(Icons.history_rounded),
          label: const Text('Scan history'),
        ),
      ]),
    );
  }

  /// With no active ticket, offer to renew the most recent one that ended.
  List<Widget> _renewExpired(List<SeasonTicket> past) {
    for (final t in past) {
      if (t.status == 'expired' && t.canRenew()) {
        return [
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () => _openApply(renewFrom: t),
            child: Text('Renew ${t.fromStation} → ${t.toStation}'),
          ),
        ];
      }
    }
    return const [];
  }

  Widget _heading(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(text,
            style: GoogleFonts.inter(
                fontSize: 15, fontWeight: FontWeight.w700, color: _navy)),
      );

  Widget _noTicket() => Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
            color: Colors.white, borderRadius: BorderRadius.circular(16)),
        child: Column(children: [
          const Icon(Icons.confirmation_num_outlined, size: 44, color: _muted),
          const SizedBox(height: 8),
          Text('No active season ticket',
              style: GoogleFonts.inter(fontWeight: FontWeight.w700, color: _navy)),
          const SizedBox(height: 12),
          ElevatedButton(
            onPressed: () => _openApply(),
            style: ElevatedButton.styleFrom(
                backgroundColor: _gold, foregroundColor: _navy),
            child: const Text('Apply for a season ticket'),
          ),
        ]),
      );

  Widget _ticketCard(SeasonTicket t) => Container(
        decoration: BoxDecoration(
          gradient: AppColors.heroGradient,
          borderRadius: BorderRadius.circular(24),
          boxShadow: softShadow,
        ),
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
            child: Column(children: [
              Text('SEASON TICKET',
                  style: GoogleFonts.inter(
                      fontSize: 11,
                      letterSpacing: 3,
                      fontWeight: FontWeight.w600,
                      color: AppColors.lightGold)),
              const SizedBox(height: 6),
              Text('${t.fromStation} → ${t.toStation}',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.inter(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                      height: 1.25)),
              const SizedBox(height: 2),
              Text('${t.ticketClass[0].toUpperCase()}${t.ticketClass.substring(1)} class',
                  style: GoogleFonts.inter(color: Colors.white70, fontSize: 13)),
            ]),
          ),
          // Tear-off line with notches, like a paper ticket.
          Row(children: [
            Container(
                width: 12,
                height: 24,
                decoration: const BoxDecoration(
                    color: AppColors.bg,
                    borderRadius: BorderRadius.horizontal(right: Radius.circular(12)))),
            Expanded(
              child: LayoutBuilder(
                builder: (_, c) => Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: List.generate(
                    (c.maxWidth / 10).floor(),
                    (_) => Container(
                        width: 5, height: 1.5, color: Colors.white.withValues(alpha: 0.28)),
                  ),
                ),
              ),
            ),
            Container(
                width: 12,
                height: 24,
                decoration: const BoxDecoration(
                    color: AppColors.bg,
                    borderRadius: BorderRadius.horizontal(left: Radius.circular(12)))),
          ]),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 14),
            child: Column(children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.gold, width: 2)),
                child: QrImageView(
                  data: t.qrToken,
                  version: QrVersions.auto,
                  errorCorrectionLevel: QrErrorCorrectLevel.L,
                  size: 180,
                  backgroundColor: Colors.white,
                ),
              ),
              const SizedBox(height: 8),
              Text('Valid ${t.validFrom} to ${t.validTo}',
                  style: GoogleFonts.inter(
                      fontWeight: FontWeight.w700, color: Colors.white, fontSize: 14)),
              const SizedBox(height: 2),
              Text('Show this code to the inspector. Works offline.',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.inter(fontSize: 12, color: Colors.white60)),
              const SizedBox(height: 10),
              Divider(height: 1, color: Colors.white.withValues(alpha: 0.18)),
              const SizedBox(height: 10),
              SeasonCountdown(ticket: t, onDark: true),
            ]),
          ),
        ]),
      );

  Color _statusColor(String s) {
    switch (s) {
      case 'paid':
        return _green;
      case 'rejected':
      case 'cancelled':
        return _red;
      case 'approved_awaiting_payment':
        return _gold;
      default:
        return _muted;
    }
  }

  Widget _appTile(SeasonApplicationInfo a) {
    final busy = _busyId == a.id;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
          color: Colors.white, borderRadius: BorderRadius.circular(12)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
              child: Text('${a.fromStation} → ${a.toStation}',
                  style: GoogleFonts.inter(fontWeight: FontWeight.w700))),
          Text('LKR ${a.fareLkr}',
              style: GoogleFonts.inter(fontWeight: FontWeight.w700, color: _navy)),
        ]),
        const SizedBox(height: 2),
        Text('${a.period} · ${a.startDate} to ${a.endDate}',
            style: GoogleFonts.inter(fontSize: 12, color: _muted)),
        const SizedBox(height: 6),
        Text(a.statusLabel,
            style: GoogleFonts.inter(
                fontWeight: FontWeight.w600, color: _statusColor(a.status))),
        if (a.status == 'rejected' && a.rejectionReason != null)
          Text('Reason: ${a.rejectionReason}',
              style: GoogleFonts.inter(fontSize: 12, color: _red)),
        if (a.awaitingPayment || a.cancellable)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(children: [
              if (a.awaitingPayment)
                ElevatedButton(
                  onPressed: busy ? null : () => _pay(a),
                  style: ElevatedButton.styleFrom(
                      backgroundColor: _green, foregroundColor: Colors.white),
                  child: Text(busy ? 'Please wait…' : 'Pay now'),
                ),
              if (a.cancellable)
                TextButton(
                    onPressed: busy ? null : () => _cancel(a),
                    child: const Text('Cancel')),
            ]),
          ),
      ]),
    );
  }

  Widget _pastTile(SeasonTicket t) => ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.history_rounded, color: _muted),
        title: Text('${t.fromStation} → ${t.toStation}'),
        subtitle: Text(
            '${t.validFrom} to ${t.validTo} · ${t.status}${t.revokedReason != null ? '\nCancelled: ${t.revokedReason}' : ''}'),
      );
}
