import 'package:event_scout/screens/event_detail_screen.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../main.dart';
import '../utils/formatters.dart';

class SavedScreen extends StatefulWidget {
  const SavedScreen({super.key});

  @override
  State<SavedScreen> createState() => _SavedScreenState();
}

class _SavedScreenState extends State<SavedScreen> {
  // We use a future here because complex joins aren't supported in .stream() yet
  late Future<List<Map<String, dynamic>>> _savedEventsFuture;

  @override
  void initState() {
    super.initState();
    _refreshSavedEvents();
  }

  void _refreshSavedEvents() {
    setState(() {
      _savedEventsFuture = supabase
          .from('saved_events')
          .select('*, test_events(*, venues(*))')
          .eq('user_id', supabase.auth.currentUser?.id ?? '');
    });
  }

  @override
  Widget build(BuildContext context) {
    final user = supabase.auth.currentUser;

    if (user == null) {
      return const Center(child: Text("Login to see your saved events"));
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text("My Shortlist", style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _savedEventsFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          
          final savedItems = snapshot.data ?? [];
          if (savedItems.isEmpty) {
            return const Center(child: Text("No events saved yet. Go scout some!"));
          }

          return ListView.builder(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            itemCount: savedItems.length,
            itemBuilder: (context, index) {
              final event = savedItems[index]['test_events'];
              return _buildSavedCard(event);
            },
          );
        },
      ),
    );
  }

  Widget _buildSavedCard(Map<String, dynamic> event) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.05),
        borderRadius: BorderRadius.circular(20),
      ),
      child: ListTile(
        contentPadding: EdgeInsets.zero,
        leading: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Image.network(event['image_url'], width: 60, height: 60, fit: BoxFit.cover),
        ),
        title: Text(event['name'], style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text(formatEventDate(event['date_string'])),
        trailing: IconButton(
          icon: const Icon(Icons.bookmark, color: Color(0xFFFFB703)),
          onPressed: () async {
            await supabase.from('saved_events').delete().eq('event_id', event['id']);
            _refreshSavedEvents(); // Refresh list after unsaving
          },
        ),
        onTap: () => Navigator.push(
          context, 
          MaterialPageRoute(builder: (context) => EventDetailScreen(event: event))
        ).then((_) => _refreshSavedEvents()), // Refresh when returning from detail
      ),
    );
  }
}