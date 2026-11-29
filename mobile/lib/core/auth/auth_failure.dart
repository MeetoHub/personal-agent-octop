import 'enrollment.dart';

class AuthFailure {
  static bool isExempt(String path) {
    final p = path.split('?').first;
    return p == Enrollment.enrollPath ||
        p == '/api/auth/login' ||
        p.startsWith('/api/health');
  }

  static bool shouldInvalidateKey({
    required int httpCode,
    required bool hasAppKey,
    required String path,
  }) =>
      httpCode == 401 && hasAppKey && !isExempt(path);
}
