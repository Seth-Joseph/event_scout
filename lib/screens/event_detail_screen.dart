import 'dart:convert';
import 'dart:ui';

import 'package:event_scout/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:http/http.dart' as http;
import 'package:share_plus/share_plus.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

import '../utils/formatters.dart';

class EventDetailScreen extends StatefulWidget {
  final Map<String, dynamic> event;
  const EventDetailScreen({super.key, required this.event});

  @override 
  State<EventDetailScreen> createState() => _EventDetailScreenState();

}

class _EventDetailScreenState extends State<EventDetailScreen>{
  Map<String, dynamic>? _liveData;
  String? _mapStyle;
  bool _isSaved = false;

  @override
  void initState() {
    super.initState();
    _checkIfSaved();
    _fetchDetails();
    _loadMapStyle();
  }

  Future<void> _checkIfSaved() async {
    final user = supabase.auth.currentUser;
    if (user == null) return;

    final data = await supabase
        .from('saved_events')
        .select()
        .eq('user_id', user.id)
        .eq('event_id', widget.event['id'])
        .maybeSingle();

    if (mounted) {
      setState(() {
        _isSaved = data != null;
      });
    }
  }

  Future<void> _loadMapStyle() async {
    final mapStyle = await rootBundle.loadString('assets/map_styles/dark_theme.json');
    if (mounted) {
      setState(() {
        _mapStyle = mapStyle;
      });
    }
  }

