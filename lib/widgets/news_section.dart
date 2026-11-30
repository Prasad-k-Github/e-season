import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:e_season/services/ticket_api.dart';
import 'package:e_season/utils/app_theme.dart';

typedef LinkOpener = Future<bool> Function(Uri uri);

Future<bool> _openInBrowser(Uri uri) => launchUrl(uri, mode: LaunchMode.externalApplication);

/// "2 h ago", "3 days ago", or the date for anything older than a week.
String timeAgo(DateTime when, DateTime now) {
  final d = now.difference(when);
  if (d.inMinutes < 1) return 'Just now';
  if (d.inMinutes < 60) return '${d.inMinutes} min ago';
  if (d.inHours < 24) return '${d.inHours} h ago';
  if (d.inDays < 7) return '${d.inDays} day${d.inDays == 1 ? '' : 's'} ago';
  return '${when.year}-${when.month.toString().padLeft(2, '0')}-${when.day.toString().padLeft(2, '0')}';
}

/// Latest train news on the home screen. Headlines open in the phone's browser; the
/// app only shows the title, the source and the time. If nothing loads it says so quietly.
class NewsSection extends StatefulWidget {
  /// Replaced in tests.
  final TicketApi? api;
  final LinkOpener opener;
  final String title;
  const NewsSection({super.key, this.api, this.opener = _openInBrowser, this.title = 'Train news'});

  @override
  State<NewsSection> createState() => _NewsSectionState();
}

class _NewsSectionState extends State<NewsSection> {
  List<NewsItem>? _items;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _failed = false);
    try {
      final list = await (widget.api ?? TicketApi.fromEnv()).news();
      if (mounted) setState(() => _items = list);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _open(NewsItem n) async {
    final messenger = ScaffoldMessenger.of(context);
    var ok = false;
    try {
      ok = await widget.opener(Uri.parse(n.link));
    } catch (_) {}
    if (!ok) messenger.showSnackBar(const SnackBar(content: Text('Could not open the article.')));
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Container(
            width: 4,
            height: 16,
            decoration: BoxDecoration(
                color: AppColors.gold, borderRadius: BorderRadius.circular(2))),
        const SizedBox(width: 8),
        Text(widget.title,
            style: GoogleFonts.inter(
                fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.deepViolet)),
        const Spacer(),
        if (_failed || (items != null && items.isEmpty))
          IconButton(
              tooltip: 'Refresh news',
              visualDensity: VisualDensity.compact,
              onPressed: _load,
              icon: const Icon(Icons.refresh_rounded, size: 20, color: AppColors.muted)),
      ]),
      const SizedBox(height: 8),
      if (items == null && !_failed)
        const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator(color: AppColors.gold)))
      else if (_failed)
        _note('Could not load the news. Check your connection.')
      else if (items!.isEmpty)
        _note('No train news right now.')
      else
        for (final n in items.take(6))
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                boxShadow: softShadow),
            child: Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(14),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => _open(n),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(children: [
                    _Thumb(url: n.image),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(n.title,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.inter(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                height: 1.3,
                                color: AppColors.deepViolet)),
                        const SizedBox(height: 6),
                        Text(
                            [
                              if (n.source != null) n.source!,
                              if (n.publishedAt != null) timeAgo(n.publishedAt!, DateTime.now()),
                            ].join(' · '),
                            style: GoogleFonts.inter(fontSize: 11, color: AppColors.muted)),
                      ]),
                    ),
                  ]),
                ),
              ),
            ),
          ),
      if (items != null && items.isNotEmpty)
        Text('Headlines come from public news sites and open in your browser.',
            style: GoogleFonts.inter(fontSize: 11, color: AppColors.muted)),
    ]);
  }

  Widget _note(String text) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Text(text, style: GoogleFonts.inter(fontSize: 13, color: AppColors.muted)));
}

/// The article's picture, or a violet tile with a train when there is none (or it cannot load).
class _Thumb extends StatelessWidget {
  final String? url;
  const _Thumb({this.url});

  Widget get _placeholder => Container(
        decoration: const BoxDecoration(gradient: AppColors.heroGradient),
        child: const Center(child: Icon(Icons.train_rounded, color: AppColors.lightGold, size: 30)),
      );

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(
          width: 84,
          height: 84,
          child: url == null
              ? _placeholder
              : Image.network(
                  url!,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => _placeholder,
                  loadingBuilder: (_, child, p) => p == null ? child : _placeholder,
                ),
        ),
      );
}
