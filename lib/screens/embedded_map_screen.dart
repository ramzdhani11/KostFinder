// FILE UPDATE: embedded_map_screen.dart (versi navigasi real-time)
// Tambahan dari versi sebelumnya:
//  - Pilihan mode: mobil/motor vs jalan kaki
//  - Posisi user update terus-menerus selama di halaman ini (streaming GPS)
//  - Peta otomatis mengikuti posisi user (mirip navigasi Google Maps)
//  - Panah arah hadap user
//  - Update jarak & estimasi waktu otomatis saat user bergerak

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import '../models/kos_model.dart';
import '../widgets/map_layer_switcher.dart';

enum TravelMode { driving, motorcycle, walking }

class EmbeddedMapScreen extends StatefulWidget {
  final KosModel kos;

  const EmbeddedMapScreen({super.key, required this.kos});

  @override
  State<EmbeddedMapScreen> createState() => _EmbeddedMapScreenState();
}

class _EmbeddedMapScreenState extends State<EmbeddedMapScreen> {
  final MapController _mapController = MapController();
  StreamSubscription<Position>? _positionStream;

  LatLng? _userLocation;
  double _userHeading = 0;
  List<LatLng> _routePoints = [];
  bool _isLoadingRoute = false;
  bool _isLoadingLocation = false;
  String? _errorMessage;
  String _distanceInfo = '';
  bool _followUser = true;
  TravelMode _travelMode = TravelMode.driving;
  MapLayerType _currentMapLayer = MapLayerType.normal;
  bool _isNavigating = false;
  Map<TravelMode, String> _etas = {};
  LatLng? _lastRouteOrigin;

  List<LatLng> get _displayRoute {
    return _routePoints;
  }

  @override
  void initState() {
    super.initState();
    _initLocationAndRoute();
  }

  @override
  void dispose() {
    _positionStream?.cancel();
    super.dispose();
  }

