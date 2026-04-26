import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../main.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  // Static method to allow any screen to trigger the login modal
  static void showAuthModal(BuildContext context) {
    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (context) => const AuthModal(),
    );
  }

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  @override
  void initState() {
    super.initState();
    supabase.auth.onAuthStateChange.listen((data) {
      if (mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    final user = supabase.auth.currentUser;
    return Scaffold(
      body: Center(
        child: user == null 
          ? _buildGuestView() 
          : _buildUserView(user),
      ),
    );
  }

  Widget _buildGuestView() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Icon(Icons.account_circle_outlined, size: 100, color: Colors.white10),
        const SizedBox(height: 20),
        const Text("Personalize your Scouting", style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),
        const Text("Sign in to save events and sync across devices", style: TextStyle(color: Colors.white54)),
        const SizedBox(height: 30),
        ElevatedButton(
          onPressed: () => ProfileScreen.showAuthModal(context),
          child: const Text("Sign In / Create Account"),
        ),
      ],
    );
  }

  Widget _buildUserView(User user) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text("Welcome, ${user.email}"),
        const SizedBox(height: 20),
        ElevatedButton(
          onPressed: () => supabase.auth.signOut(),
          style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent.withOpacity(0.1)),
          child: const Text("Logout"),
        ),
      ],
    );
  }
}

// Separate widget for the Auth Modal
class AuthModal extends StatefulWidget {
  const AuthModal({super.key});

  @override
  State<AuthModal> createState() => _AuthModalState();
}

class _AuthModalState extends State<AuthModal> {
  bool _isSignUp = false;
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _loading = false;

  Future<void> _submit() async {
    setState(() => _loading = true);
    try {
      if (_isSignUp) {
        await supabase.auth.signUp(email: _emailController.text.trim(), password: _passwordController.text.trim());
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Account created! Check your email.")));
          Navigator.pop(context);
        }
      } else {
        await supabase.auth.signInWithPassword(email: _emailController.text.trim(), password: _passwordController.text.trim());
        if (mounted) Navigator.pop(context);
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
      child: AlertDialog(
        backgroundColor: const Color(0xFF021024).withValues(alpha: 0.9),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text(_isSignUp ? "Create Account" : "Welcome Back", style: const TextStyle(fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: _emailController, decoration: const InputDecoration(hintText: "Email")),
            const SizedBox(height: 12),
            TextField(controller: _passwordController, obscureText: true, decoration: const InputDecoration(hintText: "Password")),
            const SizedBox(height: 24),
            if (_loading) const CircularProgressIndicator() 
            else ElevatedButton(
              onPressed: _submit,
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFFFB703), foregroundColor: Colors.black, minimumSize: const Size(double.infinity, 50)),
              child: Text(_isSignUp ? "SIGN UP" : "LOGIN"),
            ),
            TextButton(
              onPressed: () => setState(() => _isSignUp = !_isSignUp),
              child: Text(_isSignUp ? "Already have an account? Login" : "New here? Create account", style: const TextStyle(color: Colors.white54, fontSize: 12)),
            ),
            const Divider(color: Colors.white10),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text("Continue as Guest", style: TextStyle(color: Color(0xFFFFB703))),
            ),
          ],
        ),
      ),
    );
  }
}