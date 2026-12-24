import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../auth_service.dart';
import 'menu.dart';
import 'register_page.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final AuthService _authService = AuthService();

  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();

  bool _isLoading = false;
  bool _obscurePassword = true;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  /// ฟังก์ชันเข้าสู่ระบบ
  Future<void> _login() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text;

    final validationError = _authService.validateCredentials(email, password);
    if (validationError != null) {
      _showErrorSnackBar(validationError);
      return;
    }

    if (!mounted) return;
    setState(() => _isLoading = true);

    try {
      final result = await _authService.login(email, password);

      if (!mounted) return;

      if (result == 'success') {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (_) => MenuPage(user: FirebaseAuth.instance.currentUser!),
          ),
        );
      } else {
        _showErrorSnackBar(result);
      }
    } on FirebaseAuthException catch (e) {
      String message;
      switch (e.code) {
        case 'user-not-found':
        case 'wrong-password':
        case 'invalid-credential':
          message = 'อีเมลหรือรหัสผ่านไม่ถูกต้อง';
          break;
        case 'invalid-email':
          message = 'รูปแบบอีเมลไม่ถูกต้อง';
          break;
        case 'too-many-requests':
          message = 'พยายามเข้าสู่ระบบมากเกินไป โปรดลองอีกครั้งภายหลัง';
          break;
        default:
          message = e.message ?? 'เกิดข้อผิดพลาดในการเข้าสู่ระบบ';
      }
      if (mounted) _showErrorSnackBar(message);
    } catch (e) {
      if (mounted) _showErrorSnackBar('เกิดข้อผิดพลาดที่ไม่คาดคิด: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  /// แสดง SnackBar
  void _showErrorSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.redAccent,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    );
  }

  /// ช่องกรอกอีเมล
  Widget _buildEmailField() {
    return TextFormField(
      controller: _emailController,
      keyboardType: TextInputType.emailAddress,
      decoration: InputDecoration(
        labelText: 'อีเมล',
        prefixIcon: const Padding(
          padding: EdgeInsets.only(left: 20, right: 16),
          child: Icon(Icons.email_outlined),
        ),
        filled: true,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(34),
          borderSide: BorderSide.none,
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 24,
          vertical: 20,
        ),
      ),
      validator: (value) {
        if (value == null || value.isEmpty) return 'กรุณากรอกอีเมล';
        final emailRegex = RegExp(r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$');
        if (!emailRegex.hasMatch(value)) return 'รูปแบบอีเมลไม่ถูกต้อง';
        return null;
      },
    );
  }

  /// ช่องกรอกรหัสผ่าน
  Widget _buildPasswordField() {
    return TextFormField(
      controller: _passwordController,
      obscureText: _obscurePassword,
      decoration: InputDecoration(
        labelText: 'รหัสผ่าน',
        prefixIcon: const Padding(
          padding: EdgeInsets.only(left: 20, right: 16),
          child: Icon(Icons.lock_outline),
        ),
        suffixIcon: Padding(
          padding: const EdgeInsets.only(right: 20, left: 16),
          child: IconButton(
            icon: Icon(
              _obscurePassword ? Icons.visibility : Icons.visibility_off,
            ),
            onPressed: () =>
                setState(() => _obscurePassword = !_obscurePassword),
          ),
        ),
        filled: true,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(34),
          borderSide: BorderSide.none,
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 25,
          vertical: 20,
        ),
      ),
    );
  }

  /// ปุ่มเข้าสู่ระบบ
  Widget _buildLoginButton() {
    return SizedBox(
      width: double.infinity,
      height: 55,
      child: FilledButton(
        onPressed: _isLoading ? null : _login,
        style: FilledButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(28),
          ),
          elevation: 2,
        ),
        child: _isLoading
            ? const CircularProgressIndicator(color: Colors.white)
            : const Text(
                'เข้าสู่ระบบ',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      resizeToAvoidBottomInset: true,
      backgroundColor: theme.colorScheme.surface,
      appBar: AppBar(
        title: const Text('เข้าสู่ระบบ'),
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Form(
            child: Column(
              children: [
                const SizedBox(height: 30),
                Icon(
                  Icons.lock_rounded,
                  size: 90,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(height: 30),
                Text(
                  'ยินดีต้อนรับ',
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 40),
                _buildEmailField(),
                const SizedBox(height: 20),
                _buildPasswordField(),
                const SizedBox(height: 30),
                _buildLoginButton(),
                const SizedBox(height: 16),
                TextButton(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const RegisterPage()),
                    );
                  },
                  child: const Text(
                    "ยังไม่เป็นสมาชิก? ลงทะเบียน",
                    style: TextStyle(fontSize: 16),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
