import 'dart:convert';
import 'dart:ui' as ui;

import 'package:event_scout/models/place.dart';
import 'package:event_scout/screens/event_detail_screen.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' hide ClusterManager, Cluster; 
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:google_maps_cluster_manager_2/google_maps_cluster_manager_2.dart';

import '../utils/formatters.dart';
import '../utils/marker_generator.dart';

class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}



class _MapScreenState extends State<MapScreen> with TickerProviderStateMixin{
  late ClusterManager<Place> _clusterManager;
  
  List<Map<String, dynamic>> _allEventsRaw = [];
  Set<Marker> _markers = {};
  List<Map<String, dynamic>> _selectedEvents = [];
  static const LatLng _adelaideCenter = LatLng(-34.9285, 138.6007);
  GoogleMapController? _mapController;

  final PageController _peekController = PageController(viewportFraction: 0.9);
  
  String _selectedGenre = "All";
  String? _mapStyle;

  @override
  void initState() {
    super.initState();
    _initClusterManager();
    _loadMapMarkers();
    _loadMapStyle();
    _checkLocationPermission();
  }

  void _initClusterManager(){
    _clusterManager = ClusterManager<Place>(
      [],
      _updateMarkers,
      markerBuilder: _markerBuilder,
      levels: const [1, 4.25, 6.75, 8.25, 11.5, 14.5, 16.0],
      stopClusteringZoom: 13.5
    );
  }

  void _updateMarkers(Set<Marker> markers){
    setState(() {
      _markers = markers;
    });
  }

  Future<Marker> _markerBuilder(Cluster<Place> cluster) async {
    if (cluster.count > 1) {
      return Marker(
        markerId: MarkerId(cluster.getId()),
        position: cluster.location,
        icon: await _getClusterIcon(cluster.count),
      );
    }

    // Single Venue logic (even if it has multiple events)
    final List<Map<String, dynamic>> venueEvents = cluster.items.first.events;
    final firstEvent = venueEvents.first;
  
    bool isSelected = _selectedEvents.isNotEmpty &&  _selectedEvents.any((e) => e['venue_id'] == firstEvent['venue_id']);

    return Marker(
      markerId: MarkerId(firstEvent['venue_id'].toString()),
      position: cluster.location,
      icon: await MarkerGenerator.createCustomMarker(
        iconData: MarkerGenerator.getIconForGenre(firstEvent['genre'] ?? "All"),
        backgroundColor: const Color(0xFFFFB703),
        isSelected: isSelected,
      ),
      onTap: () => _onMarkerTapped(firstEvent), // Still uses the tap logic
    );
  } 

  Future<void> _checkLocationPermission() async {
    bool serviceEnabled;
    LocationPermission permission;

    serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if(!serviceEnabled) return;

    permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if(permission == LocationPermission.denied) return;
    }

