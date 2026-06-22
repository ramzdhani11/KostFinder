// FILE UPDATE: map_picker_screen.dart
// Perbaikan: search sekarang dibias ke area peta yang sedang dilihat (viewbox)
// supaya hasil pencarian relevan dengan lokasi sekitar, bukan acak se-Indonesia

import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:http/http.dart' as http;
import 'package:geolocator/geolocator.dart';
import '../widgets/map_layer_switcher.dart';

class MapPickerScreen extends StatefulWidget {
  final LatLng? initialLocation;

  const MapPickerScreen({super.key, this.initialLocation});

  @override
  State<MapPickerScreen> createState() => _MapPickerScreenState();
}

class _MapPickerScreenState extends State<MapPickerScreen> {
  LatLng? _selectedLocation;
  LatLng? _userDeviceLocation; // Menyimpan lokasi asli HP/Laptop
  final MapController _mapController = MapController();
  final TextEditingController _searchController = TextEditingController();

  List<Map<String, dynamic>> _searchResults = [];
  bool _isSearching = false;
  bool _isLoadingLocation = false;
  bool _mapReady = false;
  LatLng _currentMapCenter = _defaultCenter;
  MapLayerType _currentMapLayer = MapLayerType.normal;

  static const LatLng _defaultCenter = LatLng(-8.1724, 113.7036); // Jember

  @override
  void initState() {
    super.initState();
    _selectedLocation = widget.initialLocation;
    _currentMapCenter = widget.initialLocation ?? _defaultCenter;
    if (widget.initialLocation == null) {
      _getCurrentLocation();
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _getCurrentLocation() async {
    setState(() => _isLoadingLocation = true);
    try {
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.deniedForever) return;

      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 10),
        ),
      );

