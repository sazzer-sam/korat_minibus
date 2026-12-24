import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'pick_location_page.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';

class AdminRoutesPage extends StatefulWidget {
  const AdminRoutesPage({super.key});

  @override
  State<AdminRoutesPage> createState() => _AdminRoutesPageState();
}

class _AdminRoutesPageState extends State<AdminRoutesPage> {
  String _search = '';
  final _formKey = GlobalKey<FormState>();

  final _docIdController = TextEditingController();
  final _nameController = TextEditingController();
  final _colorController = TextEditingController();
  final _startController = TextEditingController();
  final _endController = TextEditingController();
  final _polylineController = TextEditingController();
  final _detailStartController = TextEditingController();
  final _detailEndController = TextEditingController();

  String? _editingDocId;

  List<LatLng> routeWaypoints = [];
  String _polylineString = '';
  LatLng? routeStart;
  LatLng? routeEnd;

  Color? selectedColor;

  Color _parseColor(String hex) {
    try {
      return Color(int.parse('FF${hex.replaceAll('#', '')}', radix: 16));
    } catch (e) {
      return Colors.grey.shade300;
    }
  }

  void _showHexColorPicker(void Function(void Function()) setStateDialog) {
    final initialColor = _colorController.text.isNotEmpty
        ? _parseColor(_colorController.text)
        : Colors.blue;

    Color tempColor = initialColor;
    final hexController = TextEditingController(
      text: initialColor.toARGB32().toRadixString(16).substring(2),
    );

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('เลือกสีสายรถ'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ColorPicker(
                labelTypes: [],
                pickerColor: tempColor,
                enableAlpha: false,
                onColorChanged: (Color color) {
                  tempColor = color;
                  hexController.text = color
                      .toARGB32()
                      .toRadixString(16)
                      .substring(2);
                },
              ),
              TextField(
                controller: hexController,
                decoration: const InputDecoration(
                  labelText: 'Hex Color',
                  prefixText: '#',
                  border: OutlineInputBorder(),
                ),
                maxLength: 6,
                onChanged: (value) {
                  if (value.length == 6) {
                    try {
                      tempColor = Color(int.parse('FF$value', radix: 16));
                    } catch (e) {
                      debugPrint('Invalid hex error: $e');
                    }
                  }
                },
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('ยกเลิก'),
          ),
          ElevatedButton(
            onPressed: () {
              setStateDialog(() {
                _colorController.text =
                    '#${tempColor..toARGB32().toRadixString(16).substring(2)}';
              });
              Navigator.of(context).pop();
            },
            child: const Text('ตกลง'),
          ),
        ],
      ),
    );
  }

