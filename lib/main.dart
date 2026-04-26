import 'dart:ui';

import 'package:event_scout/screens/map_screen.dart';
import 'package:event_scout/screens/onboarding_screen.dart';
import 'package:event_scout/screens/profile_screen.dart';
import 'package:event_scout/screens/saved_screen.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart'; 
import 'package:shared_preferences/shared_preferences.dart';

import 'screens/home_screen.dart';




Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await dotenv.load(fileName: ".env");

  // Initialize Supabase
  await Supabase.initialize(
    url: dotenv.get('SUPA_URL'),
    anonKey: dotenv.get('ANON_KEY')
  );

  runApp(const MyApp());
}

// Shortcut to access the Supabase client anywhere in the app
final supabase = Supabase.instance.client;

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Adelaide Event Scout',
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFFFFB703), 
          secondary: Color(0xFF00FBFF),
          surface: Color(0xFF021024),
          onSurface: Colors.white,
        ),
        scaffoldBackgroundColor: const Color(0xFF021024),
        textTheme: const TextTheme(
          displayLarge: TextStyle(fontWeight: FontWeight.bold, color:Colors.white),
          titleLarge: TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
        ),
      ),
      home: const MainWrapper(), // Point to your separate file
    );
  }
}

class MainWrapper extends StatefulWidget{
  const MainWrapper({super.key});

  @override
  State<MainWrapper> createState() => _MainWrapperState();
}

class _MainWrapperState extends State<MainWrapper>{
  int _selectedIndex = 0;

  bool _showOnboarding = false;

  @override
  void initState(){
    super.initState();
    _initApp();
  }

  Future<void> _initApp() async {
    final prefs = await SharedPreferences.getInstance();
    final hasSeen = prefs.getBool('hasSeenOnboarding') ?? false;
    
    if (!hasSeen && supabase.auth.currentUser == null) {
      setState(() => _showOnboarding = true);
    }
  }

  // List of screens for the bottom navigation
  final List<Widget> _screens = [
    const HomeScreen(),
    const MapScreen(),
    const SavedScreen(), // placeholder
    const ProfileScreen(), // placeholder
  ];

  @override
  Widget build(BuildContext context){
    if (_showOnboarding){
      return OnboardingScreen(onFinish: () async {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool('hasSeenOnboarding', true);
        setState(() => _showOnboarding = false);
        ProfileScreen.showAuthModal(context);
      });
    }
    return Scaffold(
      extendBody: true,
      body: _screens[_selectedIndex],
      bottomNavigationBar: Container(
        margin: const EdgeInsets.fromLTRB(20, 0, 20, 30),
        height: 70,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(30),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10), // blur effect
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.05), // subtle transparency
                borderRadius: BorderRadius.circular(30),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.1) // thin border edge
                ),
              ),
              child: BottomNavigationBar(
                backgroundColor: Colors.transparent, // glass look
                elevation: 0,
                currentIndex: _selectedIndex,
                onTap: (index) => setState(() => _selectedIndex = index),
                type: BottomNavigationBarType.fixed,
                selectedItemColor: Theme.of(context).colorScheme.primary,
                unselectedItemColor: Colors.white54,
                showSelectedLabels: true,
                showUnselectedLabels: true,
                selectedFontSize: 10,
                unselectedFontSize: 10,
                items: [
                  BottomNavigationBarItem(icon: Icon(Icons.home_filled), label: 'HOME'),
                  BottomNavigationBarItem(icon: Icon(Icons.explore_outlined), label: 'DISCOVER'),
                  BottomNavigationBarItem(icon: Icon(Icons.bookmark_outline), label: 'SAVED'),
                  BottomNavigationBarItem(icon: Icon(Icons.person_outline), label: 'PROFILE'),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}