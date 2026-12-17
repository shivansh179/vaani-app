/// Phone + OTP sign-in. Swap [DevAuthService] for a real provider
/// (Firebase Auth, MSG91, OTPless…) when the backend exists.
abstract class AuthService {
  /// True when this build doesn't send real SMS (shown to the user on the OTP screen).
  bool get isTestMode;
  Future<void> sendOtp(String phone);
  Future<bool> verifyOtp(String phone, String code);
}

/// Test build: no SMS is sent and any 6-digit code is accepted.
class DevAuthService implements AuthService {
  const DevAuthService();

  @override
  bool get isTestMode => true;

  @override
  Future<void> sendOtp(String phone) => Future.delayed(const Duration(milliseconds: 600));

  @override
  Future<bool> verifyOtp(String phone, String code) async {
    await Future.delayed(const Duration(milliseconds: 500));
    return RegExp(r'^\d{6}$').hasMatch(code);
  }
}

/// Indian mobile numbers: 10 digits starting with 6–9.
bool isValidIndianMobile(String digits) => RegExp(r'^[6-9]\d{9}$').hasMatch(digits);
