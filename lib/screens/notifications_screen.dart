import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:e_season/services/ticket_api.dart';

const _navy = Color(0xFF0A2558);
const _muted = Color(0xFF8A94A6);
const _gold = Color(0xFFE8A020);

/// Messages from E-Season about the passenger's own requests: identity
/// decisions, rejected applications, cancelled tickets. Opening the screen
/// marks them as read.
class NotificationsScreen extends StatefulWidget {
  final TicketApi? api;
  const NotificationsScreen({super.key, this.api});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  late final TicketApi _api = widget.api ?? TicketApi.fromEnv();
  bool _loading = true;
  String? _error;
  List<AppNotification> _items = const [];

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
      final items = await _api.notifications();
      if (!mounted) return;
      setState(() {
        _items = items;
        _loading = false;
      });
      if (items.any((n) => !n.read)) {
        try {
          await _api.markNotificationsRead();
        } on TicketApiException {
          // they stay unread; shown as new next time
        }
      }
    } on TicketApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    }
  }

  String _day(String iso) => iso.length >= 10 ? iso.substring(0, 10) : iso;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FA),
      appBar: AppBar(
        title: Text('Notifications', style: GoogleFonts.inter(fontWeight: FontWeight.w700)),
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
                      child: Text('Nothing new yet.',
                          style: GoogleFonts.inter(color: _muted)))
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: _items.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (_, i) {
                          final n = _items[i];
                          return Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              border: n.read ? null : Border.all(color: _gold, width: 1.5),
                            ),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(n.title,
                                  style: GoogleFonts.inter(fontWeight: FontWeight.w700, color: _navy)),
                              const SizedBox(height: 4),
                              Text(n.body, style: GoogleFonts.inter(fontSize: 13)),
                              const SizedBox(height: 6),
                              Text(_day(n.createdAt),
                                  style: GoogleFonts.inter(fontSize: 11, color: _muted)),
                            ]),
                          );
                        },
                      ),
                    ),
    );
  }
}
