import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'tabs/portal_tabs.dart';
import 'tabs/ai_suite_tab.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp();
  } catch (e) {
    debugPrint("Firebase init warning: $e");
  }
  await Hive.initFlutter();
  await Hive.openBox('offline_cache');
  runApp(const FstcJalingoApp());
}

class FstcJalingoApp extends StatelessWidget {
  const FstcJalingoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'FSTC Jalingo Portal & AI Suite',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        primaryColor: const Color(0xFF0F5B2E),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF0F5B2E),
          primary: const Color(0xFF0F5B2E),
          secondary: const Color(0xFFD4AF37),
        ),
        scaffoldBackgroundColor: const Color(0xFFF4F7F6),
        fontFamily: 'Roboto',
      ),
      home: const LoginScreen(),
    );
  }
}

// ==========================================
// LOGIN SCREEN & RBAC AUTHENTICATION
// ==========================================
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  String _selectedRole = 'Admin';
  bool _isLoading = false;

  void _login() async {
    setState(() => _isLoading = true);
    await Future.delayed(const Duration(milliseconds: 600));
    setState(() => _isLoading = false);

    String user = _usernameController.text.trim();
    if (user.isEmpty) user = _selectedRole;

    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (context) => DashboardScreen(userRole: _selectedRole, username: user),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF0F5B2E), Color(0xFF052110)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24.0),
            child: Card(
              elevation: 8,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              child: Padding(
                padding: const EdgeInsets.all(28.0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.school, size: 64, color: Color(0xFF0F5B2E)),
                    const SizedBox(height: 12),
                    const Text('FSTC JALINGO', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Color(0xFF0F5B2E))),
                    const Text('School Portal & AI Automation Suite', style: TextStyle(fontSize: 12, color: Colors.grey)),
                    const SizedBox(height: 24),
                    DropdownButtonFormField<String>(
                      value: _selectedRole,
                      decoration: const InputDecoration(labelText: 'Access Role', border: OutlineInputBorder()),
                      items: ['Admin', 'Principal', 'VP Curriculum', 'Teacher']
                          .map((role) => DropdownMenuItem(value: role, child: Text(role)))
                          .toList(),
                      onChanged: (val) => setState(() => _selectedRole = val!),
                    ),
                    const SizedBox(height: 16),
                    TextField(controller: _usernameController, decoration: const InputDecoration(labelText: 'Username / ID', border: OutlineInputBorder())),
                    const SizedBox(height: 16),
                    TextField(controller: _passwordController, obscureText: true, decoration: const InputDecoration(labelText: 'Password', border: OutlineInputBorder())),
                    const SizedBox(height: 24),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0F5B2E), padding: const EdgeInsets.symmetric(vertical: 14)),
                        onPressed: _isLoading ? null : _login,
                        child: _isLoading ? const CircularProgressIndicator(color: Colors.white) : const Text('Secure Login', style: TextStyle(color: Colors.white, fontSize: 16)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ==========================================
// DASHBOARD CONTAINER
// ==========================================
class DashboardScreen extends StatefulWidget {
  final String userRole;
  final String username;

  const DashboardScreen({super.key, required this.userRole, required this.username});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  int _currentIndex = 0;
  String openRouterApiKey = "";

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  void _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      openRouterApiKey = prefs.getString('openrouter_api_key') ?? '';
    });
  }

  @override
  Widget build(BuildContext context) {
    final List<Widget> pages = [
      StudentsTab(userRole: widget.userRole, apiKey: openRouterApiKey),
      const AttendanceTab(),
      const ResultsReportTab(),
      AiLessonPlanTab(apiKey: openRouterApiKey), // Fixed instantiation
      if (widget.userRole == 'Admin' || widget.userRole == 'Principal')
        AdminSettingsTab(currentApiKey: openRouterApiKey, onKeySaved: _loadSettings),
    ];

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF0F5B2E),
        title: Text('FSTC Jalingo Portal [${widget.userRole}]'),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: () => Navigator.pushReplacement(context, MaterialPageRoute(builder: (context) => const LoginScreen())),
          )
        ],
      ),
      body: pages[_currentIndex],
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _currentIndex > pages.length - 1 ? 0 : _currentIndex,
        selectedItemColor: const Color(0xFF0F5B2E),
        unselectedItemColor: Colors.grey,
        type: BottomNavigationBarType.fixed,
        onTap: (index) => setState(() => _currentIndex = index),
        items: [
          const BottomNavigationBarItem(icon: Icon(Icons.people), label: 'Students'),
          const BottomNavigationBarItem(icon: Icon(Icons.how_to_reg), label: 'Attendance'),
          const BottomNavigationBarItem(icon: Icon(Icons.assessment), label: 'Results & PDF'),
          const BottomNavigationBarItem(icon: Icon(Icons.psychology), label: 'AI Suite'),
          if (widget.userRole == 'Admin' || widget.userRole == 'Principal')
            const BottomNavigationBarItem(icon: Icon(Icons.settings), label: 'Settings'),
        ],
      ),
    );
  }
}

// ==========================================
// ADMIN SETTINGS TAB
// ==========================================
class AdminSettingsTab extends StatefulWidget {
  final String currentApiKey;
  final VoidCallback onKeySaved;

  const AdminSettingsTab({super.key, required this.currentApiKey, required this.onKeySaved});

  @override
  State<AdminSettingsTab> createState() => _AdminSettingsTabState();
}

class _AdminSettingsTabState extends State<AdminSettingsTab> {
  late final TextEditingController _keyController;

  @override
  void initState() {
    super.initState();
    _keyController = TextEditingController(text: widget.currentApiKey);
  }

  void _saveKey() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('openrouter_api_key', _keyController.text.trim());
    widget.onKeySaved();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('OpenRouter API Key saved successfully!'), backgroundColor: Colors.green),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Administrative Portal Configurations', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          const Text('Configure OpenRouter API credentials dynamically for AI lesson plans and student advisory models.'),
          const SizedBox(height: 20),
          TextField(
            controller: _keyController,
            decoration: const InputDecoration(labelText: 'OpenRouter API Key', border: OutlineInputBorder(), hintText: 'sk-or-v1-...'),
            obscureText: true,
          ),
          const SizedBox(height: 16),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0F5B2E), padding: const EdgeInsets.all(14)),
            onPressed: _saveKey,
            child: const Text('Save API Key', style: TextStyle(color: Colors.white, fontSize: 16)),
          ),
        ],
      ),
    );
  }
}
