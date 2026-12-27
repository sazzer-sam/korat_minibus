import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/services.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:polyline_codec/polyline_codec.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:geolocator/geolocator.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_api_availability/google_api_availability.dart';
import 'package:rxdart/rxdart.dart';

import 'dart:async';
import 'dart:math' as math;

import 'pages/menu.dart';
import 'pages/login_page.dart';
import 'pages/bus_stop_review_page.dart';
import '../auth_state.dart';
import '../auth_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    SystemUiOverlayStyle(
      systemNavigationBarIconBrightness: Brightness.dark,
      systemNavigationBarContrastEnforced: false,
      systemNavigationBarColor: Colors.black,
    ),
  );

  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  await Firebase.initializeApp();
  await _activateAppCheck();
  await FirebaseAuth.instance.setLanguageCode('th');
  runApp(const MyApp());
}

/// Local testing on an emulator / sideloaded APK can pass
/// `--dart-define=APP_CHECK_DEBUG=true` to use the App Check debug provider.
/// Register the printed debug token in Firebase Console (App Check → Apps →
/// Manage debug tokens) or via the App Check REST API. Production builds use
/// Play Integrity by default.
const bool _useAppCheckDebug = bool.fromEnvironment('APP_CHECK_DEBUG');

Future<void> _activateAppCheck() async {
  try {
    await FirebaseAppCheck.instance.activate(
      providerAndroid: (kDebugMode || _useAppCheckDebug)
          ? const AndroidDebugProvider()
          : const AndroidPlayIntegrityProvider(),
    );
  } catch (e) {
    debugPrint('App Check activation failed: $e');
  }
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Korat Minibus',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.orange),
        textTheme: GoogleFonts.kanitTextTheme(),
        splashColor: Colors.orangeAccent..withAlpha(77),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color.fromARGB(255, 133, 84, 20),
            foregroundColor: Colors.white,
          ),
        ),
      ),
      home: const MyHomePage(title: 'Explore'),
      initialRoute: '/',
      routes: {
        '/login': (context) => const LoginPage(),
        '/menu': (context) {
          final user = FirebaseAuth.instance.currentUser;
          return user == null ? const LoginPage() : MenuPage(user: user);
        },
      },
    );
  }
}

class MyHomePage extends StatefulWidget {
  const MyHomePage({super.key, required this.title});

  final String title;

  @override
  State<MyHomePage> createState() => _MyHomePageState();
}

