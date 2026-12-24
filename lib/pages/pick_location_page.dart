import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:polyline_codec/polyline_codec.dart';

class PickLocationPage extends StatefulWidget {
  final List<LatLng>? initialWaypoints;
  final LatLng? initialStart;
  final LatLng? initialEnd;
  final String? initialPolyline;
  final String? initialColor;
  final bool singlePointMode;

  const PickLocationPage({
    super.key,
    this.initialWaypoints,
    this.initialStart,
    this.initialEnd,
    this.initialPolyline,
    this.initialColor,
    this.singlePointMode = false,
  });

  @override
  State<PickLocationPage> createState() => _PickLocationPageState();
}

class _PickLocationPageState extends State<PickLocationPage> {
  final TextEditingController _coordController = TextEditingController();
  GoogleMapController? _mapController;

  List<LatLng> _oldWaypoints = [];
  List<LatLng> _newWaypoints = [];
  LatLng? _start;
  LatLng? _end;
  LatLng? _singlePointOld;
  LatLng? _singlePointNew;
  String? _polylineEncoded;

  bool _showPolyline = true;
  bool get _canConfirm => _polylineEncoded != null;

  Color _polylineColor = Colors.blueAccent;
  MapType _currentMapType = MapType.normal;
  final Set<Polyline> _polylines = {};

  bool _showClear = false;
  bool _isGeneratingRoute = false;

  final LatLngBounds koratBounds = LatLngBounds(
    southwest: LatLng(14.8, 101.8),
    northeast: LatLng(15.2, 102.3),
  );

  @override
  void initState() {
    super.initState();
    _oldWaypoints = widget.initialWaypoints != null
        ? List.from(widget.initialWaypoints!)
        : [];
    _newWaypoints = [];
    _start = widget.initialStart;
    _end = widget.initialEnd;

    _coordController.addListener(() {
      setState(() {
        _showClear = _coordController.text.isNotEmpty;
      });
    });

    if (widget.singlePointMode && _oldWaypoints.isNotEmpty) {
      _singlePointOld = _oldWaypoints.first;
    }
    // ถ้ามี polyline เดิมให้แสดง
    if (widget.initialPolyline != null && widget.initialPolyline!.isNotEmpty) {
      _polylineEncoded = widget.initialPolyline;

      _polylineColor = widget.initialColor != null
          ? Color(int.parse(widget.initialColor!.replaceAll('#', '0xFF')))
          : Colors.blueAccent;

      final coordinates = PolylineCodec.decode(_polylineEncoded!);
      final latlngs = coordinates
          .map((c) => LatLng(c[0].toDouble(), c[1].toDouble()))
          .toList();
      _polylines.clear();
      _polylines.add(
        Polyline(
          polylineId: const PolylineId('route'),
          points: latlngs,
          color: _polylineColor,
          width: 5,
        ),
      );
    }
  }

  Future<void> _generatePolylineFromApi() async {
    if (_start == null || _end == null || _isGeneratingRoute) return;

    setState(() => _isGeneratingRoute = true);
    try {
      // The Routes API key lives on the server (Cloud Function secret),
      // never in the client app.
      final callable = FirebaseFunctions.instance.httpsCallable(
        'getRoutePolyline',
      );
      final result = await callable.call(<String, dynamic>{
        'origin': {
          'latitude': _start!.latitude,
          'longitude': _start!.longitude,
        },
        'destination': {
          'latitude': _end!.latitude,
          'longitude': _end!.longitude,
        },
        'intermediates': [..._oldWaypoints, ..._newWaypoints]
            .map((p) => {'latitude': p.latitude, 'longitude': p.longitude})
            .toList(),
      });

      final data = result.data;
      final encoded = data is Map ? data['encodedPolyline'] as String? : null;
      if (encoded == null || encoded.isEmpty) {
        throw Exception('ไม่พบเส้นทางระหว่างจุดที่เลือก');
      }

      final polylineLatLngs = PolylineCodec.decode(
        encoded,
      ).map((c) => LatLng(c[0].toDouble(), c[1].toDouble())).toList();
      if (polylineLatLngs.isEmpty) {
        throw Exception('ไม่พบเส้นทางระหว่างจุดที่เลือก');
      }

      if (!mounted) return;
      setState(() {
        _polylineEncoded = encoded;
        _polylines.clear();
        _polylines.add(
          Polyline(
            polylineId: const PolylineId('route'),
            points: polylineLatLngs,
            color: _polylineColor,
            width: 5,
          ),
        );
      });
    } catch (e) {
      if (!mounted) return;
      final message = e is FirebaseFunctionsException
          ? (e.message ?? 'สร้างเส้นทางไม่สำเร็จ')
          : 'สร้างเส้นทางไม่สำเร็จ';
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    } finally {
      if (mounted) setState(() => _isGeneratingRoute = false);
    }
  }

