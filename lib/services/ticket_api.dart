// lib/services/ticket_api.dart
//
// Client for the season-ticket endpoints of the e_season backend:
//   GET  /api/stations                       -> [{ id, name, line }]
//   POST /api/fares/quote                    -> { fareLkr, durationMonths }
//   POST /api/applications                   -> application
//   GET  /api/applications                   -> [application]
//   POST /api/applications/:id/cancel        -> { status }
//   POST /api/applications/:id/pay           -> { paid, ticket? , message? }  (sandbox, no card data)
//   GET  /api/tickets                        -> [ticket with qrToken]
//
// Needs the passenger's Bearer token. Nothing is logged.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart' show MediaType;

import 'package:e_season/services/api_support.dart';
import 'package:e_season/services/session_store.dart';
import 'package:e_season/utils/app_strings.dart';

class TicketApiException implements Exception {
  final String message;
  final String? code;
  final bool unauthorized;
  const TicketApiException(this.message, {this.code, this.unauthorized = false});
  @override
  String toString() => message;
}

class Station {
  final String id;
  final String name;
  const Station(this.id, this.name);
}

class TrainTime {
  final String trainNo;
  final String? name, type;
  final String departs, arrives;
  final int durationMinutes;
  final bool isSample;
  const TrainTime({
    required this.trainNo,
    this.name,
    this.type,
    required this.departs,
    required this.arrives,
    required this.durationMinutes,
    this.isSample = false,
  });
}

class NewsItem {
  final String title, link;
  final String? source, image;
  final DateTime? publishedAt;
  const NewsItem(this.title, this.link, {this.source, this.image, this.publishedAt});
}

/// One time an inspector checked the passenger's ticket.
class ScanRecord {
  final String id;
  final String result; // valid | expired | revoked | invalid
  final String scannedAt;
  final String? station;
  const ScanRecord(this.id, this.result, this.scannedAt, {this.station});
}

class Announcement {
  final String id, title, body;
  final bool pinned;
  const Announcement(this.id, this.title, this.body, {this.pinned = false});
}

class DetailsChangeRequest {
  /// Signed by the server; sent back together with the e-mailed code.
  final String token;

  /// The passenger's e-mail address with the middle hidden, for "code sent to …".
  final String sentTo;
  const DetailsChangeRequest(this.token, this.sentTo);
}

class TimetableResult {
  final String date;
  final List<TrainTime> items;
  final bool isSample;
  const TimetableResult(this.date, this.items, this.isSample);
}

class FareQuote {
  final int fareLkr;
  const FareQuote(this.fareLkr);
}

class SeasonApplicationInfo {
  final String id;
  final String fromStation;
  final String toStation;
  final String ticketClass;
  final String period;
  final String startDate;
  final String endDate;
  final int fareLkr;
  final String status;
  final String? rejectionReason;

  const SeasonApplicationInfo({
    required this.id,
    required this.fromStation,
    required this.toStation,
    required this.ticketClass,
    required this.period,
    required this.startDate,
    required this.endDate,
    required this.fareLkr,
    required this.status,
    this.rejectionReason,
  });

  factory SeasonApplicationInfo.fromJson(Map<String, dynamic> j) =>
      SeasonApplicationInfo(
        id: '${j['id']}',
        fromStation: '${j['fromStation'] ?? ''}',
        toStation: '${j['toStation'] ?? ''}',
        ticketClass: '${j['ticketClass'] ?? ''}',
        period: '${j['period'] ?? ''}',
        startDate: '${j['startDate'] ?? ''}',
        endDate: '${j['endDate'] ?? ''}',
        fareLkr: (j['fareLkr'] as num?)?.toInt() ?? 0,
        status: '${j['status'] ?? ''}',
        rejectionReason: j['rejectionReason'] as String?,
      );

  bool get awaitingPayment => status == 'approved_awaiting_payment';
  bool get awaitingOfficer => status == 'pending_institution_approval';
  bool get cancellable =>
      status == 'draft' || awaitingOfficer || awaitingPayment;

  String get statusLabel {
    switch (status) {
      case 'pending_institution_approval':
        return 'Waiting for your institution';
      case 'approved_awaiting_payment':
        return 'Approved, payment due';
      case 'paid':
        return 'Paid';
      case 'rejected':
        return 'Rejected';
      case 'cancelled':
        return 'Cancelled';
      default:
        return status;
    }
  }
}

