import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'bus_stop_review_page.dart';

class ReviewsPage extends StatefulWidget {
  final String userId;
  const ReviewsPage({super.key, required this.userId});

  @override
  State<ReviewsPage> createState() => _ReviewsPageState();
}

class _ReviewsPageState extends State<ReviewsPage> {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('รีวิวของฉัน'), centerTitle: true),
      body: StreamBuilder<QuerySnapshot>(
        stream: _firestore
            .collection('Reviews')
            .where('userId', isEqualTo: widget.userId)
            .orderBy('postAt', descending: true)
            .snapshots(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final reviews = snapshot.data!.docs;

          if (reviews.isEmpty) {
            return const Center(child: Text('คุณยังไม่มีรีวิว'));
          }
          debugPrint('Loading reviews for userId: ${widget.userId}');

          return ListView.builder(
            itemCount: reviews.length,
            itemBuilder: (context, index) {
              final reviewDoc = reviews[index];
              final data = reviewDoc.data() as Map<String, dynamic>;
              final rating = data['rating'] ?? 0;
              final text = data['reviewText'] ?? '';
              final busStopId = data['busStopId'] ?? '';

              return FutureBuilder<DocumentSnapshot>(
                future: FirebaseFirestore.instance
                    .collection('BusStop')
                    .doc(busStopId)
                    .get(),
                builder: (context, busStopSnapshot) {
                  String busStopName = 'ป้ายรถเมล์';
                  if (busStopSnapshot.hasData && busStopSnapshot.data!.exists) {
                    final busStopData =
                        busStopSnapshot.data!.data() as Map<String, dynamic>? ??
                        {};
                    busStopName = busStopData['name'] ?? 'ป้ายรถเมล์';
                  }

                  return Card(
                    margin: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    child: ListTile(
                      title: Text(busStopName),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: List.generate(
                              5,
                              (i) => Icon(
                                i < rating ? Icons.star : Icons.star_border,
                                color: Colors.orange,
                                size: 16,
                              ),
                            ),
                          ),
                          if (text.isNotEmpty) Text(text),
                        ],
                      ),
                      trailing: PopupMenuButton<String>(
                        onSelected: (value) async {
                          if (value == 'edit') {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => BusStopReviewPage(
                                  busStopId: busStopId,
                                  busStopName: busStopName,
                                  initialRating: rating,
                                  initialReviewText: text,
                                ),
                              ),
                            );
                          } else if (value == 'delete') {
                            final confirm = await showDialog<bool>(
                              context: context,
                              builder: (ctx) => AlertDialog(
                                title: const Text('ยืนยันการลบรีวิว'),
                                content: const Text(
                                  'คุณแน่ใจว่าต้องการลบรีวิวนี้หรือไม่?',
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(ctx, false),
                                    child: const Text('ยกเลิก'),
                                  ),
                                  ElevatedButton(
                                    onPressed: () => Navigator.pop(ctx, true),
                                    child: const Text('ลบ'),
                                  ),
                                ],
                              ),
                            );
                            if (confirm == true) {
                              await FirebaseFirestore.instance
                                  .collection('Reviews')
                                  .doc(reviewDoc.id)
                                  .delete();

                              if (!context.mounted) return;

                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('ลบรีวิวเรียบร้อยแล้ว'),
                                ),
                              );
                            }
                          }
                        },
                        itemBuilder: (ctx) => const [
                          PopupMenuItem(value: 'edit', child: Text('แก้ไข')),
                          PopupMenuItem(value: 'delete', child: Text('ลบ')),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          );
        },
      ),
    );
  }
}