      if (!mounted) return;
      final userLocation = LatLng(pos.latitude, pos.longitude);
      setState(() {
        _currentMapCenter = userLocation;
        _userDeviceLocation = userLocation;
      });
      if (_mapReady) {
        _mapController.move(userLocation, 15.0);
      }
    } catch (_) {
      // Gagal ambil lokasi -> tetap pakai default center
    } finally {
      if (mounted) setState(() => _isLoadingLocation = false);
    }
  }

  // ── Search dengan bias ke area peta saat ini ────────────────────────────
  Future<void> _searchAddress(String query) async {
    if (query.trim().isEmpty) {
      setState(() => _searchResults = []);
      return;
    }

    setState(() => _isSearching = true);
    try {
      // Gunakan lokasi perangkat asli jika ada, jika tidak pakai center map
      final searchCenter = _userDeviceLocation ?? _currentMapCenter;

      // Buat viewbox mencakup area kota/kabupaten sekitar (~22km)
      const double delta = 0.2; 
      final double left = searchCenter.longitude - delta;
      final double top = searchCenter.latitude + delta;
      final double right = searchCenter.longitude + delta;
      final double bottom = searchCenter.latitude - delta;

      final uri = Uri.parse(
        'https://nominatim.openstreetmap.org/search'
        '?q=${Uri.encodeComponent(query)}'
        '&format=json&limit=30&countrycodes=id'
        '&viewbox=$left,$top,$right,$bottom'
        '&bounded=1' // 1 = SANGAT KETAT, hanya cari di dalam radius/kabupaten ini
        '&addressdetails=1',
      );
      final response = await http.get(uri, headers: {
        'Accept-Language': 'id',
        'User-Agent': 'KostFinderApp/1.0',
      });

      if (response.statusCode == 200) {
        final List data = json.decode(response.body);

        // Urutkan berdasarkan jarak terdekat ke center peta saat ini
        final results = data
            .map<Map<String, dynamic>>((e) => {
                  'display_name': e['display_name'],
                  'lat': double.parse(e['lat']),
                  'lon': double.parse(e['lon']),
                })
            .toList();

        results.sort((a, b) {
          final distA = const Distance().as(
            LengthUnit.Meter,
            searchCenter,
            LatLng(a['lat'], a['lon']),
          );
          final distB = const Distance().as(
            LengthUnit.Meter,
            searchCenter,
            LatLng(b['lat'], b['lon']),
          );
          return distA.compareTo(distB);
        });

        setState(() => _searchResults = results);

        if (results.isNotEmpty && _mapReady) {
          final lats = results.map((r) => r['lat'] as double).toList();
          final lons = results.map((r) => r['lon'] as double).toList();
          
          final bounds = LatLngBounds(
            LatLng(lats.reduce((a, b) => a < b ? a : b), lons.reduce((a, b) => a < b ? a : b)),
            LatLng(lats.reduce((a, b) => a > b ? a : b), lons.reduce((a, b) => a > b ? a : b)),
          );
          
          _mapController.fitCamera(
            CameraFit.bounds(bounds: bounds, padding: const EdgeInsets.only(top: 150, left: 40, right: 40, bottom: 40)),
          );
        }
      }
    } catch (_) {
      // Gagal search -> abaikan
    } finally {
      if (mounted) setState(() => _isSearching = false);
    }
  }

  void _selectSearchResult(Map<String, dynamic> result) {
    final location = LatLng(result['lat'], result['lon']);
    setState(() {
      _selectedLocation = location;
      _searchResults = [];
      _searchController.clear();
      _currentMapCenter = location;
    });
    _mapController.move(location, 16.0);
    FocusScope.of(context).unfocus();
  }

  @override
  Widget build(BuildContext context) {
    final initialCenter = widget.initialLocation ?? _currentMapCenter;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Pilih Lokasi',
          style: TextStyle(fontWeight: FontWeight.bold, color: Colors.black),
        ),
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.black),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Stack(
        children: [
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: initialCenter,
              initialZoom: 15.0,
              onMapReady: () => setState(() => _mapReady = true),
              onPositionChanged: (pos, hasGesture) {
                if (hasGesture) {
                  _currentMapCenter = pos.center;
                }
              },
              onTap: (_, point) {
                setState(() {
                  _selectedLocation = point;
                  _searchResults = [];
                });
                FocusScope.of(context).unfocus();
              },
            ),
            children: [
              TileLayer(
                urlTemplate: MapLayerHelper.getUrlTemplate(_currentMapLayer),
                subdomains: MapLayerHelper.getSubdomains(_currentMapLayer),
                userAgentPackageName: 'com.example.kostfinder',
              ),
              MapLayerHelper.buildAttribution(_currentMapLayer),
              
              if (_searchResults.isNotEmpty)
                MarkerLayer(
                  markers: _searchResults.map((result) {
                    final point = LatLng(result['lat'], result['lon']);
                    return Marker(
                      point: point,
                      width: 150,
                      height: 70,
                      alignment: Alignment.topCenter,
                      child: GestureDetector(
                        onTap: () => _selectSearchResult(result),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: Colors.blue[800]!.withValues(alpha: 0.9),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                result['display_name'].toString().split(',')[0],
                                style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                                overflow: TextOverflow.ellipsis,
                                maxLines: 1,
                              ),
                            ),
                            const Icon(
                              Icons.location_on,
                              color: Colors.blue,
                              size: 35,
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),

              if (_selectedLocation != null)
                MarkerLayer(
                  markers: [
                    Marker(
                      point: _selectedLocation!,
                      width: 80,
                      height: 80,
                      child: const Icon(
                        Icons.location_on,
                        color: Colors.red,
                        size: 45,
                      ),
                    ),
                  ],
                ),
            ],
          ),

          // ── Map Layer Switcher ────────────────────────────────────────────
          Positioned(
            top: 70, // Below search bar
            right: 10,
            child: MapLayerSwitcher(
              currentLayer: _currentMapLayer,
              onLayerChanged: (layer) {
                setState(() => _currentMapLayer = layer);
              },
            ),
          ),

          // ── Search Bar + Results ──────────────────────────────────────────
          Positioned(
            top: 10,
            left: 10,
            right: 10,
            child: Column(
              children: [
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: const [
                      BoxShadow(color: Colors.black26, blurRadius: 6)
                    ],
                  ),
                  child: TextField(
                    controller: _searchController,
                    onChanged: (v) => _searchAddress(v),
                    decoration: InputDecoration(
                      hintText: 'Cari alamat kos...',
                      prefixIcon: _isSearching
                          ? const Padding(
                              padding: EdgeInsets.all(12),
                              child: SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2),
                              ),
                            )
                          : const Icon(Icons.search),
                      suffixIcon: _searchController.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear),
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _searchResults = []);
                              },
                            )
                          : null,
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(
                          vertical: 14, horizontal: 8),
                    ),
                  ),
                ),

                if (_searchResults.isNotEmpty)
                  Container(
                    margin: const EdgeInsets.only(top: 4),
                    constraints: const BoxConstraints(maxHeight: 280),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: const [
                        BoxShadow(color: Colors.black26, blurRadius: 6)
                      ],
                    ),
                    child: ListView.separated(
                      shrinkWrap: true,
                      padding: EdgeInsets.zero,
                      itemCount: _searchResults.length,
                      separatorBuilder: (_, __) =>
                          const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final result = _searchResults[index];
                        return ListTile(
                          leading: const Icon(Icons.location_on_outlined,
                              color: Colors.redAccent),
                          title: Text(
                            result['display_name'],
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13),
                          ),
                          onTap: () => _selectSearchResult(result),
                        );
                      },
                    ),
                  ),

                if (_searchResults.isEmpty &&
                    _searchController.text.isNotEmpty &&
                    !_isSearching)
                  Container(
                    margin: const EdgeInsets.only(top: 4),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: const [
                        BoxShadow(color: Colors.black26, blurRadius: 6)
                      ],
                    ),
                    child: const Text(
                      'Lokasi tidak ditemukan. Coba kata kunci lain atau '
                      'langsung ketuk titik di peta.',
                      style: TextStyle(fontSize: 12, color: Colors.black54),
                    ),
                  ),

                if (_searchResults.isEmpty && _searchController.text.isEmpty)
                  Container(
                    margin: const EdgeInsets.only(top: 8),
                    padding: const EdgeInsets.symmetric(
                        vertical: 6, horizontal: 14),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.88),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Text(
                      'Atau ketuk langsung di peta untuk menentukan titik lokasi',
                      style: TextStyle(fontSize: 12, color: Colors.black54),
                      textAlign: TextAlign.center,
                    ),
                  ),
              ],
            ),
          ),

          // ── Tombol lokasi device ──────────────────────────────────────────
          Positioned(
            bottom: _selectedLocation != null ? 90 : 20,
            right: 16,
            child: FloatingActionButton.small(
              backgroundColor: Colors.white,
              onPressed: _isLoadingLocation ? null : _getCurrentLocation,
              child: _isLoadingLocation
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.my_location, color: Colors.black87),
            ),
          ),

          // ── Tombol Konfirmasi ─────────────────────────────────────────────
          if (_selectedLocation != null)
            Positioned(
              bottom: 20,
              left: 20,
              right: 20,
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                        vertical: 6, horizontal: 12),
                    margin: const EdgeInsets.only(bottom: 8),
                    decoration: BoxDecoration(
                      color: Colors.black87,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '📍 ${_selectedLocation!.latitude.toStringAsFixed(6)}, '
                      '${_selectedLocation!.longitude.toStringAsFixed(6)}',
                      style: const TextStyle(
                          color: Colors.white, fontSize: 12),
                      textAlign: TextAlign.center,
                    ),
                  ),
                  ElevatedButton(
                    onPressed: () =>
                        Navigator.pop(context, _selectedLocation),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.black,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(double.infinity, 50),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: const Text(
                      'Gunakan Lokasi Ini',
                      style: TextStyle(
                          fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}