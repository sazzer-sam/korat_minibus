import 'package:flutter/material.dart';
import 'admin_route_page.dart';
import 'admin_place_page.dart';
import 'admin_bus_stop_page.dart';
import 'admin_users_page.dart';
import 'admin_review_page.dart';

class AdminPage extends StatelessWidget {
  const AdminPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('แผงควบคุมแอดมิน'), centerTitle: true),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            // สายรถ
            Card(
              elevation: 1,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(30),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(30),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const AdminRoutesPage()),
                  );
                },
                child: ListTile(
                  leading: Image.asset(
                    'assets/icons/route.png',
                    width: 24,
                    height: 24,
                  ),
                  title: Text('จัดการสายรถ'),
                ),
              ),
            ),
            // ป้ายรถ
            Card(
              elevation: 1,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(30),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(30),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const AdminBusStopPage()),
                  );
                },
                child: ListTile(
                  leading: Image.asset(
                    'assets/icons/bus_stop.png',
                    width: 24,
                    height: 24,
                  ),
                  title: Text('จัดการป้ายรถ'),
                ),
              ),
            ),
            // สถานที่
            Card(
              elevation: 1,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(30),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(30),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const AdminPlacesPage()),
                  );
                },
                child: ListTile(
                  leading: Image.asset(
                    'assets/icons/place.png',
                    width: 24,
                    height: 24,
                  ),
                  title: Text('จัดการสถานที่'),
                ),
              ),
            ),
            Card(
              elevation: 1,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(30),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(30),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const AdminUsersPage()),
                  );
                },
                child: ListTile(
                  leading: Image.asset(
                    'assets/icons/user.png',
                    width: 24,
                    height: 24,
                  ),
                  title: Text('จัดการผู้ใช้'),
                ),
              ),
            ),
            Card(
              elevation: 1,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(30),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(30),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const AdminReviewsPage()),
                  );
                },
                child: ListTile(
                  leading: Icon(Icons.rate_review),
                  title: Text('จัดการรีวิว'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
