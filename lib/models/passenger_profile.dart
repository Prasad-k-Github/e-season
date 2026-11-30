// lib/models/passenger_profile.dart

/// The signed-in passenger, from `GET /api/me`.
class PassengerProfile {
  final String fullName;
  final String? phone;
  final String? email;
  final String? referenceNumber;
  final String? address;

  /// True when a profile photo was uploaded at registration.
  final bool hasPhoto;

  /// A new photo was sent and is waiting for an admin.
  final bool pendingPhoto;

  /// `pending_verification`, `pending_institution_approval`, `rejected`,
  /// `verified`, ...
  final String verificationStatus;
  final String? rejectionReason;

  /// `government` or `private` (government passengers have employment details).
  final String? passengerType;
  final String? institution;
  final String? designation;
  final String? employeeNo;

  /// `active` or `removed` (the institution says the person left).
  final String? employmentStatus;

  const PassengerProfile({
    required this.fullName,
    required this.verificationStatus,
    this.phone,
    this.email,
    this.referenceNumber,
    this.address,
    this.hasPhoto = false,
    this.pendingPhoto = false,
    this.rejectionReason,
    this.passengerType,
    this.institution,
    this.designation,
    this.employeeNo,
    this.employmentStatus,
  });

  bool get isVerified => verificationStatus == 'verified';
  bool get isRejected => verificationStatus == 'rejected';
  bool get isGovernment => passengerType == 'government';
  bool get employmentRemoved => employmentStatus == 'removed';

  String get firstName => fullName.trim().split(RegExp(r'\s+')).first;
  String get initial =>
      fullName.trim().isEmpty ? 'U' : fullName.trim()[0].toUpperCase();

  factory PassengerProfile.fromJson(Map<String, dynamic> json) {
    String? text(String key) {
      final v = json[key];
      return v is String && v.trim().isNotEmpty ? v.trim() : null;
    }

    return PassengerProfile(
      fullName: text('fullName') ?? text('name') ?? '',
      verificationStatus: text('verificationStatus') ?? text('status') ?? 'pending_verification',
      phone: text('phone'),
      email: text('email'),
      referenceNumber: text('referenceNumber'),
      address: text('address'),
      hasPhoto: json['hasPhoto'] == true,
      pendingPhoto: json['pendingPhoto'] == true,
      rejectionReason: text('rejectionReason') ?? text('rejectReason'),
      passengerType: text('passengerType'),
      institution: text('institution'),
      designation: text('designation'),
      employeeNo: text('employeeNo'),
      employmentStatus: text('employmentStatus'),
    );
  }
}
