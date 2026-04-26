import 'package:event_scout/screens/event_detail_screen.dart';
import 'package:event_scout/screens/profile_screen.dart';
import 'package:event_scout/widgets/add_event_sheet.dart';
import 'package:flutter/material.dart';
import '../main.dart'; // To access the global 'supabase' variable
import 'dart:async';
import '../utils/formatters.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late Future<List<Map<String, dynamic>>> _featuredToday;
  List<Map<String, dynamic>> _trendingEvents = [];
  bool _isLoading = true;
  String _selectedGenre = "All";
  final TextEditingController _searchController = TextEditingController();

  Set<int> _savedEventIds = {};

  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    // Fetch data once when the screen is first created
    _fetchUserSaves();
    _fetchEvents();
    final String today = DateTime.now().toIso8601String().split('T')[0];

    _featuredToday = supabase.from('test_events').select().eq('date_string', today);
    // _trendingEvents = supabase.from('test_events').select().order('id', ascending: false).limit(10);
  }

  Future<void> _fetchUserSaves() async {
    final user = supabase.auth.currentUser;
    if(user == null) return;

    final data = await supabase.from('saved_events').select('event_id').eq('user_id', user.id);

    setState(() {
      _savedEventIds = (data as List).map((e) => e['event_id'] as int).toSet();
    });
  }

  Future<void> _fetchEvents() async{
    _fetchUserSaves();
    
    setState(() => _isLoading = true);
    try{
      var query = supabase.from('test_events').select('*, venues(*)');

      if (_selectedGenre != "All") {
        query = query.eq('genre', _selectedGenre);
      }

      if (_searchController.text.isNotEmpty) {
        final searchVal = _searchController.text;
        query = query.or('name.ilike.%$searchVal%,description.ilike.%$searchVal%');
      }

      final data = await query.order('id', ascending: false);

      setState(() {
        _trendingEvents = data;
        _isLoading = false;
      });
    } catch (e) {
      debugPrint("Error fetching event: $e");
      setState(() => _isLoading = false);
    }
  }

  Future<void> _handleQuickSave(Map<String, dynamic> event) async {
    final user = supabase.auth.currentUser;
    if (user == null) {
      ProfileScreen.showAuthModal(context);
      return;
    }

    final eventId = event['id'];
    try {
      if (_savedEventIds.contains(eventId)) {
        await supabase.from('saved_events').delete().eq('event_id', eventId).eq('user_id', user.id);
        setState(() => _savedEventIds.remove(eventId));
      } else {
        await supabase.from('saved_events').insert({'user_id': user.id, 'event_id': eventId});
        setState(() => _savedEventIds.add(eventId));
      }
    } catch (e) {
      debugPrint("Error toggling save: $e");
    }
  }

  void _onSearchChanged() {
    if (_debounce?.isActive ?? false) _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 500),(){
      _fetchEvents();
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: CustomScrollView(
        slivers: [
          const SliverAppBar(
            floating: true,
            title: Text("Adelaide Scout", style: TextStyle(fontWeight: FontWeight.bold)),
            actions: [Icon(Icons.person_outline), SizedBox(width: 20)],
          ),

          FutureBuilder<List<Map<String, dynamic>>>(
            future: _featuredToday,
            builder: (context, snapshot) {
              if (snapshot.hasData && snapshot.data!.isNotEmpty) {
                return SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.fromLTRB(20, 10, 20, 0),
                        child: Text("LIVE NOW", style: TextStyle(color: Color(0xFFFFB703), fontWeight: FontWeight.bold, fontSize: 12)),
                      ),
                      const Padding(
                        padding: EdgeInsets.fromLTRB(20, 0, 20, 20),
                        child: Text("Featured Today", style: TextStyle(fontSize: 32, fontWeight: FontWeight.bold)),
                      ),
                      _buildFeaturedCarousel(snapshot.data!),
                    ],
                  ),
                );
              }
              return const SliverToBoxAdapter(child: SizedBox.shrink());
            },
          ),

          // Feature Today Section
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              child: _buildHomeSearchBar(),
            ),
          ),
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(20, 30, 20, 10),
              child: Text("Trending Around You", style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
            ),
          ),
          
          _buildTrendingSliverList(),
          const SliverToBoxAdapter(child: SizedBox(height: 120)),
        ],
      ),
      floatingActionButton: Padding(
        padding: const EdgeInsets.only(bottom: 90),
        child: FloatingActionButton(
          onPressed: () => showAddEventSheet(context),
          backgroundColor: Theme.of(context).colorScheme.primary,
          child: const Icon(Icons.add, color: Colors.black, size: 30),
        ),
      ),
    );
  }

  Widget _buildFeaturedCarousel(List<Map<String, dynamic>> events){
    return SizedBox(
      height: 400,
      child: PageView.builder(
        itemCount: events.length,
        controller: PageController(viewportFraction: 0.85),
        itemBuilder: (context, index) {
          final event = events[index];
          return _buildFeaturedCard(event);
        },
      )
    );
  }

  Widget _buildFeaturedCard(Map<String, dynamic> event){
    return InkWell(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (context) => EventDetailScreen(event: event)) 
      ),
      child: Container(
        margin: const EdgeInsets.only(right: 16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(32),
          image: DecorationImage(
            image: NetworkImage(event['image_url'] ?? 'https://picsum.photos/400/600'),
            fit: BoxFit.cover,
            colorFilter: ColorFilter.mode(Colors.black.withValues(alpha: 0.3), BlendMode.darken),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _buildTag(event['genre'] ?? "EVENT", const Color(0xFFFFB703)),
                  const SizedBox(width: 8),
                  _buildTag(event['venues']?['name'] ?? "ADELAIDE", Colors.white24),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                event['name'] ?? "Untitled Event",
                style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: Colors.white),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTag(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(20)),
      child: Text(text.toUpperCase(), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.black)),
    );
  }

  Widget _buildHomeSearchBar(){
    return Column(
      children: [
        TextField(
          controller: _searchController,
          onChanged: (value) => _onSearchChanged(),
          decoration: InputDecoration(
            hintText: "Search events in Adelaide...",
            prefixIcon: const Icon(Icons.search, color: Colors.white54),
            suffixIcon: const Icon(Icons.tune, color: Color(0xFFFFB703)),
            filled: true,
            fillColor: Colors.white.withValues(alpha: 0.05),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: BorderSide.none),
          ),
        ),
        const SizedBox(height: 20),
        // genre chips
        SizedBox(
          height: 40,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              "All", "Music", "Festivals", "Sports", "Arts & Theatre", "Workshops", "Community"
            ].map((genre) => _buildGenreChip(genre)).toList(),
          ),
        ),
      ],
    );
  }

  Widget _buildGenreChip(String label){
    final bool isSelected = _selectedGenre == label;
    return Padding(
      padding: EdgeInsets.only(right: 10),
      child: ChoiceChip(
        label: Text(label),
        selected: isSelected,
        onSelected: (val) {
          setState(() => _selectedGenre = label);
          _fetchEvents();
        },
        selectedColor: const Color(0xFFFFB703),
        labelStyle: TextStyle(color: isSelected ? Colors.black : Colors.white),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        showCheckmark: false,
      ),
    );
  }

  Widget _buildTrendingSliverList() {
    if (_isLoading) {
      return const SliverToBoxAdapter(child: Center(child: CircularProgressIndicator()));
    }
    
    if (_trendingEvents.isEmpty) {
      return const SliverToBoxAdapter(
        child: Center(child: Padding(
          padding: EdgeInsets.all(40.0),
          child: Text("No events found matching your search."),
        )),
      );
    }

    return SliverList(
      delegate: SliverChildBuilderDelegate(
        (context, index) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
          child: _buildTrendingCard(_trendingEvents[index]),
        ),
        childCount: _trendingEvents.length,
      ),
    );
  }

  Widget _buildTrendingCard(Map<String, dynamic> event) {
    return InkWell(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (context) => EventDetailScreen(event: event)),
      ),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(24),
        ),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Image.network(event['image_url'] ?? '', width: 80, height: 80, fit: BoxFit.cover),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(formatEventDate(event['date_string']), style: const TextStyle(color: Color(0xFFFFB703), fontSize: 10, fontWeight: FontWeight.bold)),
                  Text(event['name'] ?? "Event", style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold), maxLines: 1, overflow: TextOverflow.ellipsis),
                  Text(event['venues']?['name'] ?? "Adelaide", style: const TextStyle(color: Colors.white54, fontSize: 12)),
                ],
              ),
            ),
            IconButton(
              icon: Icon(_savedEventIds.contains(event['id']) ? Icons.bookmark : Icons.bookmark_outline, color: _savedEventIds.contains(event['id']) ? const Color(0xFFFFB703) : Colors.white54),
              onPressed: () => _handleQuickSave(event),
            )
          ],
        ),
      ),
    );
  }
}