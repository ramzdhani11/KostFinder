import 'package:url_launcher/url_launcher.dart';

class MapUtils {
  /// Membuka lokasi kos di Google Maps (baik dengan koordinat Lat/Lng atau alamat)
  static Future<void> openMap({double? latitude, double? longitude, required String address}) async {
    Uri uri;
    if (latitude != null && longitude != null) {
      final String url = "https://www.google.com/maps/search/?api=1&query=$latitude,$longitude";
      uri = Uri.parse(url);
    } else {
      final String encodedAddress = Uri.encodeComponent(address);
      final String url = "https://www.google.com/maps/search/?api=1&query=$encodedAddress";
      uri = Uri.parse(url);
    }

    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else {
      throw 'Could not launch Google Maps';
    }
  }

  /// Membuka rute/direksi ke kos di Google Maps
  static Future<void> openRoute({double? latitude, double? longitude, required String address}) async {
    Uri uri;
    if (latitude != null && longitude != null) {
      final String url = "https://www.google.com/maps/dir/?api=1&destination=$latitude,$longitude&travelmode=driving";
      uri = Uri.parse(url);
    } else {
      final String encodedAddress = Uri.encodeComponent(address);
      final String url = "https://www.google.com/maps/dir/?api=1&destination=$encodedAddress&travelmode=driving";
      uri = Uri.parse(url);
    }

    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else {
      throw 'Could not launch Google Maps Route';
    }
  }
}
