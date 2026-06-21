// FILE UPDATE: map_view_screen.dart
// Upgrade dari versi asli kamu, ditambahkan:
//  - Posisi user (titik biru) terdeteksi otomatis
//  - Cluster marker (kalau banyak kost berdekatan, mengelompok jadi angka)
//  - Filter tipe kost (Semua/Putra/Putri/Campur)
//  - Default center diperbaiki ke Jember (bukan Jakarta)
//  - Tombol "lokasi saya" untuk recenter ke posisi user

import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_marker_cluster/flutter_map_marker_cluster.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import 'detail_kos_screen.dart';
import 'embedded_map_screen.dart';
import '../models/kos_model.dart';
import '../database/database_helper.dart';
import '../widgets/map_layer_switcher.dart';

class MapViewScreen extends StatefulWidget {
  const MapViewScreen({super.key});

  @override
  State<MapViewScreen> createState() => _MapViewScreenState();
}

class _MapViewScreenState extends State<MapViewScreen> {
  final DatabaseHelper _db = DatabaseHelper();
  List<KosModel> _kosList = [];
  List<KosModel> _filteredKosList = [];
  KosModel? _selectedKos;
  final MapController _mapController = MapController();

  LatLng? _userLocation;
  bool _isLoadingLocation = false;
  String _selectedTypeFilter = 'Semua';
  final List<String> _typeFilters = ['Semua', 'Putra', 'Putri', 'Campur'];
  MapLayerType _currentMapLayer = MapLayerType.normal;

  // Default: Jember (sesuaikan dengan kota project kamu)
  static const LatLng _defaultCenter = LatLng(-8.1724, 113.7036);

  @override
  void initState() {
    super.initState();
    _loadData();
    _getUserLocation();
  }

  Future<void> _loadData() async {
    final kosList = await _db.getActiveKos();
    setState(() {
      _kosList = kosList;
      _filteredKosList = kosList;
    });
  }