  void _toggleMapType() {
    setState(() {
      _currentMapType = _currentMapType == MapType.normal
          ? MapType.hybrid
          : MapType.normal;
    });
  }

  void _onMapTap(LatLng position) {
    LatLng roundLatLng(LatLng p) => LatLng(
      double.parse(p.latitude.toStringAsFixed(6)),
      double.parse(p.longitude.toStringAsFixed(6)),
    );

    setState(() {
      if (widget.singlePointMode) {
        _singlePointNew = roundLatLng(position);
      } else {
        _newWaypoints.add(roundLatLng(position));
      }
    });
  }

  void _onConfirm() {
    if (widget.singlePointMode) {
      Navigator.of(context).pop([_singlePointNew!]);
    } else {
      final allWaypoints = [..._oldWaypoints, ..._newWaypoints];
      Navigator.of(context).pop({
        'start': _start,
        'end': _end,
        'waypoints': allWaypoints,
        'polyline': _polylineEncoded,
      });
    }
  }

  Set<Marker> _buildMarkers() {
    final markers = <Marker>{};

    if (widget.singlePointMode) {
      if (_singlePointOld != null) {
        markers.add(
          Marker(
            markerId: const MarkerId('old'),
            position: _singlePointOld!,
            infoWindow: const InfoWindow(title: 'ตำแหน่งเดิม'),
            icon: BitmapDescriptor.defaultMarkerWithHue(
              BitmapDescriptor.hueAzure,
            ),
          ),
        );
      }
      if (_singlePointNew != null) {
        markers.add(
          Marker(
            markerId: const MarkerId('new'),
            position: _singlePointNew!,
            infoWindow: const InfoWindow(title: 'ตำแหน่งใหม่'),
            icon: BitmapDescriptor.defaultMarkerWithHue(
              BitmapDescriptor.hueOrange,
            ),
          ),
        );
      }
    } else {
      if (_start != null) {
        markers.add(
          Marker(
            markerId: const MarkerId('start'),
            position: _start!,
            infoWindow: const InfoWindow(title: 'Start'),
            icon: BitmapDescriptor.defaultMarkerWithHue(
              BitmapDescriptor.hueGreen,
            ),
          ),
        );
      }
      if (_end != null) {
        markers.add(
          Marker(
            markerId: const MarkerId('end'),
            position: _end!,
            infoWindow: const InfoWindow(title: 'End'),
            icon: BitmapDescriptor.defaultMarkerWithHue(
              BitmapDescriptor.hueRed,
            ),
          ),
        );
      }

      for (var i = 0; i < _oldWaypoints.length; i++) {
        markers.add(
          Marker(
            markerId: MarkerId('old_wp$i'),
            position: _oldWaypoints[i],
            infoWindow: InfoWindow(title: 'Waypoint ${i + 1}'),
            icon: BitmapDescriptor.defaultMarkerWithHue(
              BitmapDescriptor.hueAzure,
            ),
            onTap: () async {
              if (await _showConfirmDialog(
                title: 'ยืนยันการลบ',
                message: 'ต้องการลบ Waypoint ${i + 1} หรือไม่?',
              )) {
                setState(() => _oldWaypoints.removeAt(i));
              }
            },
          ),
        );
      }

      for (var i = 0; i < _newWaypoints.length; i++) {
        final index = i + _oldWaypoints.length;
        markers.add(
          Marker(
            markerId: MarkerId('new_wp$i'),
            position: _newWaypoints[i],
            infoWindow: InfoWindow(title: 'Waypoint ${index + 1}'),
            icon: BitmapDescriptor.defaultMarkerWithHue(
              BitmapDescriptor.hueOrange,
            ),
            onTap: () async {
              if (await _showConfirmDialog(
                title: 'ยืนยันการลบ',
                message: 'ต้องการลบ Waypoint ${index + 1} หรือไม่?',
              )) {
                setState(() => _newWaypoints.removeAt(i));
              }
            },
          ),
        );
      }
    }

    return markers;
  }

