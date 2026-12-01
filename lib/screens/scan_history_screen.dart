import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:e_season/services/ticket_api.dart';
import 'package:e_season/utils/app_theme.dart';

/// When an inspector checked this ticket: the date and time, where, and what the result was.
/// Seeing an unexpected check here is a sign someone copied the ticket picture.
class ScanHistoryScreen extends StatefulWidget {
  final SeasonTicket ticket;
  final TicketApi? api;
  const ScanHistoryScreen({super.key, required this.ticket, this.api});

  @override
  State<ScanHistoryScreen> createState() => _ScanHistoryScreenState();
}

class _ScanHistoryScreenState extends State<ScanHistoryScreen> {
  late final TicketApi _api = widget.api ?? TicketApi.fromEnv();
  bool _loading = true;
  String? _error;
  List<ScanRecord> _items = const [];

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
      final items = await _api.ticketScans(widget.ticket.id);
      if (!mounted) return;
      setState(() {
        _items = items;
        _loading = false;
      });
    } on TicketApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    }
  }

  static const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

  String _when(String iso) {
    final d = DateTime.tryParse(iso.contains('T') ? iso : '${iso.replaceFirst(' ', 'T')}Z')?.toLocal();
    if (d == null) return iso;
    final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final m = d.minute.toString().padLeft(2, '0');
    return '${d.day} ${_months[d.month - 1]} ${d.year}, $h:$m ${d.hour < 12 ? 'AM' : 'PM'}';
  }

  (String, IconData, Color) _look(String result) {
    switch (result) {
      case 'valid':
        return ('Checked: valid', Icons.check_circle_rounded, AppColors.green);
      case 'expired':
        return ('Checked: expired', Icons.schedule_rounded, AppColors.gold);
      case 'revoked':
        return ('Checked: cancelled ticket', Icons.block_rounded, AppColors.red);
      default:
        return ('Checked: not valid', Icons.error_rounded, AppColors.red);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.ticket;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: Text('Scan history', style: GoogleFonts.inter(fontWeight: FontWeight.w700)),
        backgroundColor: Colors.white,
        foregroundColor: AppColors.deepViolet,
        elevation: 0,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AppColors.deepViolet))
          : _error != null
              ? Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(_error!, textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  ElevatedButton(onPressed: _load, child: const Text('Retry')),
                ]))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(padding: const EdgeInsets.all(16), children: [
                    Text('${t.fromStation} → ${t.toStation}',
                        style: GoogleFonts.inter(
                            fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.deepViolet)),
                    const SizedBox(height: 4),
                    Text(
                        'Every time an inspector checks this ticket it is listed here. '
                        'If you see a check you do not remember, contact the E-Season office.',
                        style: GoogleFonts.inter(fontSize: 12, color: AppColors.muted)),
                    const SizedBox(height: 14),
                    if (_items.isEmpty)
                      Container(
                        padding: const EdgeInsets.all(24),
                        decoration: BoxDecoration(
                            color: Colors.white, borderRadius: BorderRadius.circular(16), boxShadow: softShadow),
                        child: Column(children: [
                          const Icon(Icons.qr_code_scanner_rounded, size: 34, color: AppColors.midViolet),
                          const SizedBox(height: 10),
                          Text('No checks yet',
                              style: GoogleFonts.inter(fontWeight: FontWeight.w700, color: AppColors.deepViolet)),
                          const SizedBox(height: 4),
                          Text('When an inspector scans your QR code, it will show here.',
                              textAlign: TextAlign.center,
                              style: GoogleFonts.inter(fontSize: 12, color: AppColors.muted)),
                        ]),
                      ),
                    for (final s in _items)
                      Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                            color: Colors.white, borderRadius: BorderRadius.circular(14), boxShadow: softShadow),
                        child: Row(children: [
                          Icon(_look(s.result).$2, color: _look(s.result).$3, size: 26),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(_look(s.result).$1,
                                  style: GoogleFonts.inter(
                                      fontWeight: FontWeight.w700, color: AppColors.deepViolet)),
                              const SizedBox(height: 2),
                              Text(_when(s.scannedAt),
                                  style: GoogleFonts.inter(fontSize: 12, color: AppColors.muted)),
                            ]),
                          ),
                          if (s.station != null)
                            Text(s.station!,
                                style: GoogleFonts.inter(
                                    fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.midViolet)),
                        ]),
                      ),
                  ]),
                ),
    );
  }
}
