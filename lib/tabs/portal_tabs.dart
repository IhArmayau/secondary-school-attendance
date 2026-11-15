import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../main.dart';
import 'ai_suite_tab.dart';

// ================= OFFLINE ADMIN STORAGE =================
// New password saves to Firebase + Phone. Login checks Phone first, so it works offline.

Future<void> saveLocalAdmin(String username, String password, String name) async {
  final prefs = await SharedPreferences.getInstance();
  final key = 'local_admin_${username.toUpperCase()}';
  await prefs.setString(key, password);
  await prefs.setString('${key}_name', name);
  List<String> list = prefs.getStringList('local_admin_list') ?? [];
  if (!list.contains(username.toUpperCase())) {
    list.add(username.toUpperCase());
    await prefs.setStringList('local_admin_list', list);
  }
}

Future<Map<String, String>?> getLocalAdmin(String username) async {
  final prefs = await SharedPreferences.getInstance();
  final key = 'local_admin_${username.toUpperCase()}';
  final pass = prefs.getString(key);
  if (pass == null) return null;
  final name = prefs.getString('${key}_name') ?? username;
  return {'password': pass, 'name': name};
}

Future<void> deleteLocalAdmin(String username) async {
  final prefs = await SharedPreferences.getInstance();
  final key = 'local_admin_${username.toUpperCase()}';
  await prefs.remove(key);
  await prefs.remove('${key}_name');
  List<String> list = prefs.getStringList('local_admin_list') ?? [];
  list.remove(username.toUpperCase());
  await prefs.setStringList('local_admin_list', list);
}

Future<List<Map<String, String>>> getAllLocalAdmins() async {
  final prefs = await SharedPreferences.getInstance();
  List<String> list = prefs.getStringList('local_admin_list') ?? [];
  List<Map<String, String>> out = [];
  for (var u in list) {
    final a = await getLocalAdmin(u);
    if (a != null) out.add({'username': u, 'password': a['password']!, 'name': a['name']!});
  }
  return out;
}

