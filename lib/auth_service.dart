import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'auth_state.dart';
import 'validators.dart' as validators;
import 'package:flutter/material.dart';

class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  Future<void> loadUserProfile(User user) async {
    final doc = await getUserProfile(user.uid);
    if (doc != null) {
      AuthState.role.value = doc['role'] ?? '';
      AuthState.name.value = doc['name'] ?? '';
      AuthState.email.value = user.email ?? '';
      AuthState.photoUrl.value = doc['photoUrl'] ?? user.photoURL ?? '';
    }
  }

  /// ดึงข้อมูลโปรไฟล์ผู้ใช้จาก Firestore
  Future<Map<String, dynamic>?> getUserProfile(String uid) async {
    try {
      final doc = await _firestore.collection('Users').doc(uid).get();
      if (doc.exists) return doc.data();
    } catch (e) {
      debugPrint('Error fetching user profile: $e');
    }
    return null;
  }

  /// อัปเดตชื่อและรูปโปรไฟล์
  Future<void> updateUserProfile({required String uid, String? name}) async {
    final Map<String, dynamic> data = {};
    if (name != null) data['name'] = name;

    await _firestore
        .collection('Users')
        .doc(uid)
        .set(data, SetOptions(merge: true));

    if (name != null) {
      await _auth.currentUser?.updateDisplayName(name);
    }
  }

  /// ตรวจสอบ email และ password ก่อนส่งไป Firebase
  String? validateCredentials(String email, String password) {
    return validators.validateCredentials(email, password);
  }

  /// Login
  Future<String> login(String email, String password) async {
    final validationError = validateCredentials(email, password);
    if (validationError != null) return validationError;

    try {
      final credential = await _auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );

      final user = credential.user;
      if (user != null) {
        final doc = await _firestore.collection('Users').doc(user.uid).get();
        final data = doc.data() ?? <String, dynamic>{};

        AuthState.isLoggedIn.value = true;
        AuthState.role.value = data['role'] ?? '';
        AuthState.name.value =
            data['name'] ?? user.displayName ?? user.email ?? '';
        AuthState.email.value = user.email ?? '';
        AuthState.photoUrl.value = data['photoUrl'] ?? user.photoURL ?? '';
      }

      return 'success'; // สำเร็จ
    } on FirebaseAuthException catch (e) {
      switch (e.code) {
        case 'user-not-found':
          return 'ไม่พบบัญชีนี้';
        case 'wrong-password':
        case 'invalid-email':
        case 'invalid-credential':
          return 'อีเมลหรือรหัสผ่านไม่ถูกต้อง';
        default:
          return 'เกิดข้อผิดพลาด: ${e.message}';
      }
    } catch (e) {
      return 'เกิดข้อผิดพลาด: $e';
    }
  }

  /// Register
  Future<User?> register(String email, String password, String name) async {
    try {
      final credential = await _auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );

      final user = credential.user;
      if (user != null) {
        await _firestore.collection('Users').doc(user.uid).set({
          'email': email,
          'name': name,
          'role': 'member',
          'createdAt': FieldValue.serverTimestamp(),
        });
        AuthState.isLoggedIn.value = true;
        AuthState.role.value = 'member';
        AuthState.name.value = name;
        AuthState.email.value = email;
      }
      return user;
    } on FirebaseAuthException catch (e) {
      if (e.code == 'email-already-in-use') {
        throw 'อีเมลนี้ถูกใช้ไปแล้ว';
      } else if (e.code == 'invalid-email') {
        throw 'รูปแบบอีเมลไม่ถูกต้อง';
      } else if (e.code == 'weak-password') {
        throw 'รหัสผ่านอ่อนเกินไป';
      } else {
        throw 'เกิดข้อผิดพลาด: ${e.message}';
      }
    } catch (e) {
      throw 'เกิดข้อผิดพลาด: $e';
    }
  }

  /// กำหนด role ให้ผู้ใช้
  Future<void> setUserRole(String uid, String role) async {
    await _firestore.collection('Users').doc(uid).set({
      'role': role,
      'email': _auth.currentUser?.email,
    }, SetOptions(merge: true));
  }

  /// ดึง role ของผู้ใช้
  Future<String?> getUserRole(String uid) async {
    try {
      final doc = await _firestore.collection('Users').doc(uid).get();
      if (doc.exists && doc.data()!.containsKey('role')) {
        return doc['role'] as String;
      }
    } catch (e) {
      debugPrint('Error fetching role: $e');
    }
    return null;
  }

  /// Logout
  Future<void> logout() async {
    await _auth.signOut();
    AuthState.isLoggedIn.value = false;
    AuthState.role.value = '';
    AuthState.name.value = '';
    AuthState.email.value = '';
    AuthState.photoUrl.value = '';
  }
}
