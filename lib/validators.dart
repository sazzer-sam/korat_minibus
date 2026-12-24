/// Validation helpers shared by the login and register screens.
///
/// Kept as pure functions (no Firebase dependency) so they are easy to unit
/// test and reuse.
String? validateCredentials(String email, String password) {
  if (email.isEmpty && password.isEmpty) {
    return 'กรุณากรอกอีเมลและรหัสผ่าน';
  } else if (email.isEmpty) {
    return 'กรุณากรอกอีเมล';
  } else if (password.isEmpty) {
    return 'กรุณากรอกรหัสผ่าน';
  }

  final emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
  if (!emailRegex.hasMatch(email)) {
    return 'รูปแบบอีเมลไม่ถูกต้อง';
  }

  if (password.length < 6) {
    return 'รหัสผ่านต้องมีอย่างน้อย 6 ตัวอักษร';
  }

  return null;
}
