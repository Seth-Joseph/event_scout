import 'package:google_maps_cluster_manager_2/google_maps_cluster_manager_2.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

class Place with ClusterItem {
  final List<Map<String, dynamic>> events;
  final LatLng _location;

  Place({required this.events, required LatLng location}) : _location = location;

  @override
  LatLng get location => _location;
}