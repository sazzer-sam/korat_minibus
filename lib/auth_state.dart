import 'package:flutter/material.dart';

class AuthState {
  static final ValueNotifier<bool> isLoggedIn = ValueNotifier(false);
  static final ValueNotifier<String> role = ValueNotifier('');
  static final ValueNotifier<String> name = ValueNotifier('');
  static final ValueNotifier<String> photoUrl = ValueNotifier('');
  static final ValueNotifier<String> email = ValueNotifier('');
}
