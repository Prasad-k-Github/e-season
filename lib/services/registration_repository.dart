// lib/services/registration_repository.dart

import 'package:e_season/models/registration_data.dart';

/// Contract the registration pages depend on.
///
/// Swap [MockRegistrationRepository] for [ApiRegistrationRepository] without
/// touching any screen; see registration_repository_factory.dart.
///
/// Order of calls: the pages collect everything locally, then
/// [sendEmailCode] -> [verifyEmailCode] -> [register] (once, with the proof).
/// The mobile number is only a contact number and is not verified.
abstract class RegistrationRepository {
  /// Names of the institutions a government employee can pick from.
  Future<List<String>> fetchInstitutions();

  /// Texts a 6-digit code to [phone]. Also used to resend.
  Future<OtpResult> sendPhoneCode(String phone);

  /// Checks the [code]. On success [OtpResult.token] is the proof the register
  /// call must carry.
  Future<OtpResult> verifyPhoneCode(String phone, String code);

  /// E-mails a 6-digit code to [email]. Also used to resend.
  Future<OtpResult> sendEmailCode(String email);

  /// Checks the [code]. On success [OtpResult.token] is the proof the register
  /// call must carry.
  Future<OtpResult> verifyEmailCode(String email, String code);

  /// Creates the account in one call with everything collected, including the
  /// three images. The server refuses it unless
  /// [RegistrationData.registrationToken] is valid.
  Future<RegistrationResult> register(RegistrationData data);
}