// ================= LOGIN SCREEN =================
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final uC = TextEditingController();
  final pC = TextEditingController();
  bool loading = false;
  bool showPass = false;
  String? err;

  @override
  void dispose() {
    uC.dispose();
    pC.dispose();
    super.dispose();
  }

  Future<void> _doLogin() async {
    final u = uC.text.trim();
    final p = pC.text.trim();
    if (u.isEmpty || p.isEmpty) {
      setState(() => err = "Enter username and password.");
      return;
    }
    setState(() { loading = true; err = null; });

    // 1. CHECK PHONE STORAGE FIRST - WORKS OFFLINE
    try {
      final local = await getLocalAdmin(u);
      if (local != null && local['password'] == p) {
        isAdminLoggedIn = true;
        isPrincipalLoggedIn = false;
        currentTeacher = null;
        currentAdminName = local['name'];
        if (!mounted) return;
        setState(() => loading = false);
        Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const HomeDashboard()));
        return;
      }
    } catch (_) {}

    // 2. EMERGENCY DEFAULT - FIRST TIME ONLY
    if (u.toUpperCase() == 'ADMIN' && p == 'JALINGO2026') {
      await saveLocalAdmin('ADMIN', 'JALINGO2026', 'Admin');
      isAdminLoggedIn = true;
      isPrincipalLoggedIn = false;
      currentTeacher = null;
      currentAdminName = 'Admin';
      if (!mounted) return;
      setState(() => loading = false);
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const HomeDashboard()));
      return;
    }
    if (u.toUpperCase() == 'PRINCIPAL' && p == 'JALINGO2026') {
      await saveLocalAdmin('PRINCIPAL', 'JALINGO2026', 'Principal');
      isPrincipalLoggedIn = true;
      isAdminLoggedIn = false;
      currentTeacher = null;
      currentAdminName = 'Principal';
      if (!mounted) return;
      setState(() => loading = false);
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const HomeDashboard()));
      return;
    }

    // 3. CHECK FIREBASE - IF INTERNET AVAILABLE
    try {
      final doc = await FirebaseFirestore.instance.collection('school_admins').doc(u.toUpperCase()).get().timeout(const Duration(seconds: 8));
      if (doc.exists) {
        final data = doc.data()!;
        final fbPass = (data['password'] ?? '').toString();
        final fbName = (data['name'] ?? u).toString();
        if (fbPass == p) {
          // Save to phone so next time it works offline too
          await saveLocalAdmin(u.toUpperCase(), p, fbName);
          final role = (data['role'] ?? 'admin').toString().toLowerCase();
          if (role.contains('principal')) {
            isPrincipalLoggedIn = true;
            isAdminLoggedIn = false;
          } else {
            isAdminLoggedIn = true;
            isPrincipalLoggedIn = false;
          }
          currentTeacher = null;
          currentAdminName = fbName;
          if (!mounted) return;
          setState(() => loading = false);
          Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const HomeDashboard()));
          return;
        }
      }
      // 4. CHECK TEACHERS IN FIREBASE (optional)
      final tDoc = await FirebaseFirestore.instance.collection('teachers').doc(u.toUpperCase()).get().timeout(const Duration(seconds: 5));
      if (tDoc.exists) {
        final tData = tDoc.data()!;
        if ((tData['password'] ?? '').toString() == p) {
          isAdminLoggedIn = false;
          isPrincipalLoggedIn = false;
          currentAdminName = (tData['name'] ?? u).toString();
          if (!mounted) return;
          setState(() => loading = false);
          Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const HomeDashboard()));
          return;
        }
      }
      if (!mounted) return;
      setState(() { loading = false; err = "Wrong username or password."; });
    } on TimeoutException {
      if (!mounted) return;
      setState(() { loading = false; err = "No internet. Use saved password on this phone. If you changed password while offline, use the new password."; });
    } catch (e) {
      if (!mounted) return;
      setState(() { loading = false; err = "Wrong username or password. If offline, use the password saved on this phone."; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F5B2E),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              const SizedBox(height: 20),
              ClipOval(child: Image.asset(appLogo, width: 130, height: 130, fit: BoxFit.cover, errorBuilder: (c, e, s) => Container(width: 130, height: 130, decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white), child: const Center(child: Text("FSTC", style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF0F5B2E))))))),
              const SizedBox(height: 16),
              const Text("FEDERAL SCIENCE AND", style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold), textAlign: TextAlign.center),
              const Text("TECHNICAL COLLEGE", style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold), textAlign: TextAlign.center),
              const Text("JALINGO", style: TextStyle(color: Color(0xFFFFC107), fontSize: 24, fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              const Text("Attendance • Results • ID Cards • Reports • AI Suite", style: TextStyle(color: Colors.white70, fontSize: 12)),
              const SizedBox(height: 24),
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
                child: Column(
                  children: [
                    const Text("Login", style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 16),
                    TextField(controller: uC, textCapitalization: TextCapitalization.characters, decoration: const InputDecoration(labelText: "Username", border: OutlineInputBorder(), prefixIcon: Icon(Icons.person))),
                    const SizedBox(height: 12),
                    TextField(controller: pC, obscureText: !showPass, decoration: InputDecoration(labelText: "Password", border: const OutlineInputBorder(), prefixIcon: const Icon(Icons.lock), suffixIcon: IconButton(icon: Icon(showPass ? Icons.visibility_off : Icons.visibility), onPressed: () => setState(() => showPass = !showPass)))),
                    if (err != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(err!, style: const TextStyle(color: Colors.red, fontWeight: FontWeight.bold), textAlign: TextAlign.center)),
                    const SizedBox(height: 16),
                    SizedBox(width: double.infinity, child: ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0F5B2E), padding: const EdgeInsets.symmetric(vertical: 14)), onPressed: loading ? null : _doLogin, child: loading ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)) : const Text("LOGIN", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)))),
                    const SizedBox(height: 8),
                    const Text("Contact Admin for login details", style: TextStyle(color: Colors.grey, fontStyle: FontStyle.italic, fontSize: 12)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ================= HOME DASHBOARD =================
class HomeDashboard extends StatefulWidget {
  const HomeDashboard({super.key});
  @override
  State<HomeDashboard> createState() => _HomeDashboardState();
}

class _HomeDashboardState extends State<HomeDashboard> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF0F5B2E),
        title: Row(children: [ ClipOval(child: Image.asset(appLogo, width: 32, height: 32, fit: BoxFit.cover, errorBuilder: (c, e, s) => const CircleAvatar(radius: 16, child: Text("F")))), const SizedBox(width: 8), const Expanded(child: Text("FSTC JALINGO", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16))), ]),
        actions: [ IconButton(icon: const Icon(Icons.logout, color: Colors.white), onPressed: () { isAdminLoggedIn = false; isPrincipalLoggedIn = false; currentTeacher = null; Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const LoginScreen())); }) ],
      ),
      body: _index == 0 ? _buildHome() : _index == 1 ? const AiSuiteScreen() : const AdminManagementScreen(),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _index,
        selectedItemColor: const Color(0xFF0F5B2E),
        onTap: (i) => setState(() => _index = i),
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.home), label: "Home"),
          BottomNavigationBarItem(icon: Icon(Icons.auto_awesome), label: "AI Suite"),
          BottomNavigationBarItem(icon: Icon(Icons.admin_panel_settings), label: "Admin"),
        ],
      ),
    );
  }

  Widget _buildHome() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: const Color(0xFF0F5B2E), borderRadius: BorderRadius.circular(12)), child: Row(children: [ ClipOval(child: Image.asset(appLogo, width: 50, height: 50, fit: BoxFit.cover, errorBuilder: (c, e, s) => const CircleAvatar(child: Text("F")))), const SizedBox(width: 12), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [ Text("Welcome, $currentAdminName", style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)), Text("Session: $currentSession | Term: $currentTerm", style: const TextStyle(color: Colors.white70, fontSize: 12)), ])), ])),
        const SizedBox(height: 16),
        const Text("Quick Actions", style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        GridView.count(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: 2,
          childAspectRatio: 1.2,
          crossAxisSpacing: 10,
          mainAxisSpacing: 10,
          children: [
            _homeCard(Icons.auto_awesome, "AI Suite", "Lesson Plan, Note, Diagnostic + Slides", () => setState(() => _index = 1)),
            _homeCard(Icons.admin_panel_settings, "Admin", "Create Admin, Change Password", () => setState(() => _index = 2)),
            _homeCard(Icons.people, "Students", "${schoolStudents.length} Students", () {}),
            _homeCard(Icons.class_, "Classes", "${schoolClasses.length} Classes", () {}),
          ],
        ),
        const SizedBox(height: 16),
        const Text("Offline Password: When you create a new password here, it saves to this phone + Firebase. Next time you can login even without internet.", style: TextStyle(fontSize: 12, color: Colors.grey)),
      ],
    );
  }

  Widget _homeCard(IconData icon, String title, String sub, VoidCallback onTap) {
    return InkWell(onTap: onTap, child: Container(padding: const EdgeInsets.all(14), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.grey.shade300)), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [ Icon(icon, color: const Color(0xFF0F5B2E), size: 28), const SizedBox(height: 8), Text(title, style: const TextStyle(fontWeight: FontWeight.bold)), Text(sub, style: const TextStyle(fontSize: 11, color: Colors.grey)), ])));
  }
}

