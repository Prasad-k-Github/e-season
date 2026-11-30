import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:e_season/services/ticket_api.dart';
import 'package:e_season/utils/app_theme.dart';

/// The passenger's profile picture in a gold ring. Shows the first letter of the
/// name while the photo loads, or when there is no photo or it cannot be loaded.
class ProfileAvatar extends StatefulWidget {
  final String initial;
  final bool hasPhoto;
  final double radius;

  /// Replaced in tests so no server is needed.
  final TicketApi? api;
  const ProfileAvatar({
    super.key,
    required this.initial,
    required this.hasPhoto,
    this.radius = 22,
    this.api,
  });

  /// Bumped when the passenger sets a new photo, so every avatar loads it again.
  static final ValueNotifier<int> photoVersion = ValueNotifier<int>(0);

  @override
  State<ProfileAvatar> createState() => _ProfileAvatarState();
}

class _ProfileAvatarState extends State<ProfileAvatar> {
  Uint8List? _bytes;

  @override
  void initState() {
    super.initState();
    if (widget.hasPhoto) _load();
    ProfileAvatar.photoVersion.addListener(_load);
  }

  @override
  void dispose() {
    ProfileAvatar.photoVersion.removeListener(_load);
    _retry?.cancel();
    super.dispose();
  }

  bool _loading = false;

  @override
  void didUpdateWidget(ProfileAvatar old) {
    super.didUpdateWidget(old);
    // the profile often arrives after the avatar was first drawn
    if (widget.hasPhoto && (!old.hasPhoto || _bytes == null)) _load();
    if (!widget.hasPhoto && _bytes != null) setState(() => _bytes = null);
  }

  Timer? _retry;

  Future<void> _load({bool retry = true}) async {
    if (_loading || !widget.hasPhoto) return;
    _loading = true;
    try {
      final b = await (widget.api ?? TicketApi.fromEnv()).profilePhoto();
      if (!mounted) return;
      if (b != null) {
        setState(() => _bytes = b);
      } else if (retry) {
        // one retry: the first request can fail while the connection is still waking up
        _retry?.cancel();
        _retry = Timer(const Duration(seconds: 2), () => _load(retry: false));
      }
    } catch (_) {
      // keep the letter
    } finally {
      _loading = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.radius;
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: const BoxDecoration(shape: BoxShape.circle, color: AppColors.gold),
      child: CircleAvatar(
        radius: r,
        backgroundColor: AppColors.midViolet,
        backgroundImage: _bytes == null ? null : MemoryImage(_bytes!),
        child: _bytes == null
            ? Text(widget.initial,
                style: GoogleFonts.inter(
                    fontSize: r * 0.75, fontWeight: FontWeight.w800, color: Colors.white))
            : null,
      ),
    );
  }
}