class _MyHomePageState extends State<MyHomePage>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  final FocusNode _searchFocusNode = FocusNode();
  final SearchController _searchController = SearchController();
  final AuthService _authService = AuthService();

  GoogleMapController? mapController;

  late TabController _tabController;

  Set<Polyline> polylines = {};

  /// Stream
  StreamSubscription<ServiceStatus>? _serviceStatusStreamSubscription;
  StreamSubscription<Position>? _positionStream;
  Stream<Set<Marker>>? _markersStream;
  final _selectedMarkerController = StreamController<String?>.broadcast();

  bool isLoggedIn = false;
  bool _showLocationLoading = false;
  bool _isLocationAvailable = false;
  bool _isLocationServiceEnabled = false;
  bool _markersVisible = true;
  bool _isShowingRoute = false;

  MapType _currentMapType = MapType.normal;

  Color? _currentRouteColor;

  final List<Tab> _tabs = const [
    Tab(text: 'สถานที่ '),
    Tab(text: 'สายรถ'),
    Tab(text: 'ป้ายรถ'),
  ];

  final LatLng _defaultLocation = const LatLng(
    14.979,
    102.090,
  ); // จุดเริ่มต้น (เมืองโคราช)

  final LatLngBounds koratBounds = LatLngBounds(
    southwest: LatLng(14.8, 101.8), // ล่างซ้าย
    northeast: LatLng(15.2, 102.3), // บนขวา
  );

  static const double markerZoomThreshold = 11.7;

  LatLng _mapCenter = const LatLng(14.979, 102.090);
  double _mapZoom = 14.0;
  double _mapBearing = 0.0;

  LatLng? _currentPosition;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _tabs.length, vsync: this);

    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      _authService.loadUserProfile(user);
    }

    _loadMarkerIcons().then((_) {
      setState(() {
        _markersStream = _createMarkersStream().asBroadcastStream();
      });

      WidgetsBinding.instance.addPostFrameCallback((_) {
        _initAfterBuild();
      });
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _serviceStatusStreamSubscription?.cancel();
    _selectedMarkerController.close();
    _positionStream?.cancel();
    _searchController.dispose();
    _searchFocusNode.dispose();
    _tabController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _positionStream?.pause();
      _serviceStatusStreamSubscription?.pause();
    } else if (state == AppLifecycleState.resumed) {
      _positionStream?.resume();
      _serviceStatusStreamSubscription?.resume();
    }
  }

  Future<void> _initAfterBuild() async {
    try {
      // เช็คว่า Play Services พร้อมหรือไม่
      final availability = await GoogleApiAvailability.instance
          .checkGooglePlayServicesAvailability();

      if (availability != GooglePlayServicesAvailability.success) {
        debugPrint('Play Services ไม่พร้อม: $availability');

        // แสดง dialog ให้ผู้ใช้แก้ไข
        if (mounted) {
          _showPlayServicesDialog();
        }
        return;
      }
    } catch (e) {
      debugPrint('Error: $e');
    }
  }

  void _showPlayServicesDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        title: const Text("ต้องใช้ Google Play Services"),
        content: const Text(
          "แอปต้องการ Google Play Services เพื่อแสดงแผนที่\n"
          "กรุณาติดตั้งหรืออัปเดตผ่าน Play Store",
        ),
        actions: [
          TextButton(
            onPressed: () {
              GoogleApiAvailability.instance.makeGooglePlayServicesAvailable();
              Navigator.pop(context);
            },
            child: const Text("ติดตั้ง/อัปเดต"),
          ),
        ],
      ),
    );
  }

  void _startLocationStream() {
    _positionStream =
        Geolocator.getPositionStream(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.bestForNavigation,
            distanceFilter: 1, // อัปเดตทุก 1 เมตร
          ),
        ).listen((position) {
          LatLng newPosition = LatLng(position.latitude, position.longitude);

          if (!_isWithinBounds(newPosition, koratBounds)) {
            // อยู่นอกพื้นที่ ให้หยุดสตรีมและแจ้งผู้ใช้
            _positionStream?.cancel();
            _positionStream = null;

            setState(() {
              _currentPosition = null;
              _isLocationAvailable = false;
            });

            _mapMove(_defaultLocation, 14.0);
            _showErrorToast(
              "คุณอยู่นอกพื้นที่ให้บริการ ระบบพาไปยังจุดเริ่มต้น",
            );
            return;
          }

          // ถ้าอยู่ใน bounds
          setState(() {
            _currentPosition = newPosition;
          });
        });
  }

  // ขอสิทธิ์เข้าถึงตำแหน่ง
  Future<bool> _requestLocationPermission() async {
    try {
      LocationPermission permission = await Geolocator.checkPermission();

      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          setState(() {
            _currentPosition = null;
            _isLocationAvailable = false;
          });
          _mapMove(_defaultLocation, 14.0);
          _showErrorToast("สิทธิ์การเข้าถึงตำแหน่งถูกปฏิเสธ");
          return false;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        setState(() {
          _currentPosition = null;
          _isLocationAvailable = false;
        });
        _mapMove(_defaultLocation, 14.0);
        _showLocationPermissionDeniedDialog();
        return false;
      }

      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      setState(() {
        _isLocationServiceEnabled = serviceEnabled;
      });

      if (!serviceEnabled) {
        setState(() {
          _currentPosition = null;
          _isLocationAvailable = false;
        });
        _mapMove(_defaultLocation, 14.0);
        _showErrorToast("กรุณาเปิดตำแหน่ง");
        return false;
      }
      await _getCurrentLocation();
      return _currentPosition != null;
    } catch (e) {
      setState(() {
        _currentPosition = null;
        _isLocationAvailable = false;
      });
      _mapMove(_defaultLocation, 14.0);
      _showErrorToast("ไม่สามารถตรวจสอบสิทธิ์การเข้าถึงตำแหน่งได้");
      return false;
    }
  }

  // เริ่มต้นตรวจสอบตำแหน่งและสตรีมแบบเรียลไทม์
  Future<void> _getCurrentLocation() async {
    if (!mounted) return;

    try {
      // ตรวจสอบว่า service เปิดอยู่
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      setState(() {
        _isLocationServiceEnabled = serviceEnabled;
      });

      if (!serviceEnabled) {
        setState(() {
          _currentPosition = null;
          _isLocationAvailable = false;
          _showLocationLoading = false;
        });
        _showErrorToast("กรุณาเปิดตำแหน่ง");
        return;
      }

      // ดึงตำแหน่งปัจจุบัน
      Position position =
          await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.high,
              timeLimit: Duration(seconds: 10),
            ),
          ).timeout(
            const Duration(seconds: 15),
            onTimeout: () {
              throw TimeoutException('Location request timed out');
            },
          );

      if (!mounted) return;

      LatLng currentLatLng = LatLng(position.latitude, position.longitude);

      // ตรวจสอบ bounds
      if (!_isWithinBounds(currentLatLng, koratBounds)) {
        setState(() {
          _currentPosition = null;
          _isLocationAvailable = false;
          _showLocationLoading = false;
        });

        // ปิดการสตรีมตำแหน่งถ้ามี
        _positionStream?.cancel();
        _positionStream = null;

        // ย้ายไปตำแหน่งเริ่มต้น
        _mapMove(_defaultLocation, 14.0);

        _showErrorToast("คุณอยู่นอกพื้นที่ให้บริการ");
        return;
      }

      // ถ้าอยู่ใน bounds
      setState(() {
        _currentPosition = currentLatLng;
        _isLocationAvailable = true;
        _showLocationLoading = false;
      });

      // เริ่มสตรีมตำแหน่งและตรวจสอบ service status
      if (_positionStream == null) {
        _startLocationStream();
      }
      _startServiceStatusMonitoring();
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _currentPosition = null;
        _isLocationAvailable = false;
      });
      _mapMove(_defaultLocation, 14.0);

      if (e is TimeoutException) {
        _showErrorToast("การเข้าถึงตำแหน่งใช้เวลานานเกินไป");
      }
    }
  }

  // ฟังก์ชันช่วยตรวจสอบ bounds
  bool _isWithinBounds(LatLng point, LatLngBounds bounds) {
    return point.latitude >= bounds.southwest.latitude &&
        point.latitude <= bounds.northeast.latitude &&
        point.longitude >= bounds.southwest.longitude &&
        point.longitude <= bounds.northeast.longitude;
  }

  void _startServiceStatusMonitoring() {
    _serviceStatusStreamSubscription?.cancel();

    _serviceStatusStreamSubscription = Geolocator.getServiceStatusStream()
        .listen(
          (ServiceStatus status) async {
            if (!mounted) return;

            bool isEnabled = status == ServiceStatus.enabled;

            setState(() {
              _isLocationServiceEnabled = isEnabled;
            });

            if (!isEnabled) {
              setState(() {
                _isLocationAvailable = false;
                _currentPosition = null;
              });
              _mapMove(_defaultLocation, 14.0);
              _showErrorToast("บริการตำแหน่งถูกปิด");
            } else {
              _getCurrentLocation();
            }
          },
          onError: (error) {
            debugPrint('Service status stream error: $error');
          },
          cancelOnError: false,
        );
  }

  // ฟังก์ชันแอนิเมชันการย้ายแผนที่
  Future<void> _mapMove(
    LatLng destLocation,
    double destZoom, {
    bool resetBearing = false,
  }) async {
    if (!mounted || mapController == null) return;

    final bearing = resetBearing ? 0.0 : _mapBearing;
    await mapController!.animateCamera(
      CameraUpdate.newCameraPosition(
        CameraPosition(target: destLocation, zoom: destZoom, bearing: bearing),
      ),
    );
  }

  // แสดงข้อความแจ้งเตือน
  void _showErrorToast(String message) {
    if (!mounted) return;

    Fluttertoast.showToast(
      msg: message,
      backgroundColor: const Color.fromARGB(188, 56, 56, 56),
      toastLength: Toast.LENGTH_LONG,
      gravity: ToastGravity.BOTTOM,
      textColor: Colors.white,
      fontSize: 16.0,
    );
  }

  // กล่องแจ้งเตือนไม่ได้รับอนุญาติเข้าถึงตำแหน่ง
  void _showLocationPermissionDeniedDialog() {
    if (!mounted) return;

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('ไม่ได้รับอนุญาตให้เข้าถึงตำแหน่ง'),
        content: const Text('กรุณาเปิดสิทธิ์การเข้าถึงตำแหน่งในการตั้งค่าแอป'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('ปิด'),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(context).pop();
              Geolocator.openAppSettings();
            },
            child: const Text('เปิดการตั้งค่า'),
          ),
        ],
      ),
    );
  }

  String? _selectedMarkerId;

  BitmapDescriptor? _placeIcon;
  BitmapDescriptor? _busIcon;
  BitmapDescriptor? _placeIconLarge;
  BitmapDescriptor? _busIconLarge;

  Future<void> _loadMarkerIcons() async {
    _placeIcon = await BitmapDescriptor.asset(
      const ImageConfiguration(size: Size(32, 32)),
      'assets/icons/place.png',
    );
    _busIcon = await BitmapDescriptor.asset(
      const ImageConfiguration(size: Size(32, 32)),
      'assets/icons/bus_stop.png',
    );

    // โหลด icon ขนาดใหญ่สำหรับ marker ที่ถูกเลือก
    _placeIconLarge = await BitmapDescriptor.asset(
      const ImageConfiguration(size: Size(46, 46)),
      'assets/icons/place_border.png',
    );
    _busIconLarge = await BitmapDescriptor.asset(
      const ImageConfiguration(size: Size(46, 46)),
      'assets/icons/bus_stop_border.png',
    );

    debugPrint('Marker icons loaded successfully');
  }

  Stream<Set<Marker>> _createMarkersStream() {
    final placeStream = FirebaseFirestore.instance
        .collection('Place')
        .snapshots();
    final busStream = FirebaseFirestore.instance
        .collection('BusStop')
        .snapshots();

    return Rx.combineLatest3<
      QuerySnapshot,
      QuerySnapshot,
      String?,
      Set<Marker>
    >(
      placeStream,
      busStream,
      _selectedMarkerController.stream.startWith(null),
      (placeSnap, busSnap, selectedMarkerId) {
        final Set<Marker> allMarkers = {};

        for (var doc in placeSnap.docs) {
          final data = doc.data() as Map<String, dynamic>;
          final location = data['location'] as GeoPoint?;
          if (location == null) continue;

          final markerId = 'place_${doc.id}';
          final isSelected = selectedMarkerId == markerId;

          allMarkers.add(
            Marker(
              markerId: MarkerId(markerId),
              position: LatLng(location.latitude, location.longitude),
              icon: isSelected ? _placeIconLarge! : _placeIcon!,
              anchor: const Offset(0.5, 1),
              zIndexInt: isSelected ? 1000 : 0,
              onTap: isSelected
                  ? null
                  : () => _handlePlaceMarkerTap(data, doc.id, markerId),
            ),
          );
        }

        for (var doc in busSnap.docs) {
          final data = doc.data() as Map<String, dynamic>;
          final location = data['location'] as GeoPoint?;
          if (location == null) continue;

          final markerId = 'bus_${doc.id}';
          final isSelected = selectedMarkerId == markerId;

          allMarkers.add(
            Marker(
              markerId: MarkerId(markerId),
              position: LatLng(location.latitude, location.longitude),
              icon: isSelected ? _busIconLarge! : _busIcon!,
              anchor: const Offset(0.5, 1),
              zIndexInt: isSelected ? 1000 : 0,
              onTap: isSelected
                  ? null
                  : () => _handleBusStopMarkerTap(data, doc.id, markerId),
            ),
          );
        }

        return allMarkers;
      },
    );
  }

  bool _isLoadingMarkerData = false;

  void _handlePlaceMarkerTap(
    Map<String, dynamic> data,
    String docId,
    String markerId,
  ) async {
    if (_isLoadingMarkerData) return;

    setState(() {
      _selectedMarkerId = markerId;
      _isLoadingMarkerData = true;
    });
    _selectedMarkerController.add(_selectedMarkerId);

    try {
      List<String> routeIds = List<String>.from(data['routes'] ?? []);
      List<Map<String, dynamic>> routesData = await _fetchRoutesData(routeIds);

      if (!mounted) return;

      showBottomSheet(
        context,
        "Place",
        data['name'] ?? '',
        data['detail'] ?? '',
        routesData,
      );
    } catch (e) {
      debugPrint('Error loading marker data: $e');
      if (mounted) {
        _showErrorToast('ไม่สามารถโหลดข้อมูลได้');
      }
    } finally {
      if (mounted) {
        setState(() => _isLoadingMarkerData = false);
      }
    }
  }

  void _handleBusStopMarkerTap(
    Map<String, dynamic> data,
    String docId,
    String markerId,
  ) async {
    if (_isLoadingMarkerData) return;

    setState(() {
      _selectedMarkerId = markerId;
      _isLoadingMarkerData = true;
    });
    _selectedMarkerController.add(_selectedMarkerId);

    try {
      List<String> routeIds = List<String>.from(data['routes'] ?? []);
      List<Map<String, dynamic>> routesData = await _fetchRoutesData(routeIds);

      if (!mounted) return;

      showBottomSheet(
        context,
        "BusStop",
        data['name'] ?? '',
        data['detail'] ?? '',
        routesData,
        busStopId: docId,
      );
    } catch (e) {
      debugPrint('Error loading bus stop data: $e');
      if (mounted) {
        _showErrorToast('ไม่สามารถโหลดข้อมูลป้ายรถได้');
      }
    } finally {
      if (mounted) {
        setState(() => _isLoadingMarkerData = false);
      }
    }
  }

  // แยก route fetching เป็น function
  Future<List<Map<String, dynamic>>> _fetchRoutesData(
    List<String> routeIds,
  ) async {
    return await Future.wait(
      routeIds.map((routeId) async {
        try {
          final routeDoc = await FirebaseFirestore.instance
              .collection('Route')
              .doc(routeId)
              .get();
          if (routeDoc.exists) {
            final route = routeDoc.data()!;
            return {
              'name': route['name'] ?? routeId,
              'color': hexToColor(route['color'] as String?),
              'data': route,
            };
          } else {
            return {'name': routeId, 'color': Colors.grey, 'data': {}};
          }
        } catch (e) {
          debugPrint('Error fetching route $routeId: $e');
          return {'name': routeId, 'color': Colors.grey, 'data': {}};
        }
      }),
    );
  }

  final List<LatLng> polylinePoints = [];

  void showRoute(Map<String, dynamic> routeData, String routeId) {
    final encoded = routeData['polyline'] as String?;
    if (encoded == null || encoded.isEmpty) return;

    polylinePoints.clear();
    polylinePoints.addAll(
      PolylineCodec.decode(
        encoded,
      ).map((c) => LatLng(c[0].toDouble(), c[1].toDouble())),
    );

    if (polylinePoints.isEmpty) return;

    setState(() {
      polylines.clear();
      polylines.add(
        Polyline(
          polylineId: PolylineId(routeId),
          points: polylinePoints,
          color: _currentRouteColor ?? Colors.grey,
          width: 5,
        ),
      );
      _isShowingRoute = true;

      // ซ่อน marker เริ่มต้น
      _markersVisible = false;
    });

    if (mounted && mapController != null) {
      mapController!.animateCamera(
        CameraUpdate.newLatLngBounds(_boundsFromLatLngList(polylinePoints), 50),
      );
    }
  }

  // ฟังก์ชันช่วยสร้าง LatLngBounds จาก list
  LatLngBounds _boundsFromLatLngList(List<LatLng> list) {
    if (list.isEmpty) throw ArgumentError('List is empty');

    double minLat = list.first.latitude, maxLat = list.first.latitude;
    double minLng = list.first.longitude, maxLng = list.first.longitude;

    for (var p in list) {
      minLat = math.min(minLat, p.latitude);
      maxLat = math.max(maxLat, p.latitude);
      minLng = math.min(minLng, p.longitude);
      maxLng = math.max(maxLng, p.longitude);
    }

    return LatLngBounds(
      southwest: LatLng(minLat, minLng),
      northeast: LatLng(maxLat, maxLng),
    );
  }

  Widget checkLogin(BuildContext context, TextEditingController controller) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        final user = snapshot.data;

        // ถ้ามี text ใน controller ให้แสดงปุ่ม clear
        if (controller.text.isNotEmpty) {
          return IconButton(
            icon: const Icon(Icons.clear),
            onPressed: () {
              controller.clear();
              hideBottomSheet(context);
            },
          );
        }
        // ถ้ามีผู้ใช้ login อยู่
        else if (user != null) {
          return ValueListenableBuilder<String>(
            valueListenable: AuthState.photoUrl,
            builder: (context, photoUrl, _) {
              final imageProvider = photoUrl.isNotEmpty
                  ? NetworkImage(photoUrl)
                  : const AssetImage('assets/default_profile.png')
                        as ImageProvider;

              return Material(
                shape: const CircleBorder(),
                color: Colors.grey.shade200,
                child: SizedBox(
                  width: 40,
                  height: 40,
                  child: IconButton(
                    padding: EdgeInsets.zero,
                    icon: CircleAvatar(
                      radius: 20,
                      backgroundImage: imageProvider,
                    ),
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) =>
                              MenuPage(user: user), // ส่ง user ไปหน้าเมนู
                        ),
                      );
                    },
                  ),
                ),
              );
            },
          );
        }
        // ถ้ายังไม่ login ให้แสดงปุ่มล็อกอิน
        else {
          return SizedBox(
            width: 70,
            height: 40,
            child: TextButton(
              style: TextButton.styleFrom(
                backgroundColor: Colors.orangeAccent,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (context) => const LoginPage()),
                );
              },
              child: Text(
                'ล็อกอิน',
                style: TextStyle(
                  color: Colors.grey.shade800,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          );
        }
      },
    );
  }

  void _toggleMapType() {
    setState(() {
      _currentMapType = _currentMapType == MapType.normal
          ? MapType.hybrid
          : MapType.normal;
    });
  }

  @override
  Widget build(BuildContext context) {
    final SystemUiOverlayStyle currentUiOverlayStyle =
        _currentMapType == MapType.hybrid
        ? const SystemUiOverlayStyle(
            statusBarIconBrightness: Brightness.light,
            systemNavigationBarIconBrightness: Brightness.light,
            systemNavigationBarColor: Colors.black,
          )
        : const SystemUiOverlayStyle(
            statusBarIconBrightness: Brightness.dark,
            systemNavigationBarIconBrightness: Brightness.dark,
            systemNavigationBarColor: Colors.white,
          );

    return PopScope(
      canPop: !_showBottomSheet, // ถ้ามี bottom sheet เปิดอยู่ จะไม่ปิดหน้า
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && _showBottomSheet) {
          hideBottomSheet(context); // เรียกฟังก์ชันซ่อน bottom sheet
        }
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: currentUiOverlayStyle,
        child: Scaffold(
          resizeToAvoidBottomInset: false,
          body: Stack(
            children: [
              // Google Map
              StreamBuilder<Set<Marker>>(
                stream: _markersStream,
                builder: (context, snapshot) {
                  final markers = (_markersVisible && snapshot.hasData)
                      ? snapshot.data!
                      : <Marker>{};

                  return GoogleMap(
                    onMapCreated: (controller) {
                      mapController = controller;
                    },
                    initialCameraPosition: CameraPosition(
                      target: _defaultLocation,
                      zoom: _mapZoom,
                      bearing: _mapBearing,
                    ),
                    onCameraMove: (position) {
                      setState(() {
                        _mapCenter = position.target;
                        _mapZoom = position.zoom;
                        _mapBearing = position.bearing;
                        _markersVisible = !_isShowingRoute
                            ? _mapZoom >= markerZoomThreshold
                            : _mapZoom >= 14.5;
                      });
                    },
                    minMaxZoomPreference: const MinMaxZoomPreference(8.2, 25),
                    cameraTargetBounds: CameraTargetBounds(koratBounds),
                    polylines: polylines,
                    markers: markers,
                    mapType: _currentMapType,
                    myLocationEnabled: _isLocationAvailable,
                    myLocationButtonEnabled: false,
                    mapToolbarEnabled: false,
                    zoomControlsEnabled: false,
                    compassEnabled: false,
                  );
                },
              ),
              // Search Bar
              Positioned(
                top: kToolbarHeight,
                left: 16,
                right: 16,
                child: SearchAnchor(
                  dividerColor: Colors.transparent,
                  searchController: _searchController,
                  viewOnOpen: () => _searchFocusNode.unfocus(),
                  viewOnClose: () {
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      _searchFocusNode.unfocus();
                    });
                  },
                  viewHintText: 'ค้นหา...',
                  builder: (BuildContext context, SearchController controller) {
                    return SearchBar(
                      controller: controller,
                      focusNode: _searchFocusNode,
                      padding: const WidgetStatePropertyAll<EdgeInsets>(
                        EdgeInsets.symmetric(horizontal: 16.0),
                      ),
                      hintText: 'ค้นหา',
                      leading: Image.asset(
                        'assets/icons/korat_minibus_icon.png',
                        width: 30,
                        height: 30,
                      ),
                      trailing: <Widget>[checkLogin(context, controller)],
                      onTap: () => controller.openView(),
                    );
                  },
                  suggestionsBuilder:
                      (BuildContext context, SearchController controller) {
                        final screenHeight = MediaQuery.of(context).size.height;
                        final safeAreaTop = MediaQuery.of(
                          context,
                        ).viewPadding.top;
                        final topOffset = kToolbarHeight + safeAreaTop + 40;

                        return [
                          SizedBox(
                            height: screenHeight - topOffset,
                            child: Material(
                              color: Colors.transparent,
                              child: Column(
                                children: [
                                  TabBar(
                                    controller: _tabController,
                                    tabs: _tabs,
                                    labelStyle: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  Expanded(
                                    child: TabBarView(
                                      controller: _tabController,
                                      children: [
                                        FirestoreListView(
                                          collectionName: 'Place',
                                          emptyMessage: 'ไม่พบสถานที่',
                                          queryText: controller.text,
                                          onTap: (data, docId) async {
                                            // ดึง route IDs จาก Place
                                            List<String> routeIds =
                                                List<String>.from(
                                                  data['routes'] ?? [],
                                                );

                                            List<Map<String, dynamic>>
                                            routesData = await Future.wait(
                                              routeIds.map((routeId) async {
                                                final doc =
                                                    await FirebaseFirestore
                                                        .instance
                                                        .collection('Route')
                                                        .doc(routeId)
                                                        .get();
                                                if (doc.exists) {
                                                  final data = doc.data()!;
                                                  return {
                                                    'name':
                                                        data['name'] ?? routeId,
                                                    'color': hexToColor(
                                                      data['color'] as String?,
                                                    ),
                                                    'data': data,
                                                  };
                                                } else {
                                                  return {
                                                    'name': routeId,
                                                    'color': Colors.grey,
                                                    'data': {},
                                                  };
                                                }
                                              }),
                                            );
                                            // ดึง location
                                            final geoPoint =
                                                data['location'] as GeoPoint?;
                                            if (geoPoint != null) {
                                              final latLng = LatLng(
                                                geoPoint.latitude,
                                                geoPoint.longitude,
                                              );

                                              controller.closeView(
                                                data['name'] ?? '',
                                              );
                                              _mapMove(
                                                latLng,
                                                17.0,
                                                resetBearing: true,
                                              );
                                              if (!context.mounted) return;
                                              showBottomSheet(
                                                context,
                                                "Place",
                                                data['name'] ?? '',
                                                data['detail'] ?? '',
                                                routesData,
                                              );
                                            }
                                          },
                                        ),
                                        FirestoreListView(
                                          collectionName: 'Route',
                                          emptyMessage: 'ไม่พบสายรถ',
                                          queryText: controller.text,
                                          onTap: (data, docId) {
                                            Color routeColor = Colors.grey;
                                            if (data['color'] != null) {
                                              final hex =
                                                  (data['color'] as String)
                                                      .replaceAll('#', '');
                                              final colorHex = hex.length == 6
                                                  ? 'FF$hex'
                                                  : hex;
                                              routeColor = Color(
                                                int.parse(colorHex, radix: 16),
                                              );
                                            }

                                            setState(() {
                                              _currentRouteColor = routeColor;
                                            });

                                            showRoute(data, docId);
                                            controller.closeView(
                                              data['name'] ?? '',
                                            );
                                            showBottomSheet(
                                              context,
                                              "Route",
                                              data['name'] ?? '',
                                              data['detail'] ?? '',
                                              null,
                                            );
                                          },
                                        ),
                                        FirestoreListView(
                                          collectionName: 'BusStop',
                                          emptyMessage: 'ไม่พบป้ายรถ',
                                          queryText: controller.text,
                                          onTap: (data, docId) {
                                            final geoPoint =
                                                data['location'] as GeoPoint?;
                                            if (geoPoint != null) {
                                              final latLng = LatLng(
                                                geoPoint.latitude,
                                                geoPoint.longitude,
                                              );
                                              controller.closeView(
                                                data['name'] ?? '',
                                              );
                                              _mapMove(
                                                latLng,
                                                17.0,
                                                resetBearing: true,
                                              );
                                              showBottomSheet(
                                                context,
                                                "BusStop",
                                                data['name'] ?? '',
                                                '',
                                                null,
                                                busStopId: docId,
                                              );
                                            }
                                          },
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ];
                      },
                ),
              ),
              // Loading Indicator
              if (_showLocationLoading)
                Positioned.fill(
                  child: Container(
                    color: Colors.black26,
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircularProgressIndicator(
                            valueColor: AlwaysStoppedAnimation<Color>(
                              Theme.of(context).primaryColor,
                            ),
                          ),
                          const SizedBox(height: 16),
                          const Text(
                            'กำลังค้นหาตำแหน่ง...',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              // Compass Button
              Positioned(
                top: kToolbarHeight + 80,
                right: 16,
                child: Transform.rotate(
                  alignment: Alignment.center,
                  angle: -_mapBearing * (3.14159265359 / 180),
                  child: FloatingActionButton(
                    heroTag: 'compassBtn',
                    elevation: 1,
                    mini: true,
                    backgroundColor: Colors.white,
                    shape: const CircleBorder(),
                    onPressed: _mapBearing == 0
                        ? null
                        : () {
                            if (mapController != null) {
                              mapController!.animateCamera(
                                CameraUpdate.newCameraPosition(
                                  CameraPosition(
                                    target: _mapCenter,
                                    zoom: _mapZoom,
                                    bearing: 0,
                                  ),
                                ),
                              );
                            }
                          },
                    child: Image.asset(
                      'assets/icons/compass.png',
                      width: 20,
                      height: 20,
                    ),
                  ),
                ),
              ),
              // Map Mode Button
              Positioned(
                top: kToolbarHeight + 140,
                right: 16,
                child: FloatingActionButton(
                  heroTag: 'mapModeBtn',
                  elevation: 1,
                  mini: true,
                  backgroundColor: _currentMapType == MapType.normal
                      ? Colors.white
                      : Theme.of(context).colorScheme.primaryContainer,
                  shape: const CircleBorder(),
                  onPressed: _toggleMapType,
                  child: const Icon(Icons.layers, color: Colors.black87),
                ),
              ),
              // GPS Button
              AnimatedPositioned(
                duration: const Duration(milliseconds: 120),
                curve: Curves.easeOut,
                right: 16,
                bottom:
                    (_showBottomSheet ? _sheetHeight - _sheetPosition : 16) +
                    MediaQuery.of(context).padding.bottom,
                child: GestureDetector(
                  onTap: () async {
                    if (_currentPosition != null) {
                      _mapMove(_currentPosition!, 17.0);
                    } else {
                      bool granted = await _requestLocationPermission();
                      if (granted && _currentPosition != null) {
                        _mapMove(_currentPosition!, 17.0);
                      }
                    }
                  },
                  child: Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: Colors.grey[50],
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.45),
                          blurRadius: 6,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: Icon(
                      !_isLocationAvailable ||
                              !_isLocationServiceEnabled ||
                              _currentPosition == null
                          ? Icons.gps_off_rounded
                          : (_mapCenter.latitude - _currentPosition!.latitude)
                                        .abs() <
                                    0.0001 &&
                                (_mapCenter.longitude -
                                            _currentPosition!.longitude)
                                        .abs() <
                                    0.0001
                          ? Icons.gps_fixed_rounded
                          : Icons.gps_not_fixed_rounded,
                      color:
                          !_isLocationAvailable ||
                              !_isLocationServiceEnabled ||
                              _currentPosition == null
                          ? Colors.red
                          : (_mapCenter.latitude - _currentPosition!.latitude)
                                        .abs() <
                                    0.0001 &&
                                (_mapCenter.longitude -
                                            _currentPosition!.longitude)
                                        .abs() <
                                    0.0001
                          ? Color(0xFF4285F4)
                          : Colors.blueGrey[600],
                    ),
                  ),
                ),
              ),
              if (_showBottomSheet)
                AnimatedPositioned(
                  duration: const Duration(milliseconds: 150),
                  curve: Curves.easeOutCubic,
                  bottom: -_sheetPosition,
                  child: GestureDetector(
                    onPanUpdate: _onSheetDragUpdate,
                    onPanEnd: _onSheetDragEnd,
                    child: Material(
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(24),
                      ),
                      key: _sheetKey,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 250),
                        curve: Curves.easeOut,
                        width: MediaQuery.of(context).size.width,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.surface
                              .withValues(
                                alpha: _sheetPosition > _sheetHeight / 2
                                    ? 0.6
                                    : 1.0,
                              ),
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(24),
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(
                                alpha: _sheetPosition > 70 ? 0.4 : 0.2,
                              ),
                              blurRadius: 20,
                              offset: const Offset(0, -5),
                            ),
                          ],
                        ),

                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxHeight: MediaQuery.of(context).size.height * 0.4,
                          ),
                          child: _buildBottomSheetContent(context),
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

  final GlobalKey _sheetKey = GlobalKey();
  double _sheetHeight = 0;

  bool _showBottomSheet = false;
  String _selectedName = '';
  String _selectedType = '';
  String _selectedDetail = '';
  String _selectedBusStopId = '';
  List<Map<String, dynamic>> _selectedStops = [];
  double _sheetPosition = 0.0;
  Map<String, dynamic> _currentRoute = {};

  void showBottomSheet(
    BuildContext context,
    String type,
    String name,
    String detail,
    List<Map<String, dynamic>>? stops, {
    String? busStopId,
  }) {
    if (type == "BusStop" && busStopId != null) {
      _selectedBusStopId = busStopId;
    }
    if (_selectedType == "Route") {
      _currentRoute = {
        'type': _selectedType,
        'name': _selectedName,
        'detail': _selectedDetail,
        'stops': _selectedStops,
      };
    }
    setState(() {
      _selectedName = name;
      _selectedType = type;
      _selectedDetail = detail;
      _selectedStops = stops ?? [];
      _showBottomSheet = true;
      _sheetPosition = _sheetHeight;
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _updateSheetHeight();
      setState(() {
        _sheetPosition = 0.0;
      });
    });
  }

  void hideBottomSheet(BuildContext context) {
    if (_currentRoute.isNotEmpty) {
      setState(() => _sheetPosition = _sheetHeight);

      Future.delayed(const Duration(milliseconds: 200), () {
        if (!context.mounted) return;
        showBottomSheet(
          context,
          _currentRoute['type'],
          _currentRoute['name'],
          _currentRoute['detail'],
          List<Map<String, dynamic>>.from(_currentRoute['stops']),
        );

        if (mapController != null && polylinePoints.isNotEmpty) {
          mapController!.animateCamera(
            CameraUpdate.newLatLngBounds(
              _boundsFromLatLngList(polylinePoints),
              50,
            ),
          );
        }

        _currentRoute = {};
      });
    } else {
      setState(() {
        polylines.clear();
        _isShowingRoute = false;
        _markersVisible = true;
        _sheetPosition = _sheetHeight;
        _selectedMarkerId = null;
      });

      _selectedMarkerController.add(null);
      _searchController.clear();
      _searchFocusNode.unfocus();

      Future.delayed(const Duration(milliseconds: 150), () {
        if (!mounted) return;
        setState(() {
          _showBottomSheet = false;
          _selectedType = '';
        });
      });
    }
  }

  void _updateSheetHeight() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final context = _sheetKey.currentContext;
      if (context != null) {
        setState(() {
          _sheetHeight = (context.size?.height ?? 0);
        });
      }
    });
  }

  void _onSheetDragUpdate(DragUpdateDetails details) {
    setState(() {
      _sheetPosition += details.delta.dy;
      if (_sheetPosition < 0) _sheetPosition = 0;
      if (_sheetPosition > _sheetHeight) {
        _sheetPosition = _sheetHeight;
      }
    });
  }

  void _onSheetDragEnd(DragEndDetails details) {
    final velocity = details.velocity.pixelsPerSecond.dy;
    if (velocity > 500 || _sheetPosition > _sheetHeight / 2) {
      hideBottomSheet(context);
    } else {
      setState(() => _sheetPosition = 0);
    }
  }

  Widget _buildBottomSheetContent(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(
              child: Container(
                width: 35,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey[600],
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 10),

            // Type + Close
            Row(
              children: [
                if (_selectedType == "BusStop")
                  Image.asset(
                    'assets/icons/bus_stop.png',
                    width: 24,
                    height: 24,
                  )
                else if (_selectedType == "Route")
                  Image.asset('assets/icons/route.png', width: 24, height: 24)
                else
                  Image.asset('assets/icons/place.png', width: 24, height: 24),
                const SizedBox(width: 6),
                Text(
                  _selectedType == "BusStop"
                      ? "ป้ายรถโดยสาร"
                      : _selectedType == "Route"
                      ? "สายรถสองแถว"
                      : "สถานที่",
                  style: const TextStyle(
                    fontWeight: FontWeight.w500,
                    color: Colors.grey,
                  ),
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => hideBottomSheet(context),
                ),
              ],
            ),

            // Header (ชื่อ)
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                _selectedName,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(height: 10),
          ],
        ),

        Flexible(
          child: SingleChildScrollView(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(context).padding.bottom,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Detail
                if (_selectedDetail.isNotEmpty)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(_selectedDetail),
                  ),
                const SizedBox(height: 10),

                // Stops list
                if (_selectedStops.isNotEmpty) _buildStopsList(),

                const SizedBox(height: 10),

                // Reviews (เฉพาะ BusStop)
                if (_selectedType == "BusStop") _buildReviewsSection(context),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStopsList() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          "สายรถที่ผ่าน",
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 4),
        Align(
          alignment: Alignment.centerLeft,
          child: Wrap(
            spacing: 8,
            runSpacing: 4,
            children: _selectedStops.map((route) {
              return GestureDetector(
                onTap: () {
                  _currentRouteColor = route['color'];
                  showRoute(
                    route['data'],
                    route['data']['id'] ?? route['name'],
                  );
                  showBottomSheet(
                    context,
                    "Route",
                    route['name'],
                    route['data']['detail'] ?? '',
                    null,
                  );
                },
                child: Chip(
                  side: BorderSide.none,
                  label: Text(
                    route['name'],
                    style: TextStyle(
                      color:
                          ThemeData.estimateBrightnessForColor(
                                route['color'],
                              ) ==
                              Brightness.dark
                          ? Colors.white
                          : Colors.black,
                    ),
                  ),
                  backgroundColor: route['color'],
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }

  Color hexToColor(String? hexColor) {
    if (hexColor == null || hexColor.isEmpty) return Colors.grey;
    final hex = hexColor.replaceAll('#', '');
    final colorInt = int.parse(hex.length == 6 ? 'FF$hex' : hex, radix: 16);
    return Color(colorInt);
  }

  // Cache streams/futures so rebuilding the sheet (drag, camera move, etc.)
  // does not re-subscribe to Firestore and waste reads.
  final Map<String, Stream<QuerySnapshot>> _reviewsStreams = {};
  final Map<String, Future<DocumentSnapshot>> _userDocFutures = {};

  Stream<QuerySnapshot> _reviewsStreamFor(String busStopId) {
    return _reviewsStreams.putIfAbsent(
      busStopId,
      () => FirebaseFirestore.instance
          .collection('Reviews')
          .where('busStopId', isEqualTo: busStopId)
          .orderBy('postAt', descending: true)
          .snapshots(),
    );
  }

  Future<DocumentSnapshot> _userDocFor(String uid) {
    return _userDocFutures.putIfAbsent(
      uid,
      () => FirebaseFirestore.instance.collection('Users').doc(uid).get(),
    );
  }

  Widget _buildReviewsSection(BuildContext context) {
    final currentUser = FirebaseAuth.instance.currentUser;

    return StreamBuilder<QuerySnapshot>(
      stream: _reviewsStreamFor(_selectedBusStopId),
      builder: (context, snapshot) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _updateSheetHeight();
        });

        if (snapshot.hasError) {
          debugPrint('Reviews stream error: ${snapshot.error}');
          return const SizedBox(
            height: 100,
            child: Center(child: Text('ไม่สามารถโหลดรีวิวได้')),
          );
        }

        if (!snapshot.hasData) {
          return const SizedBox(
            height: 100,
            child: Center(child: CircularProgressIndicator()),
          );
        }
        final reviews = snapshot.data!.docs;

        // หารีวิวของคุณ(ถ้ามี)
        DocumentSnapshot? userReviewDoc;
        if (currentUser != null) {
          try {
            userReviewDoc = reviews.firstWhere(
              (doc) => doc['userId'] == currentUser.uid,
            );
          } catch (_) {
            userReviewDoc = null;
          }
        }

        // แยกรีวิวของคนอื่น
        final otherReviews = reviews.where((doc) {
          if (currentUser == null) return true;
          return doc['userId'] != currentUser.uid;
        }).toList();

        // คำนวณคะแนนเฉลี่ย
        double averageRating = 0;
        if (reviews.isNotEmpty) {
          final total = reviews.fold<double>(
            0,
            (acc, doc) => acc + (doc['rating'] ?? 0).toDouble(),
          );
          averageRating = total / reviews.length;
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // หัวข้อ “รีวิวและให้คะแนน” หรือ “รีวิวของคุณ”
            Text(
              userReviewDoc != null ? "รีวิวของคุณ" : "รีวิวและให้คะแนน",
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),

            // ถ้ายังไม่เคยรีวิว
            if (userReviewDoc == null)
              Row(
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
                  const SizedBox(width: 10),
                  Expanded(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.start,
                      children: List.generate(5, (index) {
                        return IconButton(
                          icon: Icon(
                            Icons.star_border,
                            color: Colors.grey.shade700,
                            size: 28,
                          ),
                          onPressed: () {
                            if (currentUser != null) {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => BusStopReviewPage(
                                    busStopId: _selectedBusStopId,
                                    busStopName: _selectedName,
                                    initialRating: index + 1,
                                  ),
                                ),
                              );
                            } else {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (context) => const LoginPage(),
                                ),
                              );
                            }
                          },
                        );
                      }),
                    ),
                  ),
                ],
              )
            else
              // แสดงรีวิวของผู้ใช้เอง
              FutureBuilder<DocumentSnapshot>(
                future: _userDocFor(userReviewDoc['userId'] as String),
                builder: (context, userSnapshot) {
                  if (!userSnapshot.hasData) {
                    return const SizedBox(
                      height: 75,
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  final data =
                      userReviewDoc!.data() as Map<String, dynamic>? ?? {};
                  final user =
                      userSnapshot.data!.data() as Map<String, dynamic>? ?? {};
                  final profileUrl = user['photoUrl'];

                  return ListTile(
                    leading: CircleAvatar(
                      backgroundImage:
                          (profileUrl != null && profileUrl.isNotEmpty)
                          ? NetworkImage(profileUrl)
                          : const AssetImage('assets/default_profile.png')
                                as ImageProvider,
                    ),
                    title: Text(user['name'] ?? '....'),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: List.generate(
                            5,
                            (index) => Icon(
                              index < (data['rating'] ?? 0)
                                  ? Icons.star
                                  : Icons.star_border,
                              size: 16,
                              color: Colors.orange,
                            ),
                          ),
                        ),
                        if ((data['reviewText'] ?? '').isNotEmpty)
                          Text(data['reviewText']),
                      ],
                    ),
                    trailing: PopupMenuButton<String>(
                      onSelected: (value) async {
                        if (value == 'edit') {
                          // ไปหน้าแก้ไขรีวิว พร้อมค่าเดิม
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => BusStopReviewPage(
                                busStopId: _selectedBusStopId,
                                busStopName: _selectedName,
                                initialRating: data['rating'] ?? 0,
                                initialReviewText: data['reviewText'] ?? '',
                              ),
                            ),
                          );
                        } else if (value == 'delete') {
                          // ยืนยันลบ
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
                            try {
                              await FirebaseFirestore.instance
                                  .collection('Reviews')
                                  .doc(userReviewDoc!.id)
                                  .delete();
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('ลบรีวิวเรียบร้อยแล้ว'),
                                ),
                              );
                            } catch (e) {
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text('เกิดข้อผิดพลาด: $e')),
                              );
                            }
                          }
                        }
                      },
                      itemBuilder: (ctx) => [
                        const PopupMenuItem(
                          value: 'edit',
                          child: Text('แก้ไขรีวิว'),
                        ),
                        const PopupMenuItem(
                          value: 'delete',
                          child: Text('ลบรีวิว'),
                        ),
                      ],
                    ),
                  );
                },
              ),

            const SizedBox(height: 20),

            // ส่วนคะแนนรวมทั้งหมด
            if (reviews.isNotEmpty) ...[
              const Text(
                "รีวิวทั้งหมด",
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // ดาวเฉลี่ย
                  Row(
                    children: List.generate(5, (index) {
                      final filled = index < averageRating.floor();
                      final half =
                          (averageRating - index) >= 0.5 &&
                          (averageRating - index) < 1;
                      return Icon(
                        filled
                            ? Icons.star
                            : half
                            ? Icons.star_half
                            : Icons.star_border,
                        color: Colors.orange,
                        size: 24,
                      );
                    }),
                  ),
                  const SizedBox(width: 8),
                  // คะแนนเฉลี่ย
                  Text(
                    averageRating.toStringAsFixed(1),
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    "(${reviews.length} รีวิว)",
                    style: const TextStyle(color: Colors.grey),
                  ),
                ],
              ),
              const SizedBox(height: 12),
            ],

            // แสดงรายการรีวิวของคนอื่น (ใช้ชื่อ/รูปที่เก็บไว้ในรีวิว
            // ไม่ต้องอ่านเอกสาร Users ส่วนตัว)
            Column(
              children: otherReviews.map((doc) {
                final data = doc.data() as Map<String, dynamic>;
                final userName = (data['userName'] as String?) ?? 'ผู้ใช้';
                final photoUrl = (data['userPhotoUrl'] as String?) ?? '';
                final reviewText = (data['reviewText'] as String?) ?? '';

                return ListTile(
                  leading: CircleAvatar(
                    backgroundImage: photoUrl.isNotEmpty
                        ? NetworkImage(photoUrl)
                        : const AssetImage('assets/default_profile.png')
                              as ImageProvider,
                  ),
                  title: Text(userName),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: List.generate(
                          5,
                          (index) => Icon(
                            index < (data['rating'] ?? 0)
                                ? Icons.star
                                : Icons.star_border,
                            size: 16,
                            color: Colors.orange,
                          ),
                        ),
                      ),
                      if (reviewText.isNotEmpty) Text(reviewText),
                    ],
                  ),
                );
              }).toList(),
            ),
          ],
        );
      },
    );
  }
}