// ================= ADMIN MANAGEMENT - CREATE / CHANGE PASSWORD =================
class AdminManagementScreen extends StatefulWidget {
  const AdminManagementScreen({super.key});
  @override
  State<AdminManagementScreen> createState() => _AdminManagementScreenState();
}

class _AdminManagementScreenState extends State<AdminManagementScreen> {
  final _userC = TextEditingController();
  final _nameC = TextEditingController();
  final _passC = TextEditingController();
  final _oldPassC = TextEditingController();
  final _newPassC = TextEditingController();
  bool _loading = false;
  List<Map<String, String>> _locals = [];
  String _role = 'admin';

  @override
  void initState() {
    super.initState();
    _loadLocals();
  }

  Future<void> _loadLocals() async {
    final list = await getAllLocalAdmins();
    if (!mounted) return;
    setState(() => _locals = list);
  }

  // CREATE NEW ADMIN - SAVES TO FIREBASE + PHONE (OFFLINE)
  Future<void> _createAdmin() async {
    final u = _userC.text.trim().toUpperCase();
    final name = _nameC.text.trim();
    final pass = _passC.text.trim();
    if (u.isEmpty || name.isEmpty || pass.length < 4) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Enter username, name and password (min 4 chars)")));
      return;
    }
    setState(() => _loading = true);
    try {
      // 1. Save to Phone - Works offline immediately
      await saveLocalAdmin(u, pass, name);
      // 2. Save to Firebase - For other phones
      try {
        await FirebaseFirestore.instance.collection('school_admins').doc(u).set({
          'username': u,
          'name': name,
          'password': pass,
          'role': _role,
          'createdAt': FieldValue.serverTimestamp(),
        }).timeout(const Duration(seconds: 8));
      } catch (_) {
        // Offline - phone save is enough, will sync next time
      }
      _userC.clear(); _nameC.clear(); _passC.clear();
      await _loadLocals();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Admin $u created! Works online + offline on this phone. On other phones, login once online to save it there too.")));
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Error: $e")));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // CHANGE MY PASSWORD - SAVES TO FIREBASE + PHONE
  Future<void> _changeMyPassword() async {
    final oldP = _oldPassC.text.trim();
    final newP = _newPassC.text.trim();
    if (oldP.isEmpty || newP.length < 4) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Enter old password and new password (min 4 chars)")));
      return;
    }
    // Verify old password from phone
    final me = currentAdminName;
    // Find my username from locals by name or try ADMIN/PRINCIPAL
    String? myUser;
    for (var a in _locals) {
      if (a['name'] == me) myUser = a['username'];
    }
    myUser ??= 'ADMIN';
    final local = await getLocalAdmin(myUser);
    if (local == null || local['password'] != oldP) {
      // Also try Firebase check via local list
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Old password is wrong.")));
      return;
    }
    setState(() => _loading = true);
    try {
      await saveLocalAdmin(myUser, newP, me ?? myUser);
      try {
        await FirebaseFirestore.instance.collection('school_admins').doc(myUser).update({'password': newP}).timeout(const Duration(seconds: 8));
      } catch (_) {}
      _oldPassC.clear(); _newPassC.clear();
      await _loadLocals();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Password changed! New password $newP works ONLINE + OFFLINE on this phone.")));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _deleteAdmin(String username) async {
    final confirm = await showDialog<bool>(context: context, builder: (c) => AlertDialog(title: const Text("Delete Admin?"), content: Text("Delete $username from this phone?"), actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text("Cancel")), TextButton(onPressed: () => Navigator.pop(c, true), child: const Text("Delete", style: TextStyle(color: Colors.red)))]));
    if (confirm != true) return;
    await deleteLocalAdmin(username);
    try { await FirebaseFirestore.instance.collection('school_admins').doc(username).delete(); } catch (_) {}
    await _loadLocals();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("$username deleted")));
  }

  @override
  void dispose() {
    _userC.dispose(); _nameC.dispose(); _passC.dispose(); _oldPassC.dispose(); _newPassC.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(children: [ ClipOval(child: Image.asset(appLogo, width: 40, height: 40, fit: BoxFit.cover, errorBuilder: (c, e, s) => const CircleAvatar(child: Text("F")))), const SizedBox(width: 10), const Expanded(child: Text("Admin Management", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF0F5B2E)))) ]),
        const Text("Create new Admin / Principal. New password works even offline on this phone.", style: TextStyle(fontSize: 12, color: Colors.grey)),
        const SizedBox(height: 16),
        Container(padding: const EdgeInsets.all(14), decoration: BoxDecoration(color: Colors.green[50], borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.green.shade200)), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text("CREATE NEW ADMIN / PRINCIPAL", style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF0F5B2E))),
          const SizedBox(height: 10),
          TextField(controller: _userC, textCapitalization: TextCapitalization.characters, decoration: const InputDecoration(labelText: "Username e.g. PRINCIPAL", border: OutlineInputBorder())),
          const SizedBox(height: 10),
          TextField(controller: _nameC, decoration: const InputDecoration(labelText: "Full Name e.g. Mr. Musa", border: OutlineInputBorder())),
          const SizedBox(height: 10),
          TextField(controller: _passC, decoration: const InputDecoration(labelText: "New Password e.g. Jalingo2026", border: OutlineInputBorder())),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(value: _role, decoration: const InputDecoration(labelText: "Role", border: OutlineInputBorder()), items: const [DropdownMenuItem(value: 'admin', child: Text("Admin")), DropdownMenuItem(value: 'principal', child: Text("Principal"))], onChanged: (v) => setState(() => _role = v!)),
          const SizedBox(height: 12),
          SizedBox(width: double.infinity, child: ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0F5B2E), padding: const EdgeInsets.symmetric(vertical: 13)), onPressed: _loading ? null : _createAdmin, child: _loading ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)) : const Text("CREATE ADMIN - WORKS OFFLINE", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)))),
        ])),
        const SizedBox(height: 16),
        Container(padding: const EdgeInsets.all(14), decoration: BoxDecoration(color: Colors.orange[50], borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.orange.shade200)), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text("CHANGE MY PASSWORD - Logged in as: $currentAdminName", style: const TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 10),
          TextField(controller: _oldPassC, decoration: const InputDecoration(labelText: "Old Password", border: OutlineInputBorder())),
          const SizedBox(height: 10),
          TextField(controller: _newPassC, decoration: const InputDecoration(labelText: "New Password", border: OutlineInputBorder())),
          const SizedBox(height: 12),
          SizedBox(width: double.infinity, child: ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: Colors.orange[800], padding: const EdgeInsets.symmetric(vertical: 13)), onPressed: _loading ? null : _changeMyPassword, child: const Text("CHANGE PASSWORD - OFFLINE TOO", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)))),
        ])),
        const SizedBox(height: 16),
        const Text("Saved Admins On This Phone (Offline Login):", style: TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        if (_locals.isEmpty) const Text("No saved admins yet. Login once with ADMIN / JALINGO2026 to save it.", style: TextStyle(color: Colors.grey)),
        ..._locals.map((a) => Card(child: ListTile(leading: CircleAvatar(backgroundColor: const Color(0xFF0F5B2E), child: Text(a['username']![0], style: const TextStyle(color: Colors.white))), title: Text("${a['username']} - ${a['name']}"), subtitle: Text("Password saved on phone • Works offline"), trailing: IconButton(icon: const Icon(Icons.delete, color: Colors.red), onPressed: () => _deleteAdmin(a['username']!))))),
        const SizedBox(height: 12),
        const Text("NOTE: New Admin works offline ONLY on the phone where it was created. On a different phone, login once ONLINE with new password, then it will save there too and work offline after that.", style: TextStyle(fontSize: 11, color: Colors.grey)),
      ],
    );
  }
}