class SeasonTicket {
  final String id;
  final String fromStation;
  final String toStation;
  final String ticketClass;
  final String validFrom;
  final String validTo;
  final String status; // active | expired | revoked ...
  final String qrToken;
  final String fromStationId;
  final String toStationId;
  final String period;
  final String? revokedReason;

  const SeasonTicket({
    required this.id,
    this.fromStationId = '',
    this.toStationId = '',
    this.period = '',
    this.revokedReason,
    required this.fromStation,
    required this.toStation,
    required this.ticketClass,
    required this.validFrom,
    required this.validTo,
    required this.status,
    required this.qrToken,
  });

  factory SeasonTicket.fromJson(Map<String, dynamic> j) => SeasonTicket(
        id: '${j['id']}',
        fromStation: '${j['fromStation'] ?? ''}',
        toStation: '${j['toStation'] ?? ''}',
        ticketClass: '${j['ticketClass'] ?? ''}',
        validFrom: '${j['validFrom'] ?? ''}',
        validTo: '${j['validTo'] ?? ''}',
        status: '${j['status'] ?? ''}',
        qrToken: '${j['qrToken'] ?? ''}',
        fromStationId: '${j['fromStationId'] ?? ''}',
        toStationId: '${j['toStationId'] ?? ''}',
        period: '${j['period'] ?? ''}',
        revokedReason: j['revokedReason'] as String?,
      );

  bool get isActive => status == 'active';

  DateTime? get validToDate => DateTime.tryParse(validTo.length >= 10 ? validTo.substring(0, 10) : validTo);

  /// Whole days left including today; negative once it has ended.
  int? daysLeft([DateTime? now]) {
    final end = validToDate;
    if (end == null) return null;
    final n = now ?? DateTime.now();
    return end.difference(DateTime(n.year, n.month, n.day)).inDays + 1;
  }

  /// Offer renewal from a week before the end, and after it ended.
  bool canRenew([DateTime? now]) {
    if (status == 'revoked' || fromStationId.isEmpty) return false;
    final d = daysLeft(now);
    return d != null && d <= 7;
  }

  /// A renewal starts the day after this ticket ends, or today if that has passed.
  DateTime renewalStart([DateTime? now]) {
    final n = now ?? DateTime.now();
    final today = DateTime(n.year, n.month, n.day);
    final end = validToDate;
    if (end == null) return today;
    final next = end.add(const Duration(days: 1));
    return next.isAfter(today) ? next : today;
  }
}

/// One payment, with the number to quote as a receipt.
class PaymentRecord {
  final String id;
  final int amountLkr;
  final String status; // success | failed | refunded | pending
  final String? receiptNo;
  final String? paidAt;
  final String createdAt;
  final String fromStation;
  final String toStation;
  final String ticketClass;
  final String period;

  const PaymentRecord({
    required this.id,
    required this.amountLkr,
    required this.status,
    required this.createdAt,
    required this.fromStation,
    required this.toStation,
    required this.ticketClass,
    required this.period,
    this.receiptNo,
    this.paidAt,
  });

  factory PaymentRecord.fromJson(Map<String, dynamic> j) => PaymentRecord(
        id: '${j['id']}',
        amountLkr: (j['amountLkr'] as num?)?.toInt() ?? 0,
        status: '${j['status'] ?? ''}',
        receiptNo: j['receiptNo'] as String?,
        paidAt: j['paidAt'] as String?,
        createdAt: '${j['createdAt'] ?? ''}',
        fromStation: '${j['fromStation'] ?? ''}',
        toStation: '${j['toStation'] ?? ''}',
        ticketClass: '${j['ticketClass'] ?? ''}',
        period: '${j['period'] ?? ''}',
      );

  String get statusLabel {
    switch (status) {
      case 'success':
        return 'Paid';
      case 'refunded':
        return 'Refunded';
      case 'failed':
        return 'Declined';
      default:
        return 'Pending';
    }
  }
}

class AppNotification {
  final String id;
  final String title;
  final String body;
  final bool read;
  final String createdAt;
  const AppNotification(this.id, this.title, this.body, this.read, this.createdAt);

