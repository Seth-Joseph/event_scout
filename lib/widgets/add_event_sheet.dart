import 'dart:io';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:google_places_flutter/google_places_flutter.dart';
import 'package:google_places_flutter/model/prediction.dart';
import 'package:google_generative_ai/google_generative_ai.dart';
import 'package:image_picker/image_picker.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';

void showAddEventSheet(BuildContext context) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true, // Crucial for full-height forms
    backgroundColor: Colors.transparent, // Allows glassmorphism/rounded corners
    builder: (context) => const AddEventScreen(),
  );
}

class AddEventScreen extends StatefulWidget {
  const AddEventScreen({super.key});

  @override
  State<AddEventScreen> createState() => _AddEventScreenState();
}

class _AddEventScreenState extends State<AddEventScreen> {
  LatLng? _pickedLocation;
  String? _mapStyle;
  GoogleMapController? _mapController;
  String? _selectedGenre;
  XFile? _eventImage;

  @override
  void initState() {
    super.initState();
    _loadMapStyle();
  }

  final FocusNode _locationFocus = FocusNode();  
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _descController = TextEditingController();
  final TextEditingController _dateController = TextEditingController();
  final TextEditingController _locationController = TextEditingController(); 
  final List<String> _genres = ['Music', 'Festivals', 'Arts','Sports', 'Workshops', 'Community'];

  Future<void> _loadMapStyle() async{
    String style = await DefaultAssetBundle.of(context).loadString('assets/map_styles/dark_theme.json');

    setState(() {
      _mapStyle = style;
    });
  }

  Future<void> _geocodeAndMove(String address) async {
    final apiKey = dotenv.get("GMAP_KEY");
    final url = "https://maps.googleapis.com/maps/api/geocode/json?address=${Uri.encodeComponent(address)}&key=$apiKey";
    try {
      final response = await http.get(Uri.parse(url));
      final data = jsonDecode(response.body);

      if (data['status'] == 'OK') {
        final lat = data['results'][0]['geometry']['location']['lat'];
        final lng = data['results'][0]['geometry']['location']['lng'];
        final newPos = LatLng(lat, lng);

        setState(() {
          _pickedLocation = newPos;
        });
        _mapController?.animateCamera(CameraUpdate.newLatLng(newPos));
      }

    } catch (e) {
      print("Geocoding error: $e");
    }
  }

  Future<void> _selectDateTime() async {
    DateTime? pickedDate = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime.now(),
      lastDate: DateTime(2030),
    );

