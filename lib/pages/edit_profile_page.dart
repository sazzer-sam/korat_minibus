import 'dart:io';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:image_picker/image_picker.dart';
import '../auth_state.dart';

class EditProfilePage extends StatefulWidget {
  final User user;
  const EditProfilePage({super.key, required this.user});

  @override
  State<EditProfilePage> createState() => _EditProfilePageState();
}

class _EditProfilePageState extends State<EditProfilePage> {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final TextEditingController _nameController = TextEditingController();
  bool _isLoading = false;
  late User _user;
  File? _imageFile;
  String? _imageUrl;

  @override
  void initState() {
    super.initState();
    _user = widget.user;
    _nameController.text = AuthState.name.value;
    _imageUrl = AuthState.photoUrl.value;
  }

  /// ฟังก์ชันเลือกภาพจากเครื่อง
  bool _isPickingImage = false;

  Future<void> _pickImage() async {
    if (_isPickingImage) return;
    _isPickingImage = true;

    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(source: ImageSource.gallery);
      if (picked != null) {
        setState(() => _imageFile = File(picked.path));
      }
    } catch (e) {
      debugPrint('Error picking image: $e');
    } finally {
      _isPickingImage = false;
    }
  }

  /// ฟังก์ชันอัปโหลดรูปขึ้น Firebase Storage
  Future<String?> _uploadImage(File imageFile) async {
    try {
      final Reference storageRef = FirebaseStorage.instance
          .ref()
          .child('profile_images')
          .child(_user.uid)
          .child('avatar.jpg');
      // อัปโหลดไฟล์
      final UploadTask uploadTask = storageRef.putFile(imageFile);

      // รอให้อัปโหลดเสร็จ
      final TaskSnapshot snapshot = await uploadTask;

      // ดึง URL
      final String downloadUrl = await snapshot.ref.getDownloadURL();

      debugPrint('Upload success: $downloadUrl');
      return downloadUrl;
    } catch (e) {
      debugPrint('Upload error: $e');
      return null;
    }
  }

  Future<void> _saveProfile() async {
    setState(() => _isLoading = true);

    try {
      final newName = _nameController.text.trim();
      String? photoUrl = _imageUrl;

      if (_imageFile != null) {
        debugPrint('Starting image upload...');
        photoUrl = await _uploadImage(_imageFile!);

        if (photoUrl == null) {
          throw Exception('ไม่สามารถอัปโหลดรูปภาพได้');
        }
        debugPrint('Image uploaded: $photoUrl');
      }

      await _firestore.collection('Users').doc(_user.uid).set({
        'name': newName,
        'photoUrl': photoUrl,
      }, SetOptions(merge: true));

      await _user.updateDisplayName(newName);
      if (photoUrl != null) {
        await _user.updatePhotoURL(photoUrl);
      }

      await _user.reload();
      _user = FirebaseAuth.instance.currentUser!;

      // อัปเดต AuthState
      AuthState.name.value = newName;
      if (photoUrl != null) {
        AuthState.photoUrl.value = photoUrl;
      }

      if (!mounted) return;

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('อัปเดตโปรไฟล์เรียบร้อย')));
      Navigator.of(context).pop();
    } catch (e) {
      debugPrint('Save profile error: $e');
      if (!mounted) return;

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('เกิดข้อผิดพลาด: $e')));
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Widget _buildNameField() {
    return TextFormField(
      controller: _nameController,
      decoration: InputDecoration(
        labelText: 'ชื่อ',
        prefixIcon: const Padding(
          padding: EdgeInsets.only(left: 20, right: 16),
          child: Icon(Icons.person_outline),
        ),
        prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
        filled: true,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(28),
          borderSide: BorderSide.none,
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 24,
          vertical: 20,
        ),
      ),
      validator: (value) {
        if (value == null || value.isEmpty) return 'กรุณากรอกชื่อของคุณ';
        if (value.length < 2) return 'ชื่อควรมีอย่างน้อย 2 ตัวอักษร';
        return null;
      },
    );
  }

  Widget _buildSaveButton() {
    return SizedBox(
      width: double.infinity,
      height: 55,
      child: FilledButton(
        onPressed: _isLoading ? null : _saveProfile,
        style: FilledButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(28),
          ),
          elevation: 2,
        ),
        child: _isLoading
            ? const CircularProgressIndicator(color: Colors.white)
            : const Text(
                'บันทึกโปรไฟล์',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final displayImage = _imageFile != null
        ? FileImage(_imageFile!)
        : (_imageUrl != null && _imageUrl!.isNotEmpty
              ? NetworkImage(_imageUrl!)
              : const AssetImage('assets/default_profile.png')
                    as ImageProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('แก้ไขโปรไฟล์'), centerTitle: true),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            const SizedBox(height: 30),
            GestureDetector(
              onTap: () async {
                await _pickImage();
              },
              child: Stack(
                children: [
                  CircleAvatar(radius: 60, backgroundImage: displayImage),
                  Positioned(
                    bottom: 0,
                    right: 4,
                    child: Container(
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.surfaceDim,
                        shape: BoxShape.circle,
                      ),
                      padding: const EdgeInsets.all(6),
                      child: const Icon(Icons.camera_alt),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 50),
            _buildNameField(),
            const SizedBox(height: 50),
            _buildSaveButton(),
          ],
        ),
      ),
    );
  }
}
