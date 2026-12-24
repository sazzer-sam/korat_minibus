import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/services.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import 'pick_location_page.dart';

class AdminPlacesPage extends StatefulWidget {
  const AdminPlacesPage({super.key});

  @override
  State<AdminPlacesPage> createState() => _AdminPlacesPageState();
}

class _AdminPlacesPageState extends State<AdminPlacesPage> {
  String _search = '';
  final _formKey = GlobalKey<FormState>();

  // Controllers สำหรับ Add/Edit
  final _nameController = TextEditingController();
  final _latitudeController = TextEditingController();
  final _longitudeController = TextEditingController();
  final _routesController = TextEditingController();

  String? _editingDocId;

  String _limitDecimal(String input) {
    final match = RegExp(r'^(-?\d+)(\.\d{0,6})?').firstMatch(input);
    if (match != null) {
      return match.group(0)!;
    }
    return input;
  }

  void _openAddEditDialog({Map<String, dynamic>? data, String? docId}) {
    _editingDocId = docId;
    if (data != null) {
      _nameController.text = data['name'] ?? '';
      _latitudeController.text =
          (data['location'] as GeoPoint?)?.latitude.toString() ?? '';
      _longitudeController.text =
          (data['location'] as GeoPoint?)?.longitude.toString() ?? '';
      _routesController.text =
          (data['routes'] != null ? List<String>.from(data['routes']) : [])
              .join(', ');
    } else {
      _nameController.clear();
      _latitudeController.clear();
      _longitudeController.clear();
      _routesController.clear();
    }

    showDialog(
      context: context,
      builder: (_) => Center(
        child: SizedBox(
          width: 400,
          child: AlertDialog(
            title: Text(
              _editingDocId == null ? 'เพิ่มสถานที่' : 'แก้ไขสถานที่',
            ),
            content: SingleChildScrollView(
              child: Form(
                key: _formKey,
                child: Column(
                  children: [
                    TextFormField(
                      controller: _nameController,
                      decoration: const InputDecoration(
                        labelText: 'ชื่อสถานที่',
                        hintText: 'ชื่อสถานที่',
                      ),
                      validator: (v) => v == null || v.isEmpty
                          ? 'กรุณากรอกชื่อสถานที่'
                          : null,
                    ),
                    const SizedBox(height: 12),

                    TextFormField(
                      controller: _latitudeController,
                      decoration: const InputDecoration(
                        labelText: 'ละติจูด (Latitude)',
                        hintText: 'เช่น 14.97494',
                      ),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[-0-9., ]')),
                      ],
                      onChanged: (value) {
                        if (value.contains(',')) {
                          final parts = value.split(',');
                          if (parts.length == 2) {
                            final lat = parts[0].trim();
                            final lng = parts[1].trim();
                            _latitudeController.text = _limitDecimal(lat);
                            _longitudeController.text = _limitDecimal(lng);
                            _longitudeController.selection =
                                TextSelection.fromPosition(
                                  TextPosition(
                                    offset: _longitudeController.text.length,
                                  ),
                                );
                          }
                        } else {
                          final fixed = _limitDecimal(value);
                          if (fixed != value) {
                            _latitudeController.value = TextEditingValue(
                              text: fixed,
                              selection: TextSelection.collapsed(
                                offset: fixed.length,
                              ),
                            );
                          }
                        }
                      },
                      validator: (v) =>
                          v == null || v.isEmpty ? 'กรุณากรอกละติจูด' : null,
                    ),
                    const SizedBox(height: 12),

                    TextFormField(
                      controller: _longitudeController,
                      decoration: const InputDecoration(
                        labelText: 'ลองจิจูด (Longitude)',
                        hintText: 'เช่น 102.1059',
                      ),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[-0-9., ]')),
                      ],
                      onChanged: (value) {
                        if (value.contains(',')) {
                          final parts = value.split(',');
                          if (parts.length == 2) {
                            final lat = parts[0].trim();
                            final lng = parts[1].trim();
                            _latitudeController.text = _limitDecimal(lat);
                            _longitudeController.text = _limitDecimal(lng);
                            _longitudeController.selection =
                                TextSelection.fromPosition(
                                  TextPosition(
                                    offset: _longitudeController.text.length,
                                  ),
                                );
                          }
                        } else {
                          final fixed = _limitDecimal(value);
                          if (fixed != value) {
                            _longitudeController.value = TextEditingValue(
                              text: fixed,
                              selection: TextSelection.collapsed(
                                offset: fixed.length,
                              ),
                            );
                          }
                        }
                      },
                      validator: (v) =>
                          v == null || v.isEmpty ? 'กรุณากรอกลองจิจูด' : null,
                    ),
                    const SizedBox(height: 8),

                    TextButton.icon(
                      icon: const Icon(Icons.map),
                      label: const Text('เลือกตำแหน่งจากแผนที่'),
                      onPressed: () async {
                        final result = await Navigator.push<List<LatLng>>(
                          context,
                          MaterialPageRoute(
                            builder: (_) => PickLocationPage(
                              initialWaypoints:
                                  _latitudeController.text.isNotEmpty &&
                                      _longitudeController.text.isNotEmpty
                                  ? [
                                      LatLng(
                                        double.parse(_latitudeController.text),
                                        double.parse(_longitudeController.text),
                                      ),
                                    ]
                                  : [],
                              initialStart: null,
                              initialEnd: null,
                              singlePointMode: true,
                            ),
                          ),
                        );

                        if (result != null && result.isNotEmpty) {
                          setState(() {
                            _latitudeController.text = result.first.latitude
                                .toString();
                            _longitudeController.text = result.first.longitude
                                .toString();
                          });
                        }
                      },
                    ),
                    const SizedBox(height: 12),

                    TextFormField(
                      controller: _routesController,
                      decoration: const InputDecoration(
                        labelText: 'สายรถที่ผ่าน',
                        hintText: 'เช่น route_1, route_2',
                      ),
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
              ElevatedButton(
                onPressed: _savePlace,
                child: const Text('บันทึก'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _savePlace() async {
    if (!_formKey.currentState!.validate()) return;

    double latitude = double.parse(_latitudeController.text.trim());
    double longitude = double.parse(_longitudeController.text.trim());
    List<String> routes = _routesController.text
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();

    final data = {
      'name': _nameController.text.trim(),
      'location': GeoPoint(latitude, longitude),
      'routes': routes,
    };

    final placesRef = FirebaseFirestore.instance.collection('Place');

    if (_editingDocId == null) {
      await placesRef.add(data);
    } else {
      await placesRef.doc(_editingDocId).update(data);
    }
    if (!mounted) return;
    Navigator.of(context).pop();
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('บันทึกเรียบร้อย')));
  }

  void _confirmDelete(String docId, String name) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('ยืนยันการลบ'),
        content: Text('คุณต้องการลบ "$name" หรือไม่?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('ยกเลิก'),
          ),
          ElevatedButton(
            onPressed: () async {
              await FirebaseFirestore.instance
                  .collection('Place')
                  .doc(docId)
                  .delete();
              if (!mounted) return;
              Navigator.of(context).pop();
              ScaffoldMessenger.of(
                context,
              ).showSnackBar(const SnackBar(content: Text('ลบเรียบร้อย')));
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
    _latitudeController.dispose();
    _longitudeController.dispose();
    _routesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final placesRef = FirebaseFirestore.instance.collection('Place');
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: const Text('จัดการสถานที่'),
        backgroundColor: theme.colorScheme.surface,
        scrolledUnderElevation: 0,
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              // Search
              Card(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(30),
                ),
                child: ListTile(
                  leading: const Icon(Icons.search),
                  title: TextField(
                    decoration: const InputDecoration(
                      hintText: 'ค้นหาสถานที่',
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

              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(30),
                  child: Container(
                    color: theme.colorScheme.surfaceDim,
                    child: StreamBuilder<QuerySnapshot>(
                      stream: placesRef.orderBy('name').snapshots(),
                      builder: (context, snapshot) {
                        if (!snapshot.hasData) {
                          return const Center(
                            child: CircularProgressIndicator(),
                          );
                        }

                        final docs = snapshot.data!.docs.where((doc) {
                          final name = (doc['name'] as String).toLowerCase();
                          return name.contains(_search);
                        }).toList();

                        if (docs.isEmpty) {
                          return const Center(child: Text('ไม่พบสถานที่'));
                        }

                        return ListView.builder(
                          padding: const EdgeInsets.all(8),
                          itemCount: docs.length,
                          itemBuilder: (context, index) {
                            final doc = docs[index];
                            final data = doc.data() as Map<String, dynamic>;

                            final latitude =
                                (data['location'] as GeoPoint?)?.latitude ?? 0;
                            final longitude =
                                (data['location'] as GeoPoint?)?.longitude ?? 0;
                            final routes = (data['routes'] ?? [])
                                .cast<String>()
                                .join(', ');

                            return Card(
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(30),
                              ),
                              color: theme.colorScheme.surface,
                              margin: const EdgeInsets.symmetric(vertical: 6),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(30),
                                onTap: () => _openAddEditDialog(
                                  data: data,
                                  docId: doc.id,
                                ),
                                child: ListTile(
                                  leading: Image.asset(
                                    'assets/icons/place.png',
                                    width: 24,
                                    height: 24,
                                  ),
                                  title: Text(data['name'] ?? ''),
                                  subtitle: Text(
                                    'Lat: $latitude,\nLng: $longitude\nRoutes: $routes',
                                  ),
                                  trailing: IconButton(
                                    icon: Icon(
                                      Icons.delete,
                                      color: Colors.grey.shade800,
                                    ),
                                    onPressed: () => _confirmDelete(
                                      doc.id,
                                      data['name'] ?? '',
                                    ),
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

              const SizedBox(height: 12),

              Card(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(30),
                ),
                color: theme.colorScheme.primaryFixed,
                child: InkWell(
                  borderRadius: BorderRadius.circular(30),
                  onTap: () => _openAddEditDialog(),
                  child: const SizedBox(
                    height: 56,
                    child: Center(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.add),
                          SizedBox(width: 8),
                          Text(
                            'เพิ่มสถานที่',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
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