    if (permission == LocationPermission.whileInUse || permission == LocationPermission.always) {
      Position position = await Geolocator.getCurrentPosition();
      _mapController?.animateCamera(
        CameraUpdate.newLatLng(LatLng(position.latitude, position.longitude)),
      );
      setState(() {});
    }
  }


  Future<void> _geocodeAndMove(String address) async {
    final apiKey = dotenv.get("GMAP_KEY");
    final url = "https://maps.googleapis.com/maps/api/geocode/json?address=${Uri.encodeComponent(address)}&components=country:au&location=-34.9285,138.6007&radius=50000&key=$apiKey";    
    try {
      final response = await http.get(Uri.parse(url));
      final data = jsonDecode(response.body);

      if (data['status'] == 'OK') {
        final lat = data['results'][0]['geometry']['location']['lat'];
        final lng = data['results'][0]['geometry']['location']['lng'];
        final target = LatLng(lat, lng);

        _mapController?.animateCamera(
          CameraUpdate.newCameraPosition(
            CameraPosition(target: target, zoom: 15.0),
          ),
        );
      } else {
        debugPrint("Geocoding failed: ${data['status']}");      
      }
    } catch (e) {
      debugPrint("Geocoding error: $e");
    }
  }

  Future<void> _loadMapMarkers({String? filterGenre}) async {
    final supabase = Supabase.instance.client;
    var query = supabase.from('test_events').select('*, venues(*)');

    if (filterGenre != null && filterGenre != "All") {
      query = query.eq('genre', filterGenre);
    }

    _allEventsRaw = await query;
    
    Map<int, List<Map<String, dynamic>>> groupedByVenue = {};
    for (var event in _allEventsRaw) {
      int venueId = event['venue_id'];
      if (!groupedByVenue.containsKey(venueId)) {
        groupedByVenue[venueId] = [];
      }
      groupedByVenue[venueId]!.add(event);
    }

    final List<Place> items = groupedByVenue.entries.map((entry) {
      final firstEvent = entry.value.first;
      return Place(
        events: entry.value,
        location: LatLng(
          (firstEvent['venues']['lat'] as num).toDouble(),
          (firstEvent['venues']['lng'] as num).toDouble(),
        ),
      );
    }).toList();

    _clusterManager.setItems(items);
    setState(() => _selectedGenre = filterGenre ?? "All");
  }


  void _onMarkerTapped(Map<String, dynamic> event) {
    final cluster = _allEventsRaw.where((e) => e['venue_id'] == event['venue_id']).toList();
    
    // 2. Sort them by date
    cluster.sort((a, b) {
      DateTime dateA = DateTime.tryParse(a['date_string'] ?? "") ?? DateTime(2099);
      DateTime dateB = DateTime.tryParse(b['date_string'] ?? "") ?? DateTime(2099);
      return dateA.compareTo(dateB);
    });

    setState(() {
      _selectedEvents = cluster.cast<Map<String, dynamic>>();
    });

    _mapController?.animateCamera(CameraUpdate.newLatLng(
      LatLng(event['venues']['lat'], event['venues']['lng'])
    ));

    // 3. Jump to the first event in the horizontal peek card
    if (_peekController.hasClients) {
      _peekController.jumpToPage(0);
    }

    _clusterManager.updateMap();
  }

  Future<BitmapDescriptor> _getClusterIcon(int count) async {
    final ui.PictureRecorder pictureRecorder = ui.PictureRecorder();
    final Canvas canvas = Canvas(pictureRecorder);
    final Paint paint = Paint()..color = const Color(0xFFFFB703);
    
    canvas.drawCircle(const Offset(40, 40), 35, paint);
    
    TextPainter painter = TextPainter(textDirection: TextDirection.ltr);
    painter.text = TextSpan(
      text: count.toString(),
      style: const TextStyle(fontSize: 30, color: Colors.black, fontWeight: FontWeight.bold),
    );
    painter.layout();
    painter.paint(canvas, Offset(40 - painter.width / 2, 40 - painter.height / 2));

    final img = await pictureRecorder.endRecording().toImage(80, 80);
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    return BitmapDescriptor.bytes(data!.buffer.asUint8List());
  }

  Future<void> _loadMapStyle() async{
    String style = await DefaultAssetBundle.of(context).loadString('assets/map_styles/dark_theme.json');

    setState(() {
      _mapStyle = style;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          // Layer 1: The Map
          _buildMap(),

          // Layer 2: Peek Card
          if (_selectedEvents.isNotEmpty)
            Positioned(
              bottom: 120, // Adjusted to sit above your glass bar
              left: 0,
              right: 0,
              child: SizedBox(
                height: 160,
                child: PageView.builder(
                  itemCount: _selectedEvents.length,
                  controller: _peekController,
                  itemBuilder: (context, index) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: _buildEventCard(_selectedEvents[index]),
                    );
                  },
                ),
              ),
            ),

            // Layer 3: Glass Search bar
            Positioned(
              top: 60,
              left: 20,
              right: 20,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: BackdropFilter(
                  filter: ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 15),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
                    ),
                    child: TextField(
                      decoration: InputDecoration(
                        hintText: "Search area...",
                        border: InputBorder.none,
                        icon: Icon(Icons.search, color: Colors.white70),
                        suffixIcon: PopupMenuButton<String>(
                          icon: Icon(
                            Icons.tune,
                            color: _selectedGenre == "All" ? Colors.white70 : const Color(0xFFFFB703)
                          ),
                          onSelected: (genre) => _loadMapMarkers(filterGenre: genre),
                          itemBuilder: (context) => [
                            "All", "Music", "Festivals", "Sports", "Arts & Theatre", "Workshops", "Community"
                          ].map((g) => PopupMenuItem(value: g, child: Text(g))).toList(),
                        ),
                      ),
                      onSubmitted: (value) => _geocodeAndMove(value),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  // --- Helper Widgets (Inside the State class) ---


  Widget _buildMap() {
    return GoogleMap(
      onMapCreated: (controller) {
        _mapController = controller;
        _clusterManager.setMapId(controller.mapId);
      },
      onCameraMove: _clusterManager.onCameraMove,
      onCameraIdle: _clusterManager.updateMap,
      initialCameraPosition: const CameraPosition(
        target: _adelaideCenter,
        zoom: 14.0,
      ),
      padding: EdgeInsets.only(top: 120, bottom: _selectedEvents.isNotEmpty ? 280 : 0),
      markers: _markers,
      style: _mapStyle,

      // UI
      zoomControlsEnabled: false,
      mapToolbarEnabled: false,
      myLocationEnabled: true,
      myLocationButtonEnabled: true,
      
      onTap: (latLng) {
        setState(() => _selectedEvents = []);
        _clusterManager.updateMap();
      },
    );
  }

  Widget _buildEventCard(Map<String, dynamic> event) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white10),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Image.network(
              event['image_url'] ?? 'https://picsum.photos/200',
              width: 80,
              height: 80,
              fit: BoxFit.cover,
              errorBuilder:(context, error, stackTrace) => Container(
                width: 80,height: 80, color: Colors.white10,
                child: const Icon(Icons.broken_image, color: Colors.white24),
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  formatEventDate(event['date_string']), 
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.primary, 
                    fontWeight: FontWeight.bold, 
                    fontSize: 10
                  )
                ),
                Text(
                  event['name'] ?? 'Event', 
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)
                ),
                Text(
                  event['venues']['name'] ?? 'Adelaide CBD', 
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white54, fontSize: 13)
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 36,
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (context) => EventDetailScreen(event: event))
                      );
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Theme.of(context).colorScheme.primary,
                      foregroundColor: Colors.black,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    child: const Text("View Details", style: TextStyle(fontSize: 12)),
                    
                  ),
                )
              ],
            ),
          )
        ],
      ),
    );
  }
}
