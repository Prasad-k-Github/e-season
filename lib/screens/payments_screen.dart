import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:e_season/services/ticket_api.dart';

const _navy = Color(0xFF1A0533);
const _muted = Color(0xFF8A94A6);
const _green = Color(0xFF1DA462);
const _red = Color(0xFFD64545);
const _gold = Color(0xFFE8A020);

/// The passenger's payments: what was paid for which ticket, with a receipt
/// number, and which attempts were declined or refunded.
class PaymentsScreen extends StatefulWidget {
  final TicketApi? api;
  const PaymentsScreen({super.key, this.api});

  @override
  State<PaymentsScreen> createState() => _PaymentsScreenState();
}

class _PaymentsScreenState extends State<PaymentsScreen> {
  late final TicketApi _api = widget.api ?? TicketApi.fromEnv();
  bool _loading = true;
  String? _error;
  List<PaymentRecord> _items = const [];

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
      final items = await _api.payments();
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

  Color _color(String status) {
    switch (status) {
      case 'success':
        return _green;
      case 'failed':
        return _red;
      case 'refunded':
        return _gold;
      default:
        return _muted;
    }
  }

  String _day(String iso) => iso.length >= 10 ? iso.substring(0, 10) : iso;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F3F9),
      appBar: AppBar(
        title: Text('Payments', style: GoogleFonts.inter(fontWeight: FontWeight.w700)),
        backgroundColor: Colors.white,
        foregroundColor: _navy,
        elevation: 0,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: _navy))
          : _error != null
              ? Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(_error!, textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  ElevatedButton(onPressed: _load, child: const Text('Retry')),
                ]))
              : _items.isEmpty
                  ? Center(
                      child: Text('No payments yet.',
                          style: GoogleFonts.inter(color: _muted)))
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: _items.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (_, i) => _tile(_items[i]),
                      ),
                    ),
    );
  }

  Widget _tile(PaymentRecord p) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
            color: Colors.white, borderRadius: BorderRadius.circular(12)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
                child: Text('${p.fromStation} → ${p.toStation}',
                    style: GoogleFonts.inter(fontWeight: FontWeight.w700))),
            Text('LKR ${p.amountLkr}',
                style: GoogleFonts.inter(fontWeight: FontWeight.w700, color: _navy)),
          ]),
          const SizedBox(height: 2),
          Text('${p.ticketClass} class, ${p.period}',
              style: GoogleFonts.inter(fontSize: 12, color: _muted)),
          const SizedBox(height: 6),
          Text(p.statusLabel,
              style: GoogleFonts.inter(
                  fontWeight: FontWeight.w600, color: _color(p.status))),
          Text(_day(p.paidAt ?? p.createdAt),
              style: GoogleFonts.inter(fontSize: 12, color: _muted)),
          if (p.receiptNo != null && p.status != 'failed')
            SelectableText('Receipt ${p.receiptNo}',
                style: GoogleFonts.inter(fontSize: 12, color: _muted)),
        ]),
      );
}