  void _openAddEditDialog({Map<String, dynamic>? data, String? docId}) async {
    _editingDocId = docId;

    if (data != null) {
      // กำลังแก้ไขสายเดิม
      _docIdController.text = docId ?? '';
      _nameController.text = data['name'] ?? '';
      _colorController.text = data['color'] ?? '';
      _startController.text = _geoPointToString(data['start']);
      _endController.text = _geoPointToString(data['end']);
      _polylineController.text = data['polyline'] ?? '';

      final detailText = data['detail'] ?? '';
      if (detailText.contains('↔')) {
        final parts = detailText.split('↔');
        _detailStartController.text = parts[0].trim();
        _detailEndController.text = parts.length > 1 ? parts[1].trim() : '';
      } else {
        _detailStartController.text = '';
        _detailEndController.text = '';
      }

      routeStart = _geoPointToLatLng(data['start']);
      routeEnd = _geoPointToLatLng(data['end']);
      _polylineString = data['polyline'] ?? '';

      routeWaypoints =
          (data['waypoints'] as List<dynamic>?)
              ?.map((gp) => LatLng((gp as GeoPoint).latitude, gp.longitude))
              .toList() ??
          [];
    } else {
      // เพิ่มสายใหม่
      final routesRef = FirebaseFirestore.instance.collection('Route');
      final snapshot = await routesRef.get();
      int maxNumber = 0;
      for (var doc in snapshot.docs) {
        final id = doc.id;
        if (id.startsWith('route_')) {
          final number = int.tryParse(id.split('_').last);
          if (number != null && number > maxNumber) maxNumber = number;
        }
      }
      _docIdController.text = 'route_${maxNumber + 1}';

      _nameController.clear();
      _colorController.clear();
      _startController.clear();
      _endController.clear();
      _polylineController.clear();
      _detailStartController.clear();
      _detailEndController.clear();
      routeWaypoints = [];
      routeStart = null;
      routeEnd = null;
      _polylineString = '';
    }
    if (!mounted) return;
    showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => Center(
        child: SizedBox(
          width: 400,
          child: StatefulBuilder(
            builder: (context, setStateDialog) {
              return AlertDialog(
                title: Text(
                  _editingDocId == null ? 'เพิ่มสายรถ' : 'แก้ไขสายรถ',
                ),
                content: SingleChildScrollView(
                  child: Form(
                    key: _formKey,
                    child: Column(
                      children: [
                        // ช่อง Doc ID
                        TextFormField(
                          controller: _docIdController,
                          decoration: const InputDecoration(
                            labelText: 'Doc ID',
                            hintText: 'Doc ID',
                          ),
                        ),
                        const SizedBox(height: 12),
                        // ชื่อสายรถ
                        TextFormField(
                          controller: _nameController,
                          decoration: const InputDecoration(
                            labelText: 'ชื่อสายรถ',
                            hintText: 'ชื่อสายรถ',
                          ),
                          validator: (v) =>
                              v == null || v.isEmpty ? 'กรุณากรอกชื่อ' : null,
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            // ต้นทาง
                            Expanded(
                              child: TextFormField(
                                controller: _detailStartController,
                                decoration: const InputDecoration(
                                  labelText: 'ต้นทาง',
                                  hintText: 'ต้นทาง',
                                ),
                                validator: (value) {
                                  if (value == null || value.trim().isEmpty) {
                                    return 'กรุณากรอกต้นทาง';
                                  }
                                  return null;
                                },
                              ),
                            ),
                            const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 8),
                              child: Text(
                                '↔',
                                style: TextStyle(fontWeight: FontWeight.bold),
                              ),
                            ),
                            // ปลายทาง
                            Expanded(
                              child: TextFormField(
                                controller: _detailEndController,
                                decoration: const InputDecoration(
                                  labelText: 'ปลายทาง',
                                  hintText: 'ปลายทาง',
                                ),
                                validator: (value) {
                                  if (value == null || value.trim().isEmpty) {
                                    return 'กรุณากรอกปลายทาง';
                                  }
                                  return null;
                                },
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        // สีสายรถ
                        TextFormField(
                          readOnly: true,
                          key: ValueKey(_colorController.text),
                          controller: _colorController,
                          decoration: InputDecoration(
                            labelText: 'สีสายรถ',
                            hintText: 'สีสายรถ',
                            suffixIcon: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Container(
                                width: 24,
                                height: 24,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: _colorController.text.isNotEmpty
                                      ? _parseColor(_colorController.text)
                                      : Colors.grey[300],
                                  border: Border.all(
                                    color: Colors.grey.shade400,
                                    width: 1.5,
                                  ),
                                ),
                              ),
                            ),
                            suffixIconConstraints: const BoxConstraints(
                              minWidth: 48,
                              minHeight: 48,
                            ),
                          ),
                          onTap: () => _showHexColorPicker(setStateDialog),
                          validator: (value) {
                            if (value == null || value.isEmpty) {
                              return 'กรุณาเลือกสี';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 12),
                        // จุดเริ่มต้น
                        TextFormField(
                          controller: _startController,
                          decoration: const InputDecoration(
                            labelText: 'จุดเริ่มต้น',
                            hintText: 'เลือกจากแผนที่',
                          ),
                          readOnly: true,
                          validator: (value) {
                            if (value == null || value.trim().isEmpty) {
                              return 'กรุณากรอกจุดเริ่มต้น (เลือกจากแผนที่)';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 12),
                        // จุดสิ้นสุด
                        TextFormField(
                          controller: _endController,
                          decoration: const InputDecoration(
                            labelText: 'จุดสิ้นสุด',
                            hintText: 'เลือกจากแผนที่',
                          ),
                          readOnly: true,
                          validator: (value) {
                            if (value == null || value.trim().isEmpty) {
                              return 'กรุณากรอกจุดสิ้นสุด (เลือกจากแผนที่)';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 12),
                        // Polyline
                        TextFormField(
                          controller: _polylineController,
                          decoration: const InputDecoration(
                            labelText: 'Polyline string',
                            hintText: 'เลือกจากแผนที่',
                          ),
                          readOnly: true,
                          validator: (value) {
                            if (value == null || value.trim().isEmpty) {
                              return 'กรุณากรอก Polyline string (เลือกจากแผนที่)';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 12),
                        // จำนวน Waypoints
                        Text('จำนวน Waypoints: ${routeWaypoints.length}'),
                        const SizedBox(height: 12),
                        // ปุ่มเลือกจากแผนที่
                        TextButton.icon(
                          icon: const Icon(Icons.map),
                          label: const Text('เลือกจากแผนที่'),
                          onPressed: () async {
                            final pickResult =
                                await Navigator.push<Map<String, dynamic>>(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => PickLocationPage(
                                      initialWaypoints: routeWaypoints,
                                      initialStart: routeStart,
                                      initialEnd: routeEnd,
                                      initialPolyline: _polylineString,
                                      initialColor: _colorController.text,
                                    ),
                                  ),
                                );
                            if (pickResult != null) {
                              setStateDialog(() {
                                routeStart = pickResult['start'] as LatLng?;
                                routeEnd = pickResult['end'] as LatLng?;
                                _polylineString = pickResult['polyline'] ?? '';
                                routeWaypoints =
                                    pickResult['waypoints'] as List<LatLng>;
                                _startController.text = routeStart != null
                                    ? '${routeStart!.latitude},${routeStart!.longitude}'
                                    : '';
                                _endController.text = routeEnd != null
                                    ? '${routeEnd!.latitude},${routeEnd!.longitude}'
                                    : '';
                                _polylineController.text = _polylineString;
                              });
                            }
                          },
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
                    onPressed: _saveRoute,
                    child: const Text('บันทึก'),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  LatLng? _geoPointToLatLng(dynamic value) {
    if (value == null) return null;
    if (value is GeoPoint) return LatLng(value.latitude, value.longitude);
    return null;
  }

  String _geoPointToString(dynamic value) {
    if (value == null) return '';
    if (value is GeoPoint) return '${value.latitude},${value.longitude}';
    if (value is String) return value;
    return '';
  }

  GeoPoint? _parseLatLng(String text) {
    if (text.isEmpty) return null;
    final parts = text.split(',');
    if (parts.length != 2) return null;
    final lat = double.tryParse(parts[0].trim());
    final lng = double.tryParse(parts[1].trim());
    if (lat == null || lng == null) return null;
    return GeoPoint(lat, lng);
  }

  Future<void> _saveRoute() async {
    if (!_formKey.currentState!.validate()) return;

    final data = {
      'name': _nameController.text.trim(),
      'color': _colorController.text.trim(),
      'start': _parseLatLng(_startController.text.trim()),
      'end': _parseLatLng(_endController.text.trim()),
      'waypoints': routeWaypoints
          .map((e) => GeoPoint(e.latitude, e.longitude))
          .toList(),
      'polyline': _polylineString,
      'detail':
          '${_detailStartController.text.trim()} ↔ ${_detailEndController.text.trim()}',
    };

    final routesRef = FirebaseFirestore.instance.collection('Route');
    final docIdToUse = _docIdController.text.trim();

    if (docIdToUse.isEmpty) {
      await routesRef.add(data);
    } else {
      await routesRef.doc(docIdToUse).set(data, SetOptions(merge: true));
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
                  .collection('Route')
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
    _docIdController.dispose();
    _nameController.dispose();
    _colorController.dispose();
    _startController.dispose();
    _endController.dispose();
    _polylineController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final routesRef = FirebaseFirestore.instance.collection('Route');
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('จัดการสายรถ'),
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
                      hintText: 'ค้นหาสายรถ',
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
                      stream: routesRef.orderBy('name').snapshots(),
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
                          return const Center(child: Text('ไม่พบสายรถ'));
                        }
                        return ListView.builder(
                          padding: const EdgeInsets.all(8),
                          itemCount: docs.length,
                          itemBuilder: (context, index) {
                            final doc = docs[index];
                            final data = doc.data() as Map<String, dynamic>;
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
                                    'assets/icons/route.png',
                                    width: 24,
                                    height: 24,
                                  ),
                                  title: Text(
                                    '${data['name'] ?? ''} (${doc.id})',
                                  ),
                                  subtitle: Text(data['detail'] ?? '-'),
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
                            'เพิ่มสายรถ',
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