  factory AppNotification.fromJson(Map<String, dynamic> j) => AppNotification(
        '${j['id']}',
        '${j['title'] ?? ''}',
        '${j['body'] ?? ''}',
        j['read'] == true,
        '${j['createdAt'] ?? ''}',
      );
}

class InstitutionInfo {
  final String id;
  final String name;
  const InstitutionInfo(this.id, this.name);
}

/// A request to change employment details or to move to another institution.
class EmploymentChange {
  final String id;
  final String kind; // details | transfer | rejoin
  final String status; // pending | approved | rejected | cancelled
  final String? fromInstitution;
  final String? toInstitution;
  final String? newDesignation;
  final String? newEmployeeNo;
  final String? reason;

  const EmploymentChange({
    required this.id,
    required this.kind,
    required this.status,
    this.fromInstitution,
    this.toInstitution,
    this.newDesignation,
    this.newEmployeeNo,
    this.reason,
  });

  factory EmploymentChange.fromJson(Map<String, dynamic> j) => EmploymentChange(
        id: '${j['id']}',
        kind: '${j['kind'] ?? 'details'}',
        status: '${j['status'] ?? ''}',
        fromInstitution: j['fromInstitution'] as String?,
        toInstitution: j['toInstitution'] as String?,
        newDesignation: j['newDesignation'] as String?,
        newEmployeeNo: j['newEmployeeNo'] as String?,
        reason: j['reason'] as String?,
      );

  String get kindLabel {
    switch (kind) {
      case 'transfer':
        return 'Move to ${toInstitution ?? 'another institution'}';
      case 'rejoin':
        return 'Rejoin ${toInstitution ?? 'your institution'}';
      default:
        return 'Updated job details';
    }
  }
}

/// `GET /api/me/employment`: government passengers only.
class EmploymentInfo {
  final String institutionId;
  final String institution;
  final String? employeeNo;
  final String? designation;
  final String employmentStatus; // active | removed
  final String? removedReason;
  final EmploymentChange? pendingChange;
  final EmploymentChange? lastDecision;

  const EmploymentInfo({
    required this.institutionId,
    required this.institution,
    required this.employmentStatus,
    this.employeeNo,
    this.designation,
    this.removedReason,
    this.pendingChange,
    this.lastDecision,
  });

  bool get isRemoved => employmentStatus == 'removed';

  factory EmploymentInfo.fromJson(Map<String, dynamic> j) {
    EmploymentChange? change(Object? v) =>
        v is Map<String, dynamic> ? EmploymentChange.fromJson(v) : null;
    return EmploymentInfo(
      institutionId: '${j['institutionId'] ?? ''}',
      institution: '${j['institution'] ?? ''}',
      employeeNo: j['employeeNo'] as String?,
      designation: j['designation'] as String?,
      employmentStatus: '${j['employmentStatus'] ?? 'active'}',
      removedReason: j['removedReason'] as String?,
      pendingChange: change(j['pendingChange']),
      lastDecision: change(j['lastDecision']),
    );
  }
}

class PayOutcome {
  final bool paid;
  final String? message;
  const PayOutcome(this.paid, this.message);
}

class TicketApi {
  static const _timeout = Duration(seconds: 15);

  final String baseUrl;
  final SessionStore _session;
  final http.Client _client;

  TicketApi({required this.baseUrl, SessionStore? session, http.Client? client})
      : _session = session ?? SecureSessionStore(),
        _client = client ?? http.Client();

  factory TicketApi.fromEnv({SessionStore? session}) =>
      TicketApi(baseUrl: apiBaseUrlFromEnv(), session: session);

  Future<Object?> _call(String method, String path, {Object? body}) async {
    final token = await _session.readToken();
    if (token == null) {
      throw const TicketApiException('Please sign in again.',
          unauthorized: true);
    }
    final headers = {
      'Accept': 'application/json',
      'Authorization': 'Bearer $token',
      if (body != null) 'Content-Type': 'application/json',
    };
    final uri = Uri.parse('$baseUrl/api$path');
    try {
      final http.Response r;
      if (method == 'POST' || method == 'PATCH') {
        final send = method == 'POST' ? _client.post : _client.patch;
        r = await send(uri, headers: headers, body: jsonEncode(body ?? {}))
            .timeout(_timeout);
      } else {
        r = await _client.get(uri, headers: headers).timeout(_timeout);
      }
      final json = decodeJson(r.body);
      // 402 is the sandbox "payment declined" answer, which the caller handles.
      if (r.statusCode >= 200 && r.statusCode < 300 || r.statusCode == 402) {
        return json;
      }
      final err = readApiError(json);
      throw TicketApiException(err.message,
          code: err.code,
          unauthorized: r.statusCode == 401 || err.code == 'account_disabled');
    } on SocketException {
      throw TicketApiException('${AppStrings.serverUnreachable} ($baseUrl)');
    } on TimeoutException {
      throw TicketApiException('${AppStrings.serverUnreachable} ($baseUrl)');
    } on http.ClientException {
      throw TicketApiException('${AppStrings.serverUnreachable} ($baseUrl)');
    }
  }