    if (pickedDate != null) {
      TimeOfDay? pickedTime = await showTimePicker( // Fixed name
        context: context,
        initialTime: TimeOfDay.now(),
      );

      if (pickedTime != null) {
        setState(() {
          // Fixed the logic and formatting
          final String formattedDate = DateFormat('yyyy-MM-dd').format(pickedDate);
          _dateController.text = formattedDate;
        });
      }
    }
  }

  Future<void> _processImageWithGemini() async{
    final ImageSource? source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (context) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt),
              title: const Text('Take Photo'),
              onTap: () => Navigator.pop(context, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library),
              title: const Text('Choose from Gallery'),
              onTap: () => Navigator.pop(context, ImageSource.gallery),
            )
          ],
        ),
      ),
    );

    if (source == null) return;

    final picker = ImagePicker();
    final XFile? image = await picker.pickImage(source: source);
    
    if (image == null) return;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const Center(child: CircularProgressIndicator()),
    );

    try{
      final model = GenerativeModel(
        model: 'gemini-2.5-flash-lite',
        apiKey: 'AIzaSyBJukPcgO41QOm63MCeil52zNYDzUvJOaM',
      );

      final imageBytes = await image.readAsBytes();
      final prompt = TextPart("""
        Extract event details from this poster. 
        Return ONLY a valid JSON object. Do not include markdown backticks or the word 'json'.
        
        JSON Keys required:
        - "name": The main title of the event.
        - "date": The date and time (use this format, '2026-03-25 at 11:34 PM').
        - "venue": The specific location name (e.g., 'Mylor Cotton Memorial Hall').
        - "description": A short summary of the event.
        - "genre": choose the best fit from: Music, Festivals, Arts, Sports, Workshops, Community.
      """);

      final response = await model.generateContent([
        Content.multi([prompt, DataPart('image/jpeg', imageBytes)])
      ]);

      final rawText = response.text;

      if (rawText != null) {
        try {
          String cleanedText = rawText.replaceAll('```json', '').replaceAll('```', '').trim();
          final Map<String, dynamic> data = jsonDecode(cleanedText);
          setState(() {
            _nameController.text = data['name'] ?? "";
            _dateController.text = data['date'] ?? "";
            _locationController.text = data['venue'] ?? "";
            _descController.text = data['description'] ?? "";
          });

          if (data['venue'] != null) {
            _geocodeAndMove(data['venue']);
          }
        } catch (e) {
        print("JSON Parsing Error: $e. The AI didn't return valid JSON.");        }
      }
    } catch (e) {
      Navigator.pop(context);
      print("Gemini Error: $e");
    }

    Navigator.pop(context);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text("Successfully scanned the poster!")),
    );
  }

   Future<void> _saveEvent() async{
    if (_nameController.text.isEmpty || _pickedLocation == null){
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Please provide at least a name and location.")),
      );
      return;
    }

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const Center(child: CircularProgressIndicator()),
    );

    try {
      final supabase = Supabase.instance.client;
      final venueRes = await supabase.from('venues').upsert({
        'name': _locationController.text,
        'lat': _pickedLocation!.latitude,
        'lng': _pickedLocation!.longitude,
      }, onConflict: 'lat,lng').select().single();

      final int venueId = venueRes['id'];

      await supabase.from('test_events').insert({
        'name': _nameController.text,
        'description': _descController.text,
        'date_string': _dateController.text,
        'genre': _selectedGenre,
        'venue_id': venueId, // Normalized link
        'source': 'user',
        'image_url': 'https://placehold.co/600x400?text=User+Event',
      });

      Navigator.pop(context);
      Navigator.pop(context);

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Event published successfully!")),
      );
    } catch (e) {
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Error saving event: $e")),
      );
    }
   } 

  

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Add New Event"),
        backgroundColor: Theme.of(context).colorScheme.surface,
        leading: IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 2. The AI Smart Scan Card
            _buildAIScanCard(),
            const SizedBox(height: 32),
            
            _buildSectionHeader("Manual Entry"),
            const SizedBox(height: 24),

            _buildLabel("EVENT TITLE"),
            _buildTextField("What's happening?", controller: _nameController),
            
            _buildLabel("EVENT GENRE"),
            DropdownButtonFormField<String>(
              initialValue: _selectedGenre,
              dropdownColor: const Color(0xFF1A2A3A),
              decoration: _buildInputDecoration("Select Genre", Icons.category),
              items: _genres.map((g) => DropdownMenuItem(value: g, child: Text(g))).toList(),
              onChanged: (val) => setState(() => _selectedGenre = val),
            ),

            _buildLabel("DATE & TIME"),
            _buildTextField("Select date and time", icon: Icons.calendar_today, controller: _dateController, readOnly: true, onTap: _selectDateTime),

            _buildLabel("VENUE/LOCATION"),
            GooglePlaceAutoCompleteTextField(
              focusNode: _locationFocus,
              textEditingController: _locationController,
              googleAPIKey: "AIzaSyBc52MetKy-DbP1n9HWyduqir5NLy5IPGk",
              inputDecoration: _buildInputDecoration("Where in Adelaide?", Icons.location_on),
              debounceTime: 800,
              countries: ["au"],
              isLatLngRequired: true,
              getPlaceDetailWithLatLng: (Prediction prediction){
                if (prediction.lat != null && prediction.lng != null) {
                  final newPos = LatLng(double.parse(prediction.lat!), double.parse(prediction.lng!));
                  setState(() {
                    _pickedLocation = newPos;
                  });
                  _mapController?.animateCamera(CameraUpdate.newLatLng(newPos));
                }
              },
              itemClick: (Prediction prediction){
                _locationController.text = prediction.description ?? "";
              },
            ),

            _buildLabel("EVENT DESCRIPTION"),
            _buildTextField("Tell the city about your event...", maxLines: 5, controller: _descController),

            const SizedBox(height: 32),
            _buildLocationPreview(),

            const SizedBox(height: 40),
            // 3. The Big Publish Button
            SizedBox(
              width: double.infinity,
              height: 60,
              child: ElevatedButton(
                onPressed: _saveEvent,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFFFB703),
                  foregroundColor: Colors.black,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
                ),
                child: const Text("PUBLISH EVENT", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              ),
            ),
            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }

  // --- UI Component Helpers ---
  InputDecoration _buildInputDecoration(String hint, IconData? icon) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: Colors.white38),
      filled: true,
      fillColor: const Color(0xFF1A2A3A),
      suffixIcon: icon != null ? Icon(icon, color: Colors.white54) : null,
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: Colors.white10)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: Color(0xFFFFB703), width: 2)),
    );
  }

  

  Widget _buildAIScanCard() {
    return GestureDetector(
      onTap: _processImageWithGemini,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: const Color(0xFFFFB703).withValues(alpha: 0.5), width: 2, style: BorderStyle.solid), // Dash effect usually requires a custom painter, we'll start solid
        ),
        child: Column(
          children: [
            const Icon(Icons.camera_enhance, color: Color(0xFFFFB703), size: 48),
            const SizedBox(height: 16),
            const Text("Upload Event Poster to Auto-Fill", textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
            const SizedBox(height: 8),
            const Text("Our AI will scan details for you", style: TextStyle(color: Colors.white54, fontSize: 14)),
          ],
        ),
      ),
    ); 
  }

  Widget _buildLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8, top: 16),
      child: Text(text, style: const TextStyle(color: Color(0xFFFFB703), fontSize: 12, fontWeight: FontWeight.bold, letterSpacing: 1.2)),
    );
  }

  Widget _buildTextField(String hint, {IconData? icon, int maxLines = 1, TextEditingController? controller, VoidCallback? onTap, bool readOnly = false}) {
    return TextField(
      controller: controller,
      maxLines: maxLines,
      onTap: onTap,
      readOnly: readOnly,
      style: const TextStyle(color: Colors.white),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: Colors.white38),
        filled: true,
        fillColor: const Color(0xFF1A2A3A),
        suffixIcon: icon != null ? Icon(icon, color: Colors.white54) : null,
        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Colors.white10),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Colors.white10),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Color(0xFFFFB703), width: 2),
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Row(
      children: [
        Container(width: 4, height: 20, color: const Color(0xFFFFB703)),
        const SizedBox(width: 12),
        Text(title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
      ],
    );
  }

  Widget _buildLocationPreview() {
     return Column(
       children: [
         Row(
           mainAxisAlignment: MainAxisAlignment.spaceBetween,
           children: [
             const Text("Location Preview", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
             const Text("VERIFIED ADDRESS", style: TextStyle(color: Colors.white54, fontSize: 10)),
           ],
         ),
         const SizedBox(height: 16),
         Container(
           height: 150,
           width: double.infinity,
           decoration: BoxDecoration(borderRadius: BorderRadius.circular(24), color: Colors.blueGrey.withValues(alpha: 0.2)),
          //  child: const Center(child: Icon(Icons.map, color: Colors.white24, size: 40)), // We'll add a mini-map here later
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: _pickedLocation == null ? const Center(child: Icon(Icons.map, color: Colors.white24, size: 40)) : GoogleMap(
                onMapCreated: (controller) => _mapController = controller,
                initialCameraPosition: CameraPosition(
                  target: _pickedLocation!, 
                  zoom: 15,
                ),
                style: _mapStyle,
                markers: {
                  Marker(
                    markerId: const MarkerId('preview'),
                    position: _pickedLocation!,
                  ),
                },
                zoomControlsEnabled: false,
                scrollGesturesEnabled: false,
                zoomGesturesEnabled: false,
                rotateGesturesEnabled: false,
                tiltGesturesEnabled: false,
                mapToolbarEnabled: false,
              ),
            ),
         
         )
       ],
     );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descController.dispose();
    _dateController.dispose();
    _locationController.dispose();
    super.dispose();
  }
}