  Future<void> _launchURL(String url) async {
    final Uri uri = Uri.parse(url);
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      throw 'Could not launch $url';
    }
  }

  Future<void> _fetchDetails() async{
    final source = widget.event['source'];
    final extId = widget.event['external_id'];
    

    if (source == 'ticketmaster' && extId != null) {
      final apiKey = dotenv.get('TM_KEY');
      final url = "https://app.ticketmaster.com/discovery/v2/events/$extId.json?apikey=$apiKey";    
      
      try {
        final response = await http.get(Uri.parse(url));
        if (response.statusCode == 200) {
          setState(() {
            _liveData = jsonDecode(response.body);
          });
        }
      } catch (e) {
        debugPrint("Live API Error with ticketmaster: $e");
      }
    } else if (source == 'eventbrite' && extId != null){
      final eventbriteKey = dotenv.get("EB_KEY");
      final url = "https://www.eventbriteapi.com/v3/events/$extId/?token=$eventbriteKey";
      
      try {
        final response = await http.get(Uri.parse(url));
        if (response.statusCode == 200) {
          setState(() {
            _liveData = jsonDecode(response.body);
          });
        }
      } catch (e) {
        debugPrint("Live API Error with eventbrite: $e");
      }
    } else if (source == "humanitix" && extId != null) {
      final humanitixKey = dotenv.get("HUMANITIX_KEY");
      final url = "https://api.humanitix.com/v1/events/$extId";

      try {
        final response = await http.get(
          Uri.parse(url),
          headers: {"x-api-key": humanitixKey},
        );
        if (response.statusCode == 200) {
          setState(() {
            _liveData = jsonDecode(response.body);
          });
        }
      } catch (e) {
        debugPrint("Live API Error with humanitix: $e");
      }
    } else if (source == 'eventfinda' && extId != null){
      final user = dotenv.get('EF_USER');
      final pass = dotenv.get('EF_PASS');

      String basicAuth = 'Basic ' + base64Encode(utf8.encode('$user:$pass'));

      final url = "https://api.eventfinda.com.au/v2/events/$extId.json";
      try {
        final response = await http.get(
          Uri.parse(url),
          headers: {'Authorization': basicAuth},
        );
        if (response.statusCode == 200) {
          setState(() {
          _liveData = jsonDecode(response.body);
          });
        }
      } catch (e) {
        debugPrint("Live API error with eventfinda: $e");
      }
    }
  }

  Future<void> _toggleSaveEvent() async {
    final user = supabase.auth.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Please login to save events.")),
      );
      return;
    }

    try {
      if (_isSaved) {
        await supabase.from('saved_events').delete().eq('event_id', widget.event['id']).eq('user_id', user.id);
      } else {
        await supabase.from('saved_events').insert({'user_id': user.id, 'event_id': widget.event['id']});
      }
      setState(() => _isSaved = !_isSaved);
    } catch (e) {
      debugPrint("Save error: $e");
    }
  }

  @override
  Widget build(BuildContext context) {
    final description = cleanHtml(_liveData?['info'] ?? _liveData?['description'] ?? widget.event['description']);
    
    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      body: Stack(
        children: [
          SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildHeroImage(context),
                Padding(
                  padding: const EdgeInsets.all(20.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildInfoCards(),
                      const SizedBox(height: 32),
                      const Text("About The Event", style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color:  Colors.white)),
                      const SizedBox(height: 12),
                      Text(description,
                      style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 16, height: 1.5)),
                      const SizedBox(height: 32),
                      _buildVenueSection(),
                      const SizedBox(height: 32),
                      _buildFooterSection(),
                      const SizedBox(height: 75),
                    ],
                  ),
                ),
                // Source footer

              ],
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: _buildBottomBar(),
          ),

          Positioned(
            top: 50,
            left: 20,
            child: CircleAvatar(
              backgroundColor: Colors.black26,
              child: IconButton(
                icon: const Icon(Icons.arrow_back, color: Colors.white),
                onPressed: () => Navigator.pop(context),
              ),
            ),
          ),
          
          Positioned(
            top: 50,
            right: 20,
            child: CircleAvatar(
              backgroundColor: Colors.black26,
              child: IconButton(
                icon: const Icon(Icons.share, color: Colors.white),
                onPressed: () {
                  SharePlus.instance.share(
                    ShareParams(
                      text: 'Check out ${widget.event['name']} in Adelaide! \n${_liveData?['url'] ?? widget.event['url']}',
                      subject: 'Adelaide Scout Event',
                    ),
                  );
                },
              ),
            ),
          ),

          Positioned(
            top: 50,
            right: 80,
            child: CircleAvatar(
              backgroundColor: Colors.black26,
              child: IconButton(
                icon: Icon(
                  _isSaved ? Icons.bookmark : Icons.bookmark_outline,
                  color: _isSaved ? const Color(0xFFFFB703) : Colors.white
                ),
                onPressed: _toggleSaveEvent,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeroImage(BuildContext context) {
    return Container(
      height: 450,
      width: double.infinity,
      decoration: BoxDecoration(
        image: DecorationImage(
          image: NetworkImage(widget.event['image_url'] ?? 'https://picsum.photos/800/1200'),
          fit: BoxFit.cover,
        ),
      ),
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Colors.transparent, const Color(0xFF010B18).withValues(alpha: 0.9)],
          ),
        ),
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildTag("FEATURED EVENT", const Color(0xFFFFB703)),
            const SizedBox(height: 12),
            Text(
              widget.event['name'] ?? "Untitled Event",
              style: const TextStyle(fontSize: 36, fontWeight: FontWeight.bold, color: Colors.white),
            ),
          ],
        ),
      ),
    );
  }
  Widget _buildInfoCards(){
    String time = "Time TBA";

    if (widget.event['source'] == 'eventfinda') {
      final rawDateTime = _liveData?['datetime_start'] ?? "";
      if (rawDateTime.contains(" ")) {
        time = formatEventTime(rawDateTime.split(" ")[1]);
      }
    } else {
      time = formatEventTime(_liveData?['dates']?['start']?['localTime'] ?? "Time TBA");
    }

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        _infoCard(Icons.calendar_today, "DATE", formatEventDate(widget.event['date_string'])),
        _infoCard(Icons.access_time, "TIME", time), 
        _infoCard(Icons.music_note, "GENRE", widget.event['genre'] ?? "General"),
      ],
    );
  }

  Widget _infoCard(IconData icon, String label, String value) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: Container(
          width: 105,
          padding: const EdgeInsets.symmetric(vertical: 16),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
          ),
          child: Column(
            children: [
              Icon(icon, color: const Color(0xFFFFB703), size: 20),
              const SizedBox(height: 8),
              Text(label, style: const TextStyle(color: Colors.white38, fontSize: 10, fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              Text(value, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600), textAlign: TextAlign.center),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildVenueSection() {
    final venue = widget.event['venues'];
    final double lat = (venue?['lat'] as num?)?.toDouble() ?? -34.9285;
    final double lng = (venue?['lng'] as num?)?.toDouble() ?? 138.6007;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text("VENUE", style: TextStyle(color: Color(0xFFFFB703), fontSize: 10, fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          Text(venue?['name'] ?? "Adelaide Location", style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),          const SizedBox(height: 20),
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: SizedBox(
              height: 150,
              child: GoogleMap(
                initialCameraPosition: CameraPosition(
                  target: LatLng(lat, lng),
                  zoom: 15,
                ),
                markers: {
                  Marker(markerId: const MarkerId('v'), position: LatLng(lat, lng))
                },
                liteModeEnabled: true,
                zoomControlsEnabled: false,
                style: _mapStyle,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFooterSection() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 30),
      child: Center(
        child: Opacity(
          opacity: 0.4,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text("Event data provided by", style: TextStyle(color: Colors.white, fontSize: 10)),
              const SizedBox(width: 8),
              Text(
                  widget.event['source']?.toUpperCase() ?? "OFFICIAL PARTNER",
                  style: const TextStyle(color: Color(0xFFFFB703), fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 1.2)
              ),
            ],
          ),
        ),
      ),
    );
  }


  Widget _buildBottomBar(){
    String price = "Check Link";

    if (_liveData?['priceRanges'] != null) {
      price = "\$${_liveData!['priceRanges'][0]['min']}";
    } else if (_liveData?['ticketTypes'] != null) {
      price = "\$${_liveData!['ticketTypes'][0]['price']}";
    } else if (widget.event['source'] == 'eventfinda' && _liveData != null){
      try {
        final ticketTypesObj = _liveData!['ticket_types'];
        final typesList = ticketTypesObj['ticket_types'];
        if (typesList != null && typesList is List && typesList.isNotEmpty) {
          price = "\$${typesList[0]['price']}";
        }
      } catch (e) {
        debugPrint("Eventfinda price parsing error: $e");
      }
    }
    
    final String ticketUrl = _liveData?['url'] ?? widget.event['url'] ?? "https://www.eventfinda.com.au";
    
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.transparent, const Color(0xFF010B18)],
        ),
      ),
      child: InkWell(
        onTap: () {
          _launchURL(ticketUrl);
        }, 
        child: Container(
          height: 65,
          padding: const EdgeInsets.symmetric(horizontal: 24),
          decoration: BoxDecoration(color: const Color(0xFFFFB703), borderRadius: BorderRadius.circular(32)),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text("PRICE FROM", style: TextStyle(color: Colors.black54, fontSize: 10, fontWeight: FontWeight.bold)),
                  Text(price, style: TextStyle(color: Colors.black, fontSize: 20, fontWeight: FontWeight.bold)),
                ],
              ),
              Row(
                children: const [
                  Text("Get Tickets", style: TextStyle(color: Colors.black, fontSize: 18, fontWeight: FontWeight.bold)),
                  SizedBox(width: 8),
                  Icon(Icons.arrow_forward, color: Colors.black),
                ],              
              )
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTag(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(10)),
      child: Text(text, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.black),),
    );
  }
}