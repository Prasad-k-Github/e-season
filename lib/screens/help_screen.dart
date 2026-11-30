import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

const _navy = Color(0xFF0A2558);
const _muted = Color(0xFF8A94A6);

const helpTopics = <(String, String)>[
  ('My account is waiting for verification',
      'An administrator checks your NIC and photo. Government employees are checked by their own institution first. You get a notification here and an e-mail when it is decided.'),
  ('How do I get a season ticket?',
      'Open My Pass, choose Apply, pick your route, class and season type, then pay. The ticket appears as a QR code straight away.'),
  ('The inspector cannot scan my ticket',
      'Turn the screen brightness up and hold the phone steady. The ticket works without internet. If it still fails, check that the ticket is not expired or cancelled under My Pass.'),
  ('My payment was declined',
      'Nothing is charged for a declined payment. Open My Pass, then Payments and receipts, to see the attempt, and press Pay now to try again.'),
  ('How do I renew my ticket?',
      'In the last 7 days of a ticket a Renew button appears on My Pass. It fills in the same route and starts the new ticket the day after the old one ends.'),
  ('I changed my job or institution',
      'Government employees can send the change from Profile, Employment details. Your new institution confirms it before it takes effect.'),
  ('I forgot my password',
      'On the sign-in screen choose Forgot password and follow the e-mailed code. If your account has no e-mail address, ask the E-Season office to set a temporary password.'),
  ('My account was switched off',
      'An administrator can switch an account off, for example when documents could not be confirmed. The sign-in message gives the reason. Contact the E-Season office to have it checked.'),
];

/// Short answers to the questions passengers ask most.
class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FA),
      appBar: AppBar(
        title: Text('Help', style: GoogleFonts.inter(fontWeight: FontWeight.w700)),
        backgroundColor: Colors.white,
        foregroundColor: _navy,
        elevation: 0,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          for (final t in helpTopics)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              child: Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                clipBehavior: Clip.antiAlias,
                child: Theme(
                data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  title: Text(t.$1,
                      style: GoogleFonts.inter(fontWeight: FontWeight.w600, color: _navy)),
                  childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                  expandedCrossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t.$2, style: GoogleFonts.inter(fontSize: 13, color: _muted, height: 1.4)),
                  ],
                ),
              ),
              ),
            ),
        ],
      ),
    );
  }
}
