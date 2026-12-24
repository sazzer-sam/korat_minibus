import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../auth_state.dart';

class BusStopReviewPage extends StatefulWidget {
  final String busStopId;
  final String busStopName;
  final int initialRating;
  final String? initialReviewText;

  const BusStopReviewPage({
    super.key,
    required this.busStopId,
    required this.busStopName,
    this.initialRating = 0,
    this.initialReviewText,
  });

  @override
  State<BusStopReviewPage> createState() => _BusStopReviewPageState();
}

class _BusStopReviewPageState extends State<BusStopReviewPage> {
  int _selectedRating = 0;
  final TextEditingController _reviewController = TextEditingController();
  bool _isPosting = false;

  @override
  void initState() {
    super.initState();
    _selectedRating = widget.initialRating;
    _reviewController.text = widget.initialReviewText ?? '';
  }

  // ฟังก์ชันโพสต์รีวิวไป Firestore
  Future<void> _submitReview() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    if (_selectedRating == 0) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('กรุณาให้คะแนนก่อนโพสต์')));
      return;
    }

    setState(() => _isPosting = true);

    try {
      // ตรวจสอบว่าผู้ใช้เคยรีวิวสายนี้แล้วหรือยัง
      final query = await FirebaseFirestore.instance
          .collection('Reviews')
          .where('busStopId', isEqualTo: widget.busStopId)
          .where('userId', isEqualTo: user.uid)
          .get();

      if (query.docs.isNotEmpty) {
        // มีรีวิวแล้ว
        final docId = query.docs.first.id;
        await FirebaseFirestore.instance
            .collection('Reviews')
            .doc(docId)
            .update({
              'rating': _selectedRating,
              'reviewText': _reviewController.text.trim(),
              'postAt': Timestamp.now(),
            });
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('แก้ไขรีวิวเรียบร้อยแล้ว')),
        );
      } else {
        // ยังไม่มีรีวิว
        await FirebaseFirestore.instance.collection('Reviews').add({
          'busStopId': widget.busStopId,
          'userId': user.uid,
          'rating': _selectedRating,
          'reviewText': _reviewController.text.trim(),
          'postAt': Timestamp.now(),
          // Snapshot of public profile fields so reviews can be shown
          // without reading private Users documents.
          'userName': AuthState.name.value,
          'userPhotoUrl': AuthState.photoUrl.value,
        });
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('โพสต์รีวิวเรียบร้อยแล้ว')),
        );
      }

      Navigator.pop(context);
    } catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('เกิดข้อผิดพลาด: $e')));
    } finally {
      setState(() => _isPosting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentUser = FirebaseAuth.instance.currentUser;

    return Scaffold(
      appBar: AppBar(title: Text(widget.busStopName)),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            // โปรไฟล์ผู้ใช้
            if (currentUser != null)
              FutureBuilder<DocumentSnapshot>(
                future: FirebaseFirestore.instance
                    .collection('Users')
                    .doc(currentUser.uid)
                    .get(),
                builder: (context, snapshot) {
                  return Row(
                    children: [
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
                      const SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ValueListenableBuilder<String>(
                            valueListenable: AuthState.name,
                            builder: (_, name, _) => Text(
                              name,
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ),
                          ValueListenableBuilder<String>(
                            valueListenable: AuthState.email,
                            builder: (_, email, _) => Text(
                              email,
                              style: TextStyle(color: Colors.grey.shade700),
                            ),
                          ),
                        ],
                      ),
                    ],
                  );
                },
              ),

            const SizedBox(height: 20),

            // ดาวให้คะแนน 5 ดาว
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(
                5,
                (index) => IconButton(
                  icon: Icon(
                    index < _selectedRating ? Icons.star : Icons.star_border,
                    color: index < _selectedRating
                        ? Colors.orange
                        : Colors.grey.shade700,
                    size: 36,
                  ),
                  onPressed: () {
                    setState(() => _selectedRating = index + 1);
                  },
                ),
              ),
            ),

            const SizedBox(height: 20),

            // กล่องข้อความรีวิว
            TextField(
              controller: _reviewController,
              decoration: const InputDecoration(
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.all(Radius.circular(16.0)),
                ),
                hintText: "บอกเล่าประสบการณ์ของคุณ",
              ),
              maxLines: 5,
            ),

            const Spacer(),

            // ปุ่มโพสต์
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _isPosting ? null : _submitReview,
                child: _isPosting
                    ? const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text("โพสต์"),
              ),
            ),
            const SizedBox(height: 10),
          ],
        ),
      ),
    );
  }
}
