import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';

const _navy = Color(0xFF0A2558);
const _muted = Color(0xFF8A94A6);
const _gold = Color(0xFFE8A020);

/// A place to look up train times. The app only opens these pages in the
/// phone's browser; it does not copy their data.
class TimetableSource {
  final String name;
  final String note;
  final String url;
  const TimetableSource(this.name, this.note, this.url);
}

const timetableSources = <TimetableSource>[
  TimetableSource('SLR train schedule',
      'Search by From, To and date.', 'https://slr.malindaprasad.com/'),
  TimetableSource('Dumriya',
      'Another train time table site.', 'https://dumriya.com/'),
  TimetableSource('Sri Lanka Railways (official)',
      'The department\'s own online schedule service.',
      'https://eservices.railway.gov.lk/'),
];

typedef UrlOpener = Future<bool> Function(Uri uri);

Future<bool> _openExternal(Uri uri) =>
    launchUrl(uri, mode: LaunchMode.externalApplication);

class TimetableScreen extends StatelessWidget {
  /// Replaced in tests so no browser is needed.
  final UrlOpener opener;

  /// True when shown inside the dashboard's Schedule tab (no app bar of its own).
  final bool embedded;
  const TimetableScreen({super.key, this.opener = _openExternal, this.embedded = false});

  Future<void> _open(BuildContext context, TimetableSource s) async {
    final messenger = ScaffoldMessenger.of(context);
    var ok = false;
    try {
      ok = await opener(Uri.parse(s.url));
    } catch (_) {
      ok = false;
    }
    if (!ok) {
      messenger.showSnackBar(
          const SnackBar(content: Text('Could not open the page. Check your connection.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
            'These sites show train times. They open in your browser and are run by other people, so times may change. Check the station notice board for the latest.',
            style: GoogleFonts.inter(fontSize: 13, color: _muted, height: 1.4)),
        const SizedBox(height: 14),
        for (final s in timetableSources)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            child: Material(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                leading: const Icon(Icons.train_rounded, color: _gold),
                title: Text(s.name,
                    style: GoogleFonts.inter(fontWeight: FontWeight.w600, color: _navy)),
                subtitle: Text(s.note, style: GoogleFonts.inter(fontSize: 12)),
                trailing: const Icon(Icons.open_in_new_rounded, size: 18),
                onTap: () => _open(context, s),
              ),
            ),
          ),
      ],
    );
    if (embedded) return list;
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FA),
      appBar: AppBar(
        title: Text('Train time table', style: GoogleFonts.inter(fontWeight: FontWeight.w700)),
        backgroundColor: Colors.white,
        foregroundColor: _navy,
        elevation: 0,
      ),
      body: list,
    );
  }
}