  Future<bool> _showConfirmDialog({
    required String title,
    required String message,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('ยกเลิก'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('ยืนยัน'),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  void _goToCoordinates() {
    final text = _coordController.text.trim();
    if (text.isEmpty) return;

    try {
      final parts = text.split(',');
      if (parts.length != 2) throw Exception();
      final lat = double.parse(parts[0]);
      final lng = double.parse(parts[1]);
      final target = LatLng(lat, lng);

      _mapController?.animateCamera(CameraUpdate.newLatLngZoom(target, 18));
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('รูปแบบพิกัดไม่ถูกต้อง เช่น 14.8586, 102.1908'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomHeight = widget.singlePointMode
        ? 60.0 + MediaQuery.of(context).padding.bottom
        : 340.0 + MediaQuery.of(context).padding.bottom;

    return Scaffold(
      appBar: AppBar(
        title: const Text('เลือกตำแหน่งบนแผนที่'),
        centerTitle: true,
        backgroundColor: Theme.of(context).colorScheme.surface,
        scrolledUnderElevation: 0,
      ),
      resizeToAvoidBottomInset: false,
      body: Stack(
        children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            bottom: bottomHeight,
            child: GoogleMap(
              initialCameraPosition: CameraPosition(
                target: widget.singlePointMode
                    ? (_singlePointOld ?? const LatLng(14.979, 102.090))
                    : (_start ?? const LatLng(14.979, 102.090)),
                zoom: 15,
              ),
              onTap: _onMapTap,
              onMapCreated: (controller) => _mapController = controller,
              mapType: _currentMapType,
              markers: _buildMarkers(),
              polylines: _showPolyline ? _polylines : {},
              minMaxZoomPreference: const MinMaxZoomPreference(8.2, 25),
              cameraTargetBounds: CameraTargetBounds(koratBounds),
              mapToolbarEnabled: false,
              zoomControlsEnabled: false,
            ),
          ),

          /// ช่องพิมพ์พิกัด
          Positioned(
            top: 10,
            left: 12,
            right: 90,
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _coordController,
                    autofocus: false,
                    decoration: InputDecoration(
                      hintText: 'พิมพ์พิกัด เช่น 14.85, 102.12',
                      filled: true,
                      fillColor: Colors.white,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 8,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                      suffixIcon: _showClear
                          ? IconButton(
                              icon: const Icon(Icons.clear),
                              onPressed: () => _coordController.clear(),
                            )
                          : null,
                    ),
                    onSubmitted: (_) => _goToCoordinates(),
                  ),
                ),
              ],
            ),
          ),

          if (_polylineEncoded != null)
            Positioned(
              top: 80,
              right: 16,
              child: FloatingActionButton(
                elevation: 1,
                mini: true,
                backgroundColor: Colors.white,
                onPressed: () => setState(() => _showPolyline = !_showPolyline),
                child: Icon(
                  _showPolyline ? Icons.visibility : Icons.visibility_off,
                  color: Colors.black87,
                ),
              ),
            ),
          Positioned(
            top: 16,
            right: 16,
            child: FloatingActionButton(
              elevation: 1,
              mini: true,
              backgroundColor: _currentMapType == MapType.normal
                  ? Colors.white
                  : Theme.of(context).colorScheme.primaryContainer,
              onPressed: _toggleMapType,
              child: const Icon(Icons.layers, color: Colors.black87),
            ),
          ),
          if (widget.singlePointMode)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: _buildSinglePointBottomSheet(),
            ),
          if (!widget.singlePointMode)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: _buildMultiPointBottomSheet(),
            ),
        ],
      ),
    );
  }

  Widget _buildSinglePointBottomSheet() {
    return Container(
      color: Theme.of(context).colorScheme.surface,
      padding: EdgeInsets.fromLTRB(
        16,
        12,
        16,
        6 + MediaQuery.of(context).padding.bottom,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_singlePointOld != null)
                  Text(
                    'ตำแหน่งเดิม: ${_singlePointOld!.latitude}, ${_singlePointOld!.longitude}',
                    style: TextStyle(fontSize: 17, color: Colors.grey.shade800),
                  ),
                if (_singlePointNew != null)
                  Text(
                    'ตำแหน่งใหม่: ${_singlePointNew!.latitude}, ${_singlePointNew!.longitude}',
                    style: const TextStyle(
                      fontSize: 17,
                      color: Colors.orange,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
              ],
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.primaryFixedDim,
              foregroundColor: Colors.grey.shade900,
            ),
            onPressed: _singlePointNew != null ? _onConfirm : null,
            child: const Text('ยืนยัน'),
          ),
        ],
      ),
    );
  }

  Widget _buildMultiPointBottomSheet() {
    return Container(
      color: Theme.of(context).colorScheme.surface,
      padding: EdgeInsets.fromLTRB(
        16,
        8,
        16,
        4 + MediaQuery.of(context).padding.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.lightGreen,
                  foregroundColor: Colors.grey.shade900,
                ),
                onPressed:
                    (_oldWaypoints.isNotEmpty || _newWaypoints.isNotEmpty)
                    ? () async {
                        final allWaypoints = [
                          ..._oldWaypoints,
                          ..._newWaypoints,
                        ];
                        if (allWaypoints.isEmpty) return;
                        final confirm = await _showConfirmDialog(
                          title: 'ยืนยันการตั้ง Start',
                          message: 'คุณต้องการตั้ง Start หรือไม่?',
                        );
                        if (!confirm) return;
                        setState(() {
                          _start = allWaypoints.first;
                          if (_oldWaypoints.isNotEmpty) {
                            _oldWaypoints.removeAt(0);
                          } else {
                            _newWaypoints.removeAt(0);
                          }
                        });
                      }
                    : null,
                child: const Text('ตั้ง Start'),
              ),
              const SizedBox(width: 8),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.redAccent,
                  foregroundColor: Colors.grey.shade900,
                ),
                onPressed:
                    (_oldWaypoints.isNotEmpty || _newWaypoints.isNotEmpty)
                    ? () async {
                        final allWaypoints = [
                          ..._oldWaypoints,
                          ..._newWaypoints,
                        ];
                        if (allWaypoints.isEmpty) return;
                        final confirm = await _showConfirmDialog(
                          title: 'ยืนยันการตั้ง End',
                          message: 'คุณต้องการตั้ง End หรือไม่?',
                        );
                        if (!confirm) return;
                        setState(() {
                          _end = allWaypoints.last;
                          if (_newWaypoints.isNotEmpty) {
                            _newWaypoints.removeLast();
                          } else {
                            _oldWaypoints.removeLast();
                          }
                        });
                      }
                    : null,
                child: const Text('ตั้ง End'),
              ),
            ],
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.blueAccent,
                  foregroundColor: Colors.white,
                ),
                onPressed:
                    (_start != null && _end != null && !_isGeneratingRoute)
                    ? () async {
                        final confirm = await _showConfirmDialog(
                          title: 'สร้างเส้นทาง',
                          message:
                              'ต้องการสร้างเส้นทางจาก Start ถึง End หรือไม่?',
                        );
                        if (!confirm) return;
                        await _generatePolylineFromApi();
                      }
                    : null,
                child: _isGeneratingRoute
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text('สร้างเส้นทาง'),
              ),
              const SizedBox(width: 8),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Theme.of(
                    context,
                  ).colorScheme.primaryFixedDim,
                  foregroundColor: Colors.grey.shade900,
                ),
                onPressed: _canConfirm ? _onConfirm : null,
                child: const Text('ยืนยัน'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 220,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(30),
              child: Container(
                color: Theme.of(context).colorScheme.surfaceDim,
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.symmetric(
                    vertical: 4,
                    horizontal: 4,
                  ),
                  children: [
                    // Start
                    if (_start != null)
                      Container(
                        margin: const EdgeInsets.symmetric(vertical: 2),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.surface,
                          borderRadius: BorderRadius.circular(30),
                        ),
                        child: ListTile(
                          title: const Text(
                            'Start',
                            style: TextStyle(color: Colors.green),
                          ),
                          subtitle: Text(
                            'Lat: ${_start!.latitude}, Lng: ${_start!.longitude}',
                          ),
                          trailing: IconButton(
                            icon: Icon(
                              Icons.delete,
                              color: Colors.grey.shade800,
                            ),
                            onPressed: () async {
                              final confirm = await _showConfirmDialog(
                                title: 'ยืนยันการลบ',
                                message: 'ต้องการลบ Start หรือไม่?',
                              );
                              if (confirm) {
                                setState(() {
                                  if (_start != null) {
                                    _newWaypoints.insert(0, _start!);
                                  }
                                  _start = null;
                                });
                              }
                            },
                          ),
                        ),
                      ),

                    // Waypoints เดิม
                    ..._oldWaypoints.asMap().entries.map((e) {
                      final index = e.key;
                      final wp = e.value;
                      return Container(
                        margin: const EdgeInsets.symmetric(vertical: 2),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.surface,
                          borderRadius: BorderRadius.circular(30),
                        ),
                        child: ListTile(
                          title: Text(
                            'Waypoint ${index + 1} (เดิม)',
                            style: const TextStyle(color: Colors.blue),
                          ),
                          subtitle: Text(
                            'Lat: ${wp.latitude.toStringAsFixed(6)}, Lng: ${wp.longitude.toStringAsFixed(6)}',
                          ),
                          trailing: IconButton(
                            icon: Icon(
                              Icons.delete,
                              color: Colors.grey.shade800,
                            ),
                            onPressed: () async {
                              final confirm = await _showConfirmDialog(
                                title: 'ยืนยันการลบ',
                                message:
                                    'ต้องการลบ Waypoint เดิม ${index + 1} หรือไม่?',
                              );
                              if (confirm) {
                                setState(() {
                                  _oldWaypoints.removeAt(index);
                                });
                              }
                            },
                          ),
                        ),
                      );
                    }),
                    // Waypoints ใหม่
                    ..._newWaypoints.asMap().entries.map((e) {
                      final index = e.key + _oldWaypoints.length;
                      final wp = e.value;
                      final isOnlyWaypoints = _oldWaypoints.isEmpty;
                      return Container(
                        margin: const EdgeInsets.symmetric(vertical: 2),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.surface,
                          borderRadius: BorderRadius.circular(30),
                        ),
                        child: ListTile(
                          title: Text(
                            isOnlyWaypoints
                                ? 'Waypoint ${index + 1}'
                                : 'Waypoint ${index + 1} (ใหม่)',
                            style: const TextStyle(color: Colors.orange),
                          ),
                          subtitle: Text(
                            'Lat: ${wp.latitude.toStringAsFixed(6)}, Lng: ${wp.longitude.toStringAsFixed(6)}',
                          ),
                          trailing: IconButton(
                            icon: Icon(
                              Icons.delete,
                              color: Colors.grey.shade800,
                            ),
                            onPressed: () async {
                              final confirm = await _showConfirmDialog(
                                title: 'ยืนยันการลบ',
                                message: isOnlyWaypoints
                                    ? 'ต้องการลบ Waypoint ${index + 1} หรือไม่?'
                                    : 'ต้องการลบ Waypoint ใหม่ ${index + 1} หรือไม่?',
                              );
                              if (confirm) {
                                setState(() {
                                  _newWaypoints.removeAt(e.key);
                                });
                              }
                            },
                          ),
                        ),
                      );
                    }),
                    // End
                    if (_end != null)
                      Container(
                        margin: const EdgeInsets.symmetric(vertical: 2),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.surface,
                          borderRadius: BorderRadius.circular(30),
                        ),
                        child: ListTile(
                          title: const Text(
                            'End',
                            style: TextStyle(color: Colors.red),
                          ),
                          subtitle: Text(
                            'Lat: ${_end!.latitude.toStringAsFixed(6)}, Lng: ${_end!.longitude.toStringAsFixed(6)}',
                          ),
                          trailing: IconButton(
                            icon: Icon(
                              Icons.delete,
                              color: Colors.grey.shade800,
                            ),
                            onPressed: () async {
                              final confirm = await _showConfirmDialog(
                                title: 'ยืนยันการลบ',
                                message: 'ต้องการลบ End หรือไม่?',
                              );
                              if (confirm) {
                                setState(() {
                                  if (_end != null) _newWaypoints.add(_end!);
                                  _end = null;
                                });
                              }
                            },
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