class FirestoreListView extends StatelessWidget {
  final String collectionName;
  final String emptyMessage;
  final String? queryText;
  final void Function(Map<String, dynamic> data, String docId) onTap;

  const FirestoreListView({
    super.key,
    required this.collectionName,
    required this.emptyMessage,
    this.queryText,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    Query query = FirebaseFirestore.instance.collection(collectionName);

    return StreamBuilder<QuerySnapshot>(
      stream: query.snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          debugPrint('Firestore error in $collectionName: ${snapshot.error}');
          return const Center(
            child: Text('ไม่สามารถโหลดข้อมูลได้ กรุณาลองใหม่อีกครั้ง'),
          );
        }
        if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
          return Align(
            alignment: Alignment.topCenter,
            child: Padding(
              padding: const EdgeInsets.only(top: 50.0),
              child: Text.rich(
                TextSpan(
                  text: emptyMessage,
                  children: [
                    TextSpan(
                      text: ' "$queryText"',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
                textAlign: TextAlign.center,
              ),
            ),
          );
        }

        final docs = snapshot.data!.docs;

        final filteredDocs = docs.where((doc) {
          final data = doc.data() as Map<String, dynamic>;
          final name = (data['name'] ?? '').toLowerCase().trim();
          final q = (queryText ?? '').toLowerCase().trim();

          if (q.isEmpty) return true;

          // แยกคำและตรวจสอบว่าแต่ละคำมีอยู่ใน name
          return q
              .split(RegExp(r'\s+'))
              .where((w) => w.isNotEmpty)
              .every((word) => name.contains(word));
        }).toList();

        if (collectionName == 'Route') {
          filteredDocs.sort((a, b) {
            // ดึงตัวเลขออกจาก docId
            final idA = a.id.replaceAll(RegExp(r'[^0-9]'), '');
            final idB = b.id.replaceAll(RegExp(r'[^0-9]'), '');

            final numA = int.tryParse(idA) ?? 0;
            final numB = int.tryParse(idB) ?? 0;

            return numA.compareTo(numB); // เรียงจากน้อย ไป มาก
          });
        }

        if (filteredDocs.isEmpty) {
          return Align(
            alignment: Alignment.topCenter,
            child: Padding(
              padding: const EdgeInsets.only(top: 50.0),
              child: Text.rich(
                TextSpan(
                  text: emptyMessage,
                  children: [
                    TextSpan(
                      text: ' "$queryText"',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
                textAlign: TextAlign.center,
              ),
            ),
          );
        }

        return ListView.builder(
          itemCount: filteredDocs.length,
          itemBuilder: (context, index) {
            final doc = filteredDocs[index];
            final data = doc.data() as Map<String, dynamic>;

            final title = data['name'] ?? 'ไม่มีชื่อ';
            final subtitle = data['detail'];

            // สำหรับ collection route
            Widget? leading;
            if (collectionName == 'Route') {
              final routeNumber = doc.id.replaceAll(RegExp(r'[^0-9]'), '');
              Color routeColor = Colors.grey;
              if (data['color'] != null) {
                final hex = (data['color'] as String).replaceAll('#', '');
                final colorHex = hex.length == 6 ? 'FF$hex' : hex;
                routeColor = Color(int.parse(colorHex, radix: 16));
              }

              leading = CircleAvatar(
                backgroundColor: routeColor,
                child: Text(
                  routeNumber,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              );
            }

            return ListTile(
              leading: leading,
              title: Text(title),
              subtitle: subtitle != null ? Text(subtitle) : null,
              onTap: () => onTap(data, doc.id),
            );
          },
        );
      },
    );
  }
}
