import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:fluttertoast/fluttertoast.dart';

import '../auth_service.dart';
import '../auth_state.dart';
import 'admin_page.dart';
import 'edit_profile_page.dart';
import 'my_reviews_page.dart';

class MenuPage extends StatefulWidget {
  final User user;
  const MenuPage({super.key, required this.user});

  @override
  State<MenuPage> createState() => _MenuPageState();
}

class _MenuPageState extends State<MenuPage> {
  final AuthService _authService = AuthService();
  late User _currentUser;

  @override
  void initState() {
    super.initState();
    _currentUser = widget.user;

    // โหลดข้อมูล user profile เข้า AuthState
    _authService.loadUserProfile(_currentUser);
  }

  Future<void> _logout() async {
    await _authService.logout();
    Fluttertoast.showToast(
      msg: "ออกจากระบบสำเร็จ",
      backgroundColor: Colors.black54,
      textColor: Colors.white,
    );
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('สองแถวโคราช'), centerTitle: true),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            // ส่วนหัวโปรไฟล์
            Card(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
              ),
              elevation: 2,
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Row(
                  children: [
                    // รูปโปรไฟล์
                    ValueListenableBuilder<String>(
                      valueListenable: AuthState.photoUrl,
                      builder: (context, photoUrl, _) {
                        final imageProvider = photoUrl.isNotEmpty
                            ? NetworkImage(photoUrl)
                            : const AssetImage('assets/default_profile.png')
                                  as ImageProvider;
                        return CircleAvatar(
                          radius: 20,
                          backgroundImage: imageProvider,
                        );
                      },
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // ชื่อผู้ใช้
                          ValueListenableBuilder<String>(
                            valueListenable: AuthState.name,
                            builder: (_, name, _) => Text(
                              'สวัสดีคุณ $name',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          // อีเมล
                          ValueListenableBuilder<String>(
                            valueListenable: AuthState.email,
                            builder: (_, email, _) =>
                                Text(email, style: theme.textTheme.bodyMedium),
                          ),
                        ],
                      ),
                    ),
                    // ปุ่มแก้ไขโปรไฟล์
                    IconButton(
                      icon: const Icon(Icons.edit),
                      onPressed: () async {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => EditProfilePage(user: _currentUser),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            // ปุ่ม Admin (เฉพาะ admin)
            ValueListenableBuilder<String>(
              valueListenable: AuthState.role,
              builder: (context, role, _) {
                if (role == 'admin') {
                  return Card(
                    elevation: 1,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(30),
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(30),
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => const AdminPage()),
                        );
                      },
                      child: const ListTile(
                        leading: Icon(Icons.admin_panel_settings),
                        title: Text('แอดมิน'),
                      ),
                    ),
                  );
                } else {
                  return const SizedBox.shrink();
                }
              },
            ),
            const SizedBox(height: 10),
            // ปุ่ม รีวิวของฉัน
            Card(
              elevation: 1,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(30),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(30),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => ReviewsPage(userId: _currentUser.uid),
                    ),
                  );
                },
                child: const ListTile(
                  leading: Icon(Icons.rate_review),
                  title: Text('รีวิวของฉัน'),
                ),
              ),
            ),
            const SizedBox(height: 10),
            // ปุ่ม Logout
            Card(
              elevation: 1,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(30),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(30),
                onTap: _logout,
                child: const ListTile(
                  leading: Icon(Icons.logout),
                  title: Text('ออกจากระบบ'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
