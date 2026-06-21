import 'package:flutter/material.dart';

enum MapLayerType { normal, satellite }

class MapLayerHelper {
  static String getUrlTemplate(MapLayerType type) {
    switch (type) {
      case MapLayerType.satellite:
        return 'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}';
      case MapLayerType.normal:
        return 'https://{s}.basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}{r}.png';
    }
  }

  static List<String> getSubdomains(MapLayerType type) {
    switch (type) {
      case MapLayerType.normal:
        return ['a', 'b', 'c', 'd'];
      case MapLayerType.satellite:
        return [];
    }
  }

  static Widget buildAttribution(MapLayerType type) {
    String text = '';
    if (type == MapLayerType.satellite) {
      text = 'Tiles © Esri';
    }

    if (text.isEmpty) return const SizedBox.shrink();

    return Positioned(
      bottom: 10,
      right: 10,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.7),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Text(
          text,
          style: const TextStyle(fontSize: 10, color: Colors.black87),
        ),
      ),
    );
  }
}

class MapLayerSwitcher extends StatelessWidget {
  final MapLayerType currentLayer;
  final ValueChanged<MapLayerType> onLayerChanged;

  const MapLayerSwitcher({
    super.key,
    required this.currentLayer,
    required this.onLayerChanged,
  });

  void _showLayerOptions(BuildContext context) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
      ),
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Tampilan Peta',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 16),
                _buildOption(context, 'Normal', MapLayerType.normal, Icons.map),
                _buildOption(context, 'Satelit', MapLayerType.satellite, Icons.satellite_alt),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildOption(BuildContext context, String title, MapLayerType type, IconData icon) {
    final isSelected = currentLayer == type;
    return ListTile(
      leading: Icon(icon, color: isSelected ? Colors.black : Colors.grey),
      title: Text(
        title,
        style: TextStyle(
          fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
          color: isSelected ? Colors.black : Colors.black87,
        ),
      ),
      trailing: isSelected ? const Icon(Icons.check, color: Colors.black) : null,
      onTap: () {
        onLayerChanged(type);
        Navigator.pop(context);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 45,
      height: 45,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        boxShadow: const [
          BoxShadow(
            color: Colors.black26,
            blurRadius: 5,
          )
        ],
      ),
      child: IconButton(
        icon: const Icon(Icons.layers, size: 20, color: Colors.black),
        onPressed: () => _showLayerOptions(context),
        tooltip: 'Ganti Tampilan Peta',
      ),
    );
  }
}