  Future<void> _initLocationAndRoute() async {
    setState(() {
      _isLoadingLocation = true;
      _errorMessage = null;
    });

    try {
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.deniedForever) {
        setState(() {
          _errorMessage = 'Izin lokasi ditolak. Aktifkan di pengaturan.';
          _isLoadingLocation = false;
        });
        return;
      }

      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 10),
        ),
      );

      if (!mounted) return;
      setState(() {
        _userLocation = LatLng(pos.latitude, pos.longitude);
        _userHeading = pos.heading;
        _isLoadingLocation = false;
      });

      if (widget.kos.latitude != null && widget.kos.longitude != null) {
        await _fetchAllETAs();
        await _fetchRoute();
      }

      _startLocationStream();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Gagal mendapatkan lokasi: $e';
        _isLoadingLocation = false;
      });
    }
  }

  void _startLocationStream() {
    _positionStream?.cancel();
    _positionStream = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 5,
      ),
    ).listen((Position pos) {
      if (!mounted) return;
      final newLocation = LatLng(pos.latitude, pos.longitude);
      setState(() {
        _userLocation = newLocation;
        _userHeading = pos.heading;
      });

      if (_followUser) {
        _mapController.moveAndRotate(
          newLocation,
          _isNavigating ? 18.0 : _mapController.camera.zoom,
          _isNavigating ? pos.heading : 0,
        );
      }

      if (_isNavigating && _lastRouteOrigin != null) {
        final dist = const Distance().as(LengthUnit.Meter, _lastRouteOrigin!, newLocation);
        if (dist > 15) {
          _fetchRoute(silent: true);
        }
      }

      if (_routePoints.isEmpty && !_isLoadingRoute) {
        _fetchAllETAs();
        _fetchRoute();
      } else if (_routePoints.isEmpty) {
        _updateDistanceLabel();
      }
    });
  }

  Future<void> _fetchAllETAs() async {
    if (_userLocation == null || widget.kos.latitude == null || widget.kos.longitude == null) return;
    
    // Kita kembalikan ke profil aslinya (driving untuk mobil, bike untuk motor, foot untuk pejalan kaki)
    // agar rute bisa memotong lewat perumahan/gang kecil dan tidak muter jauh mencari jalan besar.
    final profiles = {
      TravelMode.driving: 'driving',
      TravelMode.motorcycle: 'bike',
      TravelMode.walking: 'foot',
    };

    for (var entry in profiles.entries) {
      try {
        final url = Uri.parse(
          'https://router.project-osrm.org/route/v1/${entry.value}/'
          '${_userLocation!.longitude},${_userLocation!.latitude};'
          '${widget.kos.longitude},${widget.kos.latitude}'
          '?overview=false',
        );
        final response = await http.get(url).timeout(const Duration(seconds: 10));
        if (response.statusCode == 200) {
          final data = json.decode(response.body);
          final distance = data['routes'][0]['distance'] as num; // meters
          
          double menit = 0;
          if (entry.key == TravelMode.driving) {
            // Asumsi kecepatan rata-rata mobil di kota: 25 km/jam
            menit = distance / (25000 / 60);
          } else if (entry.key == TravelMode.motorcycle) {
            // Asumsi kecepatan rata-rata motor di kota (bisa nyelip): 35 km/jam
            menit = distance / (35000 / 60);
          } else {
            // Asumsi kecepatan jalan kaki: 5 km/jam
            menit = distance / (5000 / 60);
          }
          
          if (mounted) {
            setState(() {
              _etas[entry.key] = '${menit.ceil()} mnt';
            });
          }
        }
      } catch (_) {}
    }
  }

  Future<void> _fetchRoute({bool silent = false}) async {
    if (_userLocation == null) return;
    final kosLat = widget.kos.latitude!;
    final kosLng = widget.kos.longitude!;

    if (!silent) {
      setState(() {
        _isLoadingRoute = true;
      });
    }

    // Menggunakan profil yang sesuai agar motor bisa masuk gang/perumahan
    // dan tidak disuruh muter jauh mengikuti jalan khusus mobil.
    final profile = _travelMode == TravelMode.driving
        ? 'driving'
        : _travelMode == TravelMode.motorcycle
            ? 'bike'
            : 'foot';

    try {
      final url = Uri.parse(
        'https://router.project-osrm.org/route/v1/$profile/'
        '${_userLocation!.longitude},${_userLocation!.latitude};'
        '$kosLng,$kosLat'
        '?overview=full&geometries=geojson',
      );

      final response =
          await http.get(url).timeout(const Duration(seconds: 15));

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final coords = data['routes'][0]['geometry']['coordinates'] as List;
        final distance = data['routes'][0]['distance'] as num;
        
        double finalSeconds = 0;
        if (_travelMode == TravelMode.driving) {
          finalSeconds = distance / (25000 / 3600); // 25 km/h in m/s
        } else if (_travelMode == TravelMode.motorcycle) {
          finalSeconds = distance / (35000 / 3600); // 35 km/h in m/s
        } else {
          finalSeconds = distance / (5000 / 3600); // 5 km/h in m/s
        }

        final points = coords
            .map<LatLng>((c) => LatLng(c[1].toDouble(), c[0].toDouble()))
            .toList();

        if (!mounted) return;
        setState(() {
          _routePoints = points;
          _lastRouteOrigin = _userLocation;
          if (!silent) _isLoadingRoute = false;
        });
        _setDistanceLabel(distance.toDouble(), finalSeconds);
        if (!silent) {
          _fitMapToRoute();
          _fetchAllETAs();
        }
      } else {
        throw Exception('OSRM error ${response.statusCode}');
      }
    } catch (_) {
      if (!mounted) return;
      if (!silent) {
        setState(() {
          _isLoadingRoute = false;
          _errorMessage = 'Gagal memuat rute. Periksa koneksi internet.';
        });
      }
    }
  }

  void _setDistanceLabel(double meters, double seconds) {
    final km = (meters / 1000).toStringAsFixed(1);
    final menit = (seconds / 60).ceil();
    setState(() => _distanceInfo = '$menit mnt ($km km)');
  }

  void _updateDistanceLabel() {
    if (_userLocation == null ||
        widget.kos.latitude == null ||
        widget.kos.longitude == null) {
      return;
    }
    final dist = const Distance().as(
      LengthUnit.Meter,
      _userLocation!,
      LatLng(widget.kos.latitude!, widget.kos.longitude!),
    );
    final km = (dist / 1000).toStringAsFixed(1);
    setState(() => _distanceInfo = '$km km (garis lurus)');
  }

  void _fitMapToRoute() {
    if (_routePoints.isEmpty || _userLocation == null) return;

    final allPoints = [..._routePoints, _userLocation!];
    final lats = allPoints.map((p) => p.latitude);
    final lngs = allPoints.map((p) => p.longitude);

    final bounds = LatLngBounds(
      LatLng(lats.reduce((a, b) => a < b ? a : b),
          lngs.reduce((a, b) => a < b ? a : b)),
      LatLng(lats.reduce((a, b) => a > b ? a : b),
          lngs.reduce((a, b) => a > b ? a : b)),
    );

    setState(() => _followUser = false);
    _mapController.fitCamera(
      CameraFit.bounds(bounds: bounds, padding: const EdgeInsets.all(60)),
    );
  }

  void _recenterToUser() {
    if (_userLocation == null) return;
    setState(() => _followUser = true);
    _mapController.move(_userLocation!, 17.0);
  }

  void _switchTravelMode(TravelMode mode) {
    if (_travelMode == mode) return;
    setState(() => _travelMode = mode);
    _fetchRoute();
  }

  void _toggleNavigation() {
    setState(() {
      _isNavigating = !_isNavigating;
      if (_isNavigating) {
        _followUser = true;
        if (_userLocation != null) {
          _mapController.moveAndRotate(_userLocation!, 18.0, _userHeading);
        }
      } else {
        _fitMapToRoute();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final hasLocation =
        widget.kos.latitude != null && widget.kos.longitude != null;
    final kosLatLng = hasLocation
        ? LatLng(widget.kos.latitude!, widget.kos.longitude!)
        : const LatLng(-8.1724, 113.7036);

    return Scaffold(
      body: Stack(
        children: [
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: kosLatLng,
              initialZoom: 15.0,
              onPositionChanged: (pos, hasGesture) {
                if (hasGesture && _followUser) {
                  setState(() => _followUser = false);
                }
              },
            ),
            children: [
              TileLayer(
                urlTemplate: MapLayerHelper.getUrlTemplate(_currentMapLayer),
                subdomains: MapLayerHelper.getSubdomains(_currentMapLayer),
                userAgentPackageName: 'com.example.kostfinder',
              ),
              MapLayerHelper.buildAttribution(_currentMapLayer),

              if (_routePoints.isNotEmpty)
                PolylineLayer(
                  polylines: [
                    Polyline(
                      points: _displayRoute,
                      color: Colors.blue[800]!,
                      strokeWidth: 8.0,
                    ),
                    Polyline(
                      points: _displayRoute,
                      color: const Color(0xFF00B3FD),
                      strokeWidth: 5.0,
                    ),
                  ],
                ),

              MarkerLayer(
                markers: [
                  if (hasLocation)
                    Marker(
                      point: kosLatLng,
                      width: 50,
                      height: 50,
                      child: const Icon(Icons.location_on, color: Colors.red, size: 45),
                    ),

                  if (_userLocation != null)
                    Marker(
                      point: _userLocation!,
                      width: 50,
                      height: 50,
                      child: Transform.rotate(
                        angle: _userHeading * (math.pi / 180),
                        child: Container(
                          decoration: BoxDecoration(
                            color: Colors.blue,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 3),
                            boxShadow: const [
                              BoxShadow(color: Colors.black26, blurRadius: 6),
                            ],
                          ),
                          child: const Icon(Icons.navigation,
                              color: Colors.white, size: 22),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),

          // Top Panel (Google Maps Style)
          if (!_isNavigating)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: Container(
                color: Colors.white,
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    child: Row(
                      children: [
                        IconButton(
                          icon: const Icon(Icons.arrow_back, color: Colors.black),
                          onPressed: () => Navigator.pop(context),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Icon(Icons.my_location, size: 14, color: Colors.blue),
                                  const SizedBox(width: 8),
                                  const Text('Lokasi Anda', style: TextStyle(fontSize: 14, color: Colors.black87)),
                                ],
                              ),
                              const Padding(
                                padding: EdgeInsets.only(left: 6),
                                child: Text('⋮', style: TextStyle(color: Colors.grey, fontSize: 16, height: 0.8)),
                              ),
                              Row(
                                children: [
                                  const Icon(Icons.location_on, size: 14, color: Colors.red),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      widget.kos.name,
                                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

          // Bottom Panel (Google Maps Style)
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
                boxShadow: [
                  BoxShadow(color: Colors.black12, blurRadius: 10, offset: Offset(0, -2)),
                ],
              ),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_distanceInfo.isNotEmpty)
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                _distanceInfo.split(' (')[0], // The "15 mnt" part
                                style: TextStyle(fontWeight: FontWeight.bold, fontSize: _isNavigating ? 32 : 24, color: Colors.green[700]),
                              ),
                              const SizedBox(width: 8),
                              Padding(
                                padding: const EdgeInsets.only(bottom: 3),
                                child: Text(
                                  _distanceInfo.contains('(') ? '(${_distanceInfo.split('(')[1]}' : '', // The "(2.5 km)" part
                                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: Colors.black54),
                                ),
                              ),
                            ],
                          ),
                          if (!_isNavigating)
                            FloatingActionButton.small(
                              heroTag: 'refresh',
                              backgroundColor: Colors.blue[50],
                              elevation: 0,
                              onPressed: _fetchRoute,
                              child: Icon(Icons.refresh, color: Colors.blue[700]),
                            ),
                        ],
                      ),
                    const SizedBox(height: 16),
                    if (!_isNavigating) ...[
                      Row(
                        children: [
                          Expanded(
                            child: _modeButton(
                              icon: Icons.directions_car,
                              label: 'Mobil',
                              mode: TravelMode.driving,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _modeButton(
                              icon: Icons.motorcycle,
                              label: 'Motor',
                              mode: TravelMode.motorcycle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _modeButton(
                              icon: Icons.directions_walk,
                              label: 'Jalan',
                              mode: TravelMode.walking,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        height: 50,
                        child: ElevatedButton.icon(
                          onPressed: _routePoints.isNotEmpty ? _toggleNavigation : null,
                          icon: const Icon(Icons.navigation),
                          label: const Text('Mulai', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.blue[600],
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
                          ),
                        ),
                      ),
                    ] else ...[
                      SizedBox(
                        width: double.infinity,
                        height: 50,
                        child: ElevatedButton.icon(
                          onPressed: _toggleNavigation,
                          icon: const Icon(Icons.close),
                          label: const Text('Selesai', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.red[600],
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),

          if (!_isNavigating)
            Positioned(
              top: 110, // Adjusted below top panel
              right: 12,
              child: SafeArea(
                top: false,
                child: MapLayerSwitcher(
                currentLayer: _currentMapLayer,
                onLayerChanged: (layer) {
                  setState(() => _currentMapLayer = layer);
                },
              ),
            ),
          ),

          if (_isLoadingLocation || _isLoadingRoute)
            Positioned(
              bottom: 100,
              left: 12,
              right: 12,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: const [
                    BoxShadow(color: Colors.black26, blurRadius: 6),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      _isLoadingLocation
                          ? 'Mendeteksi lokasi...'
                          : 'Memuat rute...',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ],
                ),
              ),
            ),

          if (_errorMessage != null)
            Positioned(
              bottom: 100,
              left: 12,
              right: 12,
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.red[50],
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.red[200]!),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.warning_amber_rounded,
                        color: Colors.red, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _errorMessage!,
                        style:
                            const TextStyle(color: Colors.red, fontSize: 11),
                      ),
                    ),
                    GestureDetector(
                      onTap: _initLocationAndRoute,
                      child: const Text('Coba lagi',
                          style: TextStyle(
                              color: Colors.red,
                              fontWeight: FontWeight.bold,
                              fontSize: 11)),
                    ),
                  ],
                ),
              ),
            ),

          Positioned(
            bottom: 140, // Changed from 20 to 140 to avoid overlapping bottom panel
            right: 16,
            child: Column(
              children: [
                FloatingActionButton.small(
                  heroTag: 'fit',
                  backgroundColor: Colors.white,
                  onPressed: _fitMapToRoute,
                  child:
                      const Icon(Icons.fit_screen, color: Colors.black87),
                ),
                const SizedBox(height: 10),
                FloatingActionButton.small(
                  heroTag: 'recenter',
                  backgroundColor: _followUser ? Colors.blue : Colors.white,
                  onPressed: _recenterToUser,
                  child: Icon(
                    Icons.my_location,
                    color: _followUser ? Colors.white : Colors.black87,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _modeButton({
    required IconData icon,
    required String label,
    required TravelMode mode,
  }) {
    final isSelected = _travelMode == mode;
    final etaText = _etas[mode] ?? '...';
    return GestureDetector(
      onTap: () {
        _switchTravelMode(mode);
        if (_etas[mode] == null) _fetchAllETAs();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? Colors.blue[50] : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: isSelected ? Colors.blue : Colors.grey[300]!, width: isSelected ? 2 : 1),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 20, color: isSelected ? Colors.blue[700] : Colors.black54),
            const SizedBox(height: 4),
            Text(
              etaText,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: isSelected ? Colors.blue[700] : Colors.black87,
              ),
            ),
            Text(
              label,
              style: TextStyle(
                fontSize: 10,
                color: isSelected ? Colors.blue[700] : Colors.black54,
              ),
            ),
          ],
        ),
      ),
    );
  }
}