  List<Map<String, dynamic>> _list(Object? json) => json is List
      ? [for (final e in json) if (e is Map<String, dynamic>) e]
      : const [];

  Future<List<Station>> stations() async {
    final json = await _call('GET', '/stations');
    return [
      for (final s in _list(json)) Station('${s['id']}', '${s['name']}'),
    ];
  }

  Future<TimetableResult> timetable({
    required String fromId,
    required String toId,
    required String date,
    String? after,
  }) async {
    final q = 'from=${Uri.encodeQueryComponent(fromId)}&to=${Uri.encodeQueryComponent(toId)}'
        '&date=$date${after == null ? '' : '&after=$after'}';
    final json = await _call('GET', '/timetable?$q');
    final m = json is Map<String, dynamic> ? json : <String, dynamic>{};
    return TimetableResult(
      '${m['date'] ?? date}',
      [
        for (final t in _list(m['items']))
          TrainTime(
            trainNo: '${t['trainNo']}',
            name: t['name'] as String?,
            type: t['type'] as String?,
            departs: '${t['departs']}',
            arrives: '${t['arrives']}',
            durationMinutes: (t['durationMinutes'] as num?)?.toInt() ?? 0,
            isSample: t['source'] == 'sample',
          ),
      ],
      m['isSample'] == true,
    );
  }

  Future<FareQuote> quote({
    required String fromId,
    required String toId,
    required String ticketClass,
    required String period,
  }) async {
    final json = await _call('POST', '/fares/quote', body: {
      'fromStationId': fromId,
      'toStationId': toId,
      'ticketClass': ticketClass,
      'period': period,
    });
    final map = json is Map<String, dynamic> ? json : const <String, dynamic>{};
    return FareQuote((map['fareLkr'] as num?)?.toInt() ?? 0);
  }

  Future<SeasonApplicationInfo> apply({
    required String fromId,
    required String toId,
    required String ticketClass,
    required String period,
    required String startDate,
  }) async {
    final json = await _call('POST', '/applications', body: {
      'fromStationId': fromId,
      'toStationId': toId,
      'ticketClass': ticketClass,
      'period': period,
      'startDate': startDate,
    });
    if (json is! Map<String, dynamic>) {
      throw const TicketApiException(AppStrings.applyFailed);
    }
    return SeasonApplicationInfo.fromJson(json);
  }

  Future<List<SeasonApplicationInfo>> applications() async {
    final json = await _call('GET', '/applications');
    return [for (final a in _list(json)) SeasonApplicationInfo.fromJson(a)];
  }

  Future<void> cancel(String applicationId) async {
    await _call('POST', '/applications/$applicationId/cancel');
  }

  /// Sandbox payment. Pass `simulateFailure: true` to demo a declined payment
  /// (the server ignores it in production).
  Future<PayOutcome> pay(String applicationId,
      {bool simulateFailure = false}) async {
    final json = await _call('POST', '/applications/$applicationId/pay',
        body: simulateFailure ? {'simulate': 'fail'} : <String, dynamic>{});
    final map = json is Map<String, dynamic> ? json : const <String, dynamic>{};
    return PayOutcome(map['paid'] == true, map['message'] as String?);
  }

  /// The passenger's own profile photo, or null when there is none or it cannot be loaded.
  Future<Uint8List?> profilePhoto() async {
    final token = await _session.readToken();
    if (token == null) return null;
    try {
      final r = await _client.get(Uri.parse('$baseUrl/api/me/photo'),
          headers: {'Authorization': 'Bearer $token'}).timeout(_timeout);
      return r.statusCode == 200 && r.bodyBytes.isNotEmpty ? r.bodyBytes : null;
    } catch (_) {
      return null;
    }
  }

  /// Notices written by the admins that are running today, pinned first.
  Future<List<Announcement>> announcements() async {
    final json = await _call('GET', '/announcements');
    final items = json is Map<String, dynamic> ? json['items'] : null;
    return [
      for (final a in _list(items))
        Announcement('${a['id']}', '${a['title']}', '${a['body']}', pinned: a['pinned'] == true),
    ];
  }

  /// Latest train headlines (the server keeps them for 30 minutes). Empty when none are available.
  Future<List<NewsItem>> news() async {
    final json = await _call('GET', '/news');
    final items = json is Map<String, dynamic> ? json['items'] : null;
    return [
      for (final n in _list(items))
        if ('${n['link']}'.startsWith('http'))
          NewsItem('${n['title']}', '${n['link']}',
              source: n['source'] as String?,
              image: '${n['image']}'.startsWith('http') ? n['image'] as String : null,
              publishedAt: DateTime.tryParse('${n['publishedAt']}')),
    ];
  }

  /// Sends a new profile photo. It replaces the old one only after an admin approves it.
  Future<void> requestPhotoChange(String path) async {
    final token = await _session.readToken();
    if (token == null) {
      throw const TicketApiException('Please sign in again.', unauthorized: true);
    }
    try {
      final isPng = path.toLowerCase().endsWith('.png');
      final request = http.MultipartRequest('POST', Uri.parse('$baseUrl/api/me/photo'))
        ..headers['Authorization'] = 'Bearer $token'
        ..headers['Accept'] = 'application/json'
        ..files.add(await http.MultipartFile.fromPath('photo', path,
            contentType: MediaType('image', isPng ? 'png' : 'jpeg')));
      final streamed = await _client.send(request).timeout(const Duration(seconds: 60));
      final r = await http.Response.fromStream(streamed);
      if (r.statusCode >= 200 && r.statusCode < 300) return;
      final err = readApiError(decodeJson(r.body));
      throw TicketApiException(err.message,
          code: err.code,
          unauthorized: r.statusCode == 401 || err.code == 'account_disabled');
    } on SocketException {
      throw TicketApiException('${AppStrings.serverUnreachable} ($baseUrl)');
    } on TimeoutException {
      throw TicketApiException('${AppStrings.serverUnreachable} ($baseUrl)');
    } on http.ClientException {
      throw TicketApiException('${AppStrings.serverUnreachable} ($baseUrl)');
    }
  }

  /// E-mails a 6-digit code to the new address.
  Future<void> requestEmailChange(String email) async {
    await _call('POST', '/me/email/request', body: {'email': email.trim()});
  }

  /// Changes the e-mail address once the code from [requestEmailChange] is right.
  Future<void> confirmEmailChange(String email, String code) async {
    await _call('POST', '/me/email/confirm', body: {'email': email.trim(), 'code': code.trim()});
  }

  /// Asks to change the name, mobile number or address. A code is e-mailed to the passenger's own
  /// address; nothing changes until [confirmDetailsChange] gets that code.
  Future<DetailsChangeRequest> requestDetailsChange(
      {String? fullName, String? phone, String? address}) async {
    final json = await _call('POST', '/me/details/request', body: {
      if (fullName != null) 'fullName': fullName.trim(),
      if (phone != null) 'phone': phone.trim(),
      if (address != null) 'address': address.trim(),
    });
    final m = json is Map<String, dynamic> ? json : const <String, dynamic>{};
    return DetailsChangeRequest('${m['changeToken']}', '${m['sentTo'] ?? 'your e-mail'}');
  }

  Future<void> confirmDetailsChange(String token, String code) async {
    await _call('POST', '/me/details/confirm', body: {'changeToken': token, 'code': code.trim()});
  }

  Future<List<AppNotification>> notifications() async {
    final json = await _call('GET', '/notifications');
    final items = json is Map<String, dynamic> ? json['items'] : null;
    return [for (final n in _list(items)) AppNotification.fromJson(n)];
  }

