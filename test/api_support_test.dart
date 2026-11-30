import 'package:flutter_test/flutter_test.dart';

import 'package:e_season/services/api_support.dart';

void main() {
  group('normalizeBaseUrl', () {
    test('empty falls back to the emulator address', () {
      expect(normalizeBaseUrl(null), defaultApiBaseUrl);
      expect(normalizeBaseUrl('   '), defaultApiBaseUrl);
    });

    test('adds the scheme and trims slashes and /api', () {
      expect(normalizeBaseUrl('192.168.1.5:3000'), 'http://192.168.1.5:3000');
      expect(normalizeBaseUrl(' http://localhost:3000/ '), 'http://localhost:3000');
      expect(normalizeBaseUrl('http://10.0.2.2:3000/api'), 'http://10.0.2.2:3000');
      expect(normalizeBaseUrl('https://x.ngrok-free.app/api/'), 'https://x.ngrok-free.app');
    });
  });
}