  Future<void> _getUserLocation() async {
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
      setState(() {
        _userLocation = LatLng(pos.latitude, pos.longitude);
      });
    } catch (_) {
      // Gagal ambil lokasi -> tetap pakai default center
    } finally {
      if (mounted) setState(() => _isLoadingLocation = false);
    }
  }

  void _recenterToUser() {
    if (_userLocation == null) {
      _getUserLocation();
      return;
    }
    _mapController.move(_userLocation!, 15.0);
  }

  void _applyFilter(String type) {
    setState(() {
      _selectedTypeFilter = type;
      _selectedKos = null;
      _filteredKosList = type == 'Semua'
          ? _kosList
          : _kosList.where((k) => k.type == type).toList();
    });
  }

  Color _markerColorForType(String type) {
    switch (type) {
      case 'Putra':
        return Colors.blue;
      case 'Putri':
        return Colors.pink;
      default:
        return Colors.green;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          _buildMap(),
          _buildHeader(),
          _buildTypeFilter(),
          _buildMapControls(),
          if (_selectedKos != null) _buildBottomSheet(),
        ],
      ),
    );
  }

  Widget _buildMap() {
    return FlutterMap(
      mapController: _mapController,
      options: MapOptions(
        initialCenter: _userLocation ?? _defaultCenter,
        initialZoom: 13.0,
        onTap: (tapPosition, point) {
          setState(() {
            _selectedKos = null;
          });
        },
      ),
      children: [
        TileLayer(
          urlTemplate: MapLayerHelper.getUrlTemplate(_currentMapLayer),
          subdomains: MapLayerHelper.getSubdomains(_currentMapLayer),
          userAgentPackageName: 'com.example.kostfinder',
        ),
        MapLayerHelper.buildAttribution(_currentMapLayer),

        // Marker posisi user
        if (_userLocation != null)
          MarkerLayer(
            markers: [
              Marker(
                point: _userLocation!,
                width: 44,
                height: 44,
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.blue,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 3),
                    boxShadow: const [
                      BoxShadow(color: Colors.black26, blurRadius: 6),
                    ],
                  ),
                  child: const Icon(Icons.person,
                      color: Colors.white, size: 20),
                ),
              ),
            ],
          ),

        // Cluster marker kost
        MarkerClusterLayerWidget(
          options: MarkerClusterLayerOptions(
            maxClusterRadius: 50,
            size: const Size(40, 40),
            markers: _filteredKosList
                .where((k) => k.latitude != null && k.longitude != null)
                .map((kos) {
              return Marker(
                point: LatLng(kos.latitude!, kos.longitude!),
                width: 80,
                height: 80,
                child: GestureDetector(
                  onTap: () {
                    setState(() {
                      _selectedKos = kos;
                    });
                    _mapController.move(
                      LatLng(kos.latitude!, kos.longitude!),
                      15.0,
                    );
                  },
                  child: Icon(
                    Icons.location_on,
                    color: _markerColorForType(kos.type),
                    size: 40,
                  ),
                ),
              );
            }).toList(),
            builder: (context, markers) {
              return Container(
                decoration: BoxDecoration(
                  color: Colors.black87,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2),
                ),
                child: Center(
                  child: Text(
                    markers.length.toString(),
                    style: const TextStyle(
                        color: Colors.white, fontWeight: FontWeight.bold),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildHeader() {
    return Positioned(
      top: 40,
      left: 20,
      right: 20,
      child: Row(
        children: [
          IconButton(
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.arrow_back),
            style: IconButton.styleFrom(
              backgroundColor: Colors.white,
            ),
          ),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 5)],
            ),
            child: Text(
              '${_filteredKosList.length} Kos Tersedia',
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTypeFilter() {
    return Positioned(
      top: 95,
      left: 20,
      right: 20,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: _typeFilters.map((type) {
            final selected = _selectedTypeFilter == type;
            return Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text(type),
                selected: selected,
                onSelected: (_) => _applyFilter(type),
                selectedColor: Colors.black,
                backgroundColor: Colors.white,
                labelStyle: TextStyle(
                  color: selected ? Colors.white : Colors.black,
                  fontWeight: FontWeight.w600,
                  fontSize: 12,
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildMapControls() {
    return Positioned(
      right: 20,
      top: 150,
      child: Column(
        children: [
          MapLayerSwitcher(
            currentLayer: _currentMapLayer,
            onLayerChanged: (layer) {
              setState(() => _currentMapLayer = layer);
            },
          ),
          const SizedBox(height: 10),
          _buildMapControlButton(Icons.add, () {
            _mapController.move(_mapController.camera.center,
                _mapController.camera.zoom + 1);
          }),
          const SizedBox(height: 10),
          _buildMapControlButton(Icons.remove, () {
            _mapController.move(_mapController.camera.center,
                _mapController.camera.zoom - 1);
          }),
          const SizedBox(height: 10),
          _buildMapControlButton(
            _isLoadingLocation ? Icons.hourglass_empty : Icons.my_location,
            _recenterToUser,
          ),
        ],
      ),
    );
  }

  Widget _buildMapControlButton(IconData icon, VoidCallback onTap) {
    return Container(
      width: 45,
      height: 45,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.1),
            blurRadius: 5,
          ),
        ],
      ),
      child: IconButton(
        onPressed: onTap,
        icon: Icon(icon, size: 20),
      ),
    );
  }

  Widget _buildBottomSheet() {
    final kos = _selectedKos!;
    return Positioned(
      bottom: 0,
      left: 0,
      right: 0,
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          boxShadow: [BoxShadow(color: Colors.black26, blurRadius: 10)],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    color: Colors.grey[300],
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: kos.imageUrl != null && kos.imageUrl!.isNotEmpty
                        ? (kos.imageUrl!.startsWith('http')
                            ? Image.network(kos.imageUrl!, fit: BoxFit.cover)
                            : Image.file(File(kos.imageUrl!), fit: BoxFit.cover))
                        : const Icon(Icons.home_work, size: 30, color: Colors.grey),
                  ),
                ),
                const SizedBox(width: 15),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        kos.name,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Row(
                        children: [
                          const Icon(Icons.star, size: 16, color: Colors.orange),
                          const SizedBox(width: 4),
                          Text(
                            kos.rating.toStringAsFixed(1),
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      Text(
                        kos.price,
                        style: TextStyle(
                          fontSize: 14,
                          color: Colors.grey[700],
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Row(
                        children: [
                          Icon(Icons.location_on, size: 14, color: Colors.grey[600]),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              kos.address,
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.grey[600],
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () {
                    setState(() {
                      _selectedKos = null;
                    });
                  },
                ),
              ],
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => DetailKosScreen(kos: kos),
                        ),
                      );
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.black,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: const Text('Detail'),
                  ),
                ),
                const SizedBox(width: 15),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => EmbeddedMapScreen(kos: kos),
                        ),
                      );
                    },
                    icon: const Icon(Icons.directions_outlined, size: 18),
                    label: const Text('Rute Peta'),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: Colors.black),
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}