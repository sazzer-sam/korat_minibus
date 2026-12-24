import 'package:flutter_test/flutter_test.dart';
import 'package:korat_minibus/validators.dart';

void main() {
  group('validateCredentials', () {
    test('rejects empty email and password', () {
      expect(validateCredentials('', ''), 'กรุณากรอกอีเมลและรหัสผ่าน');
    });

    test('rejects empty email', () {
      expect(validateCredentials('', 'secret123'), 'กรุณากรอกอีเมล');
    });

    test('rejects empty password', () {
      expect(validateCredentials('user@example.com', ''), 'กรุณากรอกรหัสผ่าน');
    });

    test('rejects invalid email format', () {
      expect(
        validateCredentials('not-an-email', 'secret123'),
        'รูปแบบอีเมลไม่ถูกต้อง',
      );
      expect(
        validateCredentials('user@example', 'secret123'),
        'รูปแบบอีเมลไม่ถูกต้อง',
      );
    });

    test('rejects password shorter than 6 characters', () {
      expect(
        validateCredentials('user@example.com', '12345'),
        'รหัสผ่านต้องมีอย่างน้อย 6 ตัวอักษร',
      );
    });

    test('accepts valid credentials', () {
      expect(validateCredentials('user@example.com', 'secret123'), isNull);
    });
  });
}