  /// Live notifications: keeps one connection open and emits each new notification the
  /// moment the server writes it. The stream ends (or errors) when the connection drops;
  /// the caller reconnects.
  Stream<AppNotification> notificationStream() async* {
    final token = await _session.readToken();
    if (token == null) {
      throw const TicketApiException('Please sign in again.', unauthorized: true);
    }
    final req = http.Request('GET', Uri.parse('$baseUrl/api/me/stream'))
      ..headers['Accept'] = 'text/event-stream'
      ..headers['Authorization'] = 'Bearer $token';
    final res = await _client.send(req);
    if (res.statusCode == 401) {
      throw const TicketApiException('Please sign in again.', unauthorized: true);
    }
    if (res.statusCode != 200) {
      throw TicketApiException('Live updates are not available (${res.statusCode}).');
    }
    String event = 'message';
    final data = StringBuffer();
    await for (final line in res.stream.transform(utf8.decoder).transform(const LineSplitter())) {
      if (line.isEmpty) {
        if (event == 'notification' && data.isNotEmpty) {
          try {
            final j = jsonDecode(data.toString());
            if (j is Map<String, dynamic>) {
              yield AppNotification('${j['id']}', '${j['title'] ?? ''}', '${j['body'] ?? ''}', false,
                  '${j['createdAt'] ?? ''}');
            }
          } catch (_) {
            // ignore a broken event
          }
        }
        event = 'message';
        data.clear();
      } else if (line.startsWith('event:')) {
        event = line.substring(6).trim();
      } else if (line.startsWith('data:')) {
        if (data.isNotEmpty) data.write('\n');
        data.write(line.substring(5).trimLeft());
      }
    }
  }

  /// Tells the server this phone's push token, so notifications reach it even when the app is closed.
  Future<void> registerDevice(String token) async {
    await _call('POST', '/me/devices', body: {'token': token, 'platform': 'android'});
  }

  /// Sign-out: this phone stops receiving the passenger's notifications.
  Future<void> unregisterDevice(String token) async {
    await _call('POST', '/me/devices/remove', body: {'token': token});
  }

  Future<void> markNotificationsRead() async {
    await _call('POST', '/notifications/read');
  }

  Future<List<PaymentRecord>> payments() async {
    final json = await _call('GET', '/payments');
    return [for (final p in _list(json)) PaymentRecord.fromJson(p)];
  }

  Future<List<SeasonTicket>> tickets() async {
    final json = await _call('GET', '/tickets');
    return [for (final t in _list(json)) SeasonTicket.fromJson(t)];
  }

  /// When and where this ticket was checked by an inspector, newest first.
  Future<List<ScanRecord>> ticketScans(String ticketId) async {
    final json = await _call('GET', '/tickets/$ticketId/scans');
    final items = json is Map<String, dynamic> ? json['items'] : null;
    return [
      for (final s in _list(items))
        ScanRecord('${s['id']}', '${s['result']}', '${s['scannedAt'] ?? ''}',
            station: s['station'] is String ? s['station'] as String : null),
    ];
  }

  // ---------- employment details (government passengers) ----------

  Future<List<InstitutionInfo>> institutions() async {
    final json = await _call('GET', '/institutions');
    return [
      for (final i in _list(json)) InstitutionInfo('${i['id']}', '${i['name']}'),
    ];
  }

  Future<EmploymentInfo> employment() async =>
      _employment(await _call('GET', '/me/employment'));

  /// Asks the officer of the target institution to confirm new details. Leave
  /// a field null to keep it as it is.
  Future<EmploymentInfo> requestEmploymentChange({
    String? institutionId,
    String? designation,
    String? employeeNo,
  }) async {
    final body = <String, dynamic>{
      if (institutionId != null && institutionId.isNotEmpty)
        'institutionId': institutionId,
      if (designation != null && designation.trim().isNotEmpty)
        'designation': designation.trim(),
      if (employeeNo != null && employeeNo.trim().isNotEmpty)
        'employeeNo': employeeNo.trim(),
    };
    return _employment(await _call('POST', '/me/employment-change', body: body));
  }

  Future<EmploymentInfo> cancelEmploymentChange() async =>
      _employment(await _call('POST', '/me/employment-change/cancel'));

  EmploymentInfo _employment(Object? json) {
    if (json is! Map<String, dynamic>) {
      throw const TicketApiException(AppStrings.serverUnreachable);
    }
    return EmploymentInfo.fromJson(json);
  }
}
