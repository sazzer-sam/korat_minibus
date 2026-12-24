import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:intl/intl.dart';

class AdminUsersPage extends StatefulWidget {
  const AdminUsersPage({super.key});

  @override
  State<AdminUsersPage> createState() => _AdminUsersPageState();
}

class _AdminUsersPageState extends State<AdminUsersPage> {
  String _search = '';
  final _formKey = GlobalKey<FormState>();

  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _roleController = TextEditingController();

  String? _editingDocId;

  void _openEditDialog(Map<String, dynamic> data, String docId) {
    _editingDocId = docId;
    _nameController.text = data['name'] ?? '';
    _emailController.text = data['email'] ?? '';
    _roleController.text = data['role'] ?? 'member';

    final createdAtStr = data['createdAt'] is Timestamp
        ? DateFormat(
            'dd/MM/yyyy HH:mm',
          ).format((data['createdAt'] as Timestamp).toDate())
        : '-';

    showDialog(
      context: context,
      builder: (_) => Center(
        child: SizedBox(
          width: 400,
          child: AlertDialog(
            title: const Text('แก้ไขผู้ใช้'),
            content: SingleChildScrollView(
              child: Form(
                key: _formKey,
                child: Column(
                  children: [
                    TextFormField(
                      controller: _nameController,
                      decoration: const InputDecoration(
                        labelText: 'ชื่อผู้ใช้',
                      ),
                      validator: (v) =>
                          v == null || v.isEmpty ? 'กรุณากรอกชื่อ' : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _emailController,
                      decoration: const InputDecoration(labelText: 'อีเมล'),
                      keyboardType: TextInputType.emailAddress,
                      validator: (v) =>
                          v == null || v.isEmpty ? 'กรุณากรอกอีเมล' : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _roleController,
                      decoration: const InputDecoration(
                        labelText: 'สิทธิ์ผู้ใช้',
                        hintText: 'member หรือ admin',
                      ),
                      validator: (v) => v == null || v.isEmpty
                          ? 'กรุณากรอกสิทธิ์ผู้ใช้'
                          : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      initialValue: createdAtStr,
                      decoration: const InputDecoration(
                        labelText: 'วันที่สร้าง',
                      ),
                      readOnly: true,
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('ยกเลิก'),
              ),
              ElevatedButton(onPressed: _saveEdit, child: const Text('บันทึก')),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _saveEdit() async {
    if (!_formKey.currentState!.validate()) return;

    final name = _nameController.text.trim();
    final email = _emailController.text.trim();
    final role = _roleController.text.trim();

    final usersRef = FirebaseFirestore.instance.collection('Users');

    try {
      final oldDoc = await usersRef.doc(_editingDocId).get();
      final oldEmail = oldDoc['email'];

      if (oldEmail != email) {
        final callable = FirebaseFunctions.instance.httpsCallable(
          'updateUserEmail',
        );
        await callable.call(<String, dynamic>{
          'uid': _editingDocId,
          'email': email,
          'name': name,
          'role': role,
        });
      }

      await usersRef.doc(_editingDocId).update({
        'name': name,
        'email': email,
        'role': role,
      });
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('บันทึกเรียบร้อย')));
    } catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('เกิดข้อผิดพลาด: $e')));
    }
  }

  void _confirmDelete(String uid, String name) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('ยืนยันการลบผู้ใช้'),
        content: Text('คุณต้องการลบ "$name" หรือไม่?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('ยกเลิก'),
          ),
          ElevatedButton(
            onPressed: () async {
              try {
                final callable = FirebaseFunctions.instance.httpsCallable(
                  'deleteUserAccount',
                );
                await callable.call(<String, dynamic>{'uid': uid});

                await FirebaseFirestore.instance
                    .collection('Users')
                    .doc(uid)
                    .delete();
                if (!mounted) return;
                Navigator.of(context).pop();
                ScaffoldMessenger.of(
                  context,
                ).showSnackBar(SnackBar(content: Text('ลบ "$name" เรียบร้อย')));
              } catch (e) {
                ScaffoldMessenger.of(
                  context,
                ).showSnackBar(SnackBar(content: Text('เกิดข้อผิดพลาด: $e')));
              }
            },
            child: const Text('ลบ'),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _roleController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final usersRef = FirebaseFirestore.instance.collection('Users');
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('จัดการผู้ใช้'),
        centerTitle: true,
        backgroundColor: theme.colorScheme.surface,
        scrolledUnderElevation: 0,
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Card(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(30),
                ),
                child: ListTile(
                  leading: const Icon(Icons.search),
                  title: TextField(
                    decoration: const InputDecoration(
                      hintText: 'ค้นหาผู้ใช้',
                      border: InputBorder.none,
                    ),
                    onChanged: (v) =>
                        setState(() => _search = v.trim().toLowerCase()),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(30),
                  child: Container(
                    color: theme.colorScheme.surfaceDim,
                    child: StreamBuilder<QuerySnapshot>(
                      stream: usersRef.orderBy('name').snapshots(),
                      builder: (context, snapshot) {
                        if (!snapshot.hasData) {
                          return const Center(
                            child: CircularProgressIndicator(),
                          );
                        }

                        final docs = snapshot.data!.docs.where((doc) {
                          final name = (doc['name'] ?? '')
                              .toString()
                              .toLowerCase();
                          return name.contains(_search);
                        }).toList();

                        if (docs.isEmpty) {
                          return const Center(child: Text('ไม่พบผู้ใช้'));
                        }

                        return ListView.builder(
                          padding: const EdgeInsets.all(8),
                          itemCount: docs.length,
                          itemBuilder: (context, index) {
                            final doc = docs[index];
                            final data = doc.data() as Map<String, dynamic>;
                            final name = data['name'] ?? '';
                            final email = data['email'] ?? '';
                            final role = data['role'] ?? 'user';
                            final createdAt = data['createdAt'] is Timestamp
                                ? DateFormat('dd/MM/yyyy HH:mm').format(
                                    (data['createdAt'] as Timestamp).toDate(),
                                  )
                                : '-';

                            return Card(
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(30),
                              ),
                              color: theme.colorScheme.surface,
                              margin: const EdgeInsets.symmetric(vertical: 6),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(30),
                                onTap: () => _openEditDialog(data, doc.id),
                                child: ListTile(
                                  leading: const Icon(Icons.person),
                                  title: Text(name),
                                  subtitle: Text(
                                    'อีเมล: $email\nสิทธิ์ผู้ใช้: $role\nวันที่สร้าง: $createdAt',
                                  ),
                                  trailing: IconButton(
                                    icon: const Icon(Icons.delete),
                                    onPressed: () =>
                                        _confirmDelete(doc.id, name),
                                  ),
                                ),
                              ),
                            );
                          },
                        );
                      },
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
