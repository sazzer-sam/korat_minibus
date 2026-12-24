import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class AdminReviewsPage extends StatefulWidget {
  const AdminReviewsPage({super.key});

  @override
  State<AdminReviewsPage> createState() => _AdminReviewsPageState();
}

class _AdminReviewsPageState extends State<AdminReviewsPage> {
  String _search = '';

  final _reviewController = TextEditingController();
  int _selectedRating = 0;

  void _openAddEditDialog({Map<String, dynamic>? data, String? docId}) async {
    if (data != null) {
      _reviewController.text = data['reviewText'] ?? '';
      _selectedRating = data['rating'] ?? 0;
    } else {
      _reviewController.clear();
      _selectedRating = 0;
    }

    DateTime? postAt;
    if (data != null && data['postAt'] != null) {
      if (data['postAt'] is Timestamp) {
        postAt = (data['postAt'] as Timestamp).toDate();
      }
    }

    showDialog(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (context, setStateDialog) => AlertDialog(
          title: const Text('รายละเอียดรีวิว'),
          content: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('ชื่อป้ายรถ: ${data?['busStopName'] ?? '-'}'),
                const SizedBox(height: 4),
                Text('ชื่อผู้ใช้: ${data?['userName'] ?? '-'}'),
                const SizedBox(height: 4),
                Text('อีเมล: ${data?['userEmail'] ?? '-'}'),
                const SizedBox(height: 4),
                Text(
                  'โพสต์เมื่อ: ${postAt != null ? _formatDate(postAt) : '-'}',
                ),
                const SizedBox(height: 4),
                const Text('ข้อความรีวิว:'),
                TextFormField(
                  readOnly: true,
                  controller: _reviewController,
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                  ),
                  maxLines: 4,
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Text('คะแนน: '),
                    ...List.generate(
                      5,
                      (index) => Icon(
                        index < _selectedRating
                            ? Icons.star
                            : Icons.star_border,
                        color: index < _selectedRating
                            ? Colors.orange
                            : Colors.grey,
                        size: 28,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('ปิด'),
            ),
          ],
        ),
      ),
    );
  }

  String _formatDate(DateTime date) {
    return '${date.day}/${date.month}/${date.year} '
        '${date.hour.toString().padLeft(2, '0')}:'
        '${date.minute.toString().padLeft(2, '0')} น.';
  }

  void _confirmDelete(String docId, String busStopName) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('ยืนยันการลบ'),
        content: Text('คุณต้องการลบรีวิวของ "$busStopName" หรือไม่?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('ยกเลิก'),
          ),
          ElevatedButton(
            onPressed: () async {
              await FirebaseFirestore.instance
                  .collection('Reviews')
                  .doc(docId)
                  .delete();

              if (!mounted) return;
              Navigator.of(context).pop();
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('ลบรีวิวเรียบร้อยแล้ว')),
              );
            },
            child: const Text('ลบ'),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _reviewController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final reviewsRef = FirebaseFirestore.instance.collection('Reviews');

    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: const Text('จัดการรีวิว'),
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
                      hintText: 'ค้นหารีวิว',
                      border: InputBorder.none,
                    ),
                    onChanged: (value) {
                      setState(() {
                        _search = value.trim().toLowerCase();
                      });
                    },
                  ),
                ),
              ),

              const SizedBox(height: 12),

              // Review List
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(30),
                  child: Container(
                    color: theme.colorScheme.surfaceDim,
                    child: StreamBuilder<QuerySnapshot>(
                      stream: reviewsRef
                          .orderBy('postAt', descending: true)
                          .snapshots(),
                      builder: (context, snapshot) {
                        if (!snapshot.hasData) {
                          return const Center(
                            child: CircularProgressIndicator(),
                          );
                        }

                        final reviewsDocs = snapshot.data!.docs;

                        return FutureBuilder<List<Map<String, dynamic>>>(
                          future: Future.wait(
                            reviewsDocs.map((doc) async {
                              final data = doc.data() as Map<String, dynamic>;

                              final busStopSnap = await FirebaseFirestore
                                  .instance
                                  .collection('BusStop')
                                  .doc(data['busStopId'])
                                  .get();
                              final busStopName =
                                  busStopSnap.data()?['name'] ?? 'ป้ายรถเมล์';

                              final userSnap = await FirebaseFirestore.instance
                                  .collection('Users')
                                  .doc(data['userId'])
                                  .get();
                              final userData = userSnap.data();
                              final userName = userData?['name'] ?? 'ไม่ทราบ';
                              final userEmail = userData?['email'] ?? 'ไม่ทราบ';

                              return {
                                'id': doc.id,
                                'rating': data['rating'] ?? 0,
                                'reviewText': data['reviewText'] ?? '',
                                'busStopName': busStopName,
                                'userName': userName,
                                'userEmail': userEmail,
                                'postAt': data['postAt'],
                              };
                            }).toList(),
                          ),
                          builder: (context, snapshot2) {
                            if (!snapshot2.hasData) {
                              return const Center(
                                child: CircularProgressIndicator(),
                              );
                            }

                            final filtered = snapshot2.data!.where((r) {
                              final s = _search;
                              return r['busStopName'].toLowerCase().contains(
                                    s,
                                  ) ||
                                  r['userName'].toLowerCase().contains(s) ||
                                  r['userEmail'].toLowerCase().contains(s);
                            }).toList();

                            if (filtered.isEmpty) {
                              return const Center(child: Text('ไม่มีรีวิว'));
                            }

                            return ListView.builder(
                              padding: const EdgeInsets.all(8),
                              itemCount: filtered.length,
                              itemBuilder: (context, index) {
                                final review = filtered[index];
                                final rating = review['rating'] ?? 0;

                                return Card(
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(30),
                                  ),
                                  color: theme.colorScheme.surface,
                                  margin: const EdgeInsets.symmetric(
                                    vertical: 6,
                                  ),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(30),
                                    onTap: () => _openAddEditDialog(
                                      data: review,
                                      docId: review['id'],
                                    ),
                                    child: ListTile(
                                      leading: const Icon(Icons.rate_review),
                                      title: Text(review['busStopName']),
                                      subtitle: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'ผู้ใช้: ${review['userName']} \nอีเมล: ${review['userEmail']}',
                                          ),

                                          Row(
                                            children: [
                                              const Text('คะแนน: '),
                                              ...List.generate(
                                                5,
                                                (i) => Icon(
                                                  i < rating
                                                      ? Icons.star
                                                      : Icons.star_border,
                                                  color: i < rating
                                                      ? Colors.orange
                                                      : Colors.grey,
                                                  size: 16,
                                                ),
                                              ),
                                            ],
                                          ),

                                          if ((review['reviewText'] ?? '')
                                              .isNotEmpty)
                                            Text(
                                              'ข้อความรีวิว: ${review['reviewText']}',
                                            ),
                                        ],
                                      ),
                                      trailing: IconButton(
                                        icon: Icon(
                                          Icons.delete,
                                          color: Colors.grey.shade800,
                                        ),
                                        onPressed: () => _confirmDelete(
                                          review['id'],
                                          review['busStopName'],
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              },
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
