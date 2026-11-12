import 'dart:io';
import 'dart:ui' as ui;
import 'dart:typed_data';
import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart';
import 'package:share_plus/share_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:gal/gal.dart';
import 'package:image_picker/image_picker.dart';
import 'package:excel/excel.dart' hide Border;
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();
  runApp(const DL4AllApp());
}

const String developerPhone = '08065395103';
const String appLogo = 'assets/icon/dl4all_logo.jpeg';

class AttendanceRecord {
  final String name;
  final String code;
  final String batch;
  final String time;
  final String date;
  final String meetingCode;

  AttendanceRecord({
    required this.name,
    required this.code,
    required this.batch,
    required this.time,
    required this.date,
    required this.meetingCode,
  });

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'code': code,
      'batch': batch,
      'time': time,
      'date': date,
      'meetingCode': meetingCode,
      'timestamp': FieldValue.serverTimestamp(),
    };
  }

  factory AttendanceRecord.fromMap(Map<String, dynamic> map) {
    return AttendanceRecord(
      name: map['name'] ?? '',
      code: map['code'] ?? '',
      batch: map['batch'] ?? '',
      time: map['time'] ?? '',
      date: map['date'] ?? '',
      meetingCode: map['meetingCode'] ?? '',
    );
  }
}

class DL4AllApp extends StatelessWidget {
  const DL4AllApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'DL4ALL Attendance',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.green),
        useMaterial3: true,
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
          ),
        ),
      ),
      home: const HomeScreen(),
    );
  }
}

// ---------------- HOME ----------------
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7FBF7),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.info_outline, color: Colors.green),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AboutScreen())),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                const SizedBox(height: 6),
                Container(
                  width: 150,
                  height: 150,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    boxShadow: [BoxShadow(color: Colors.green.withOpacity(0.15), blurRadius: 20, offset: const Offset(0, 8))],
                    border: Border.all(color: Colors.green.shade100, width: 3),
                  ),
                  child: ClipOval(child: Image.asset(appLogo, width: 130, height: 130, fit: BoxFit.contain)),
                ),
                const SizedBox(height: 16),
                const Text("DL4ALL", style: TextStyle(fontSize: 44, fontWeight: FontWeight.w900, color: Colors.green, letterSpacing: 1)),
                const Text("Digital Literacy For All", style: TextStyle(fontSize: 16, color: Colors.black54, fontWeight: FontWeight.w500)),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                  decoration: BoxDecoration(color: Colors.green, borderRadius: BorderRadius.circular(20)),
                  child: const Text("JALINGO CDS GROUP", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, letterSpacing: 0.5)),
                ),
                const SizedBox(height: 32),
                SizedBox(
                  width: double.infinity, height: 56,
                  child: ElevatedButton.icon(
                    icon: const Icon(Icons.verified_user, size: 22),
                    label: const Text("I AM LEADER", style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                    style: ElevatedButton.styleFrom(backgroundColor: Colors.green, foregroundColor: Colors.white, elevation: 3),
                    onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LeaderLoginScreen())),
                  ),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity, height: 56,
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.person, size: 22),
                    label: const Text("I AM MEMBER", style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                    style: OutlinedButton.styleFrom(foregroundColor: Colors.blue, side: const BorderSide(color: Colors.blue, width: 1.5), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30))),
                    onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MemberScreen())),
                  ),
                ),
                const SizedBox(height: 40),
                const Divider(),
                const SizedBox(height: 10),
                const Text("© 2026 DL4ALL - Jalingo | Taraba State", style: TextStyle(color: Colors.black54, fontSize: 12, fontWeight: FontWeight.bold), textAlign: TextAlign.center),
                const SizedBox(height: 12),
                TextButton(
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AboutScreen())),
                  child: const Text("About DL4ALL", style: TextStyle(color: Colors.green, fontWeight: FontWeight.bold)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------- ABOUT ----------------
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});
  Widget _sectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: Colors.green, letterSpacing: 0.5)),
    );
  }
  Widget _personCard({required String role, required String name, bool highlight = false}) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: highlight ? Colors.green.shade50 : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: highlight ? Colors.green.shade200 : Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(role.toUpperCase(), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: Colors.green.shade700, letterSpacing: 0.5)),
          const SizedBox(height: 4),
          Text(name, style: TextStyle(fontSize: highlight ? 17 : 16, fontWeight: highlight ? FontWeight.w900 : FontWeight.bold, color: Colors.black87)),
        ],
      ),
    );
  }
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("About DL4ALL"), backgroundColor: Colors.green, foregroundColor: Colors.white, centerTitle: true),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Column(
                children: [
                  Container(
                    width: 110, height: 110, padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, border: Border.all(color: Colors.green.shade100, width: 3)),
                    child: ClipOval(child: Image.asset(appLogo, width: 94, height: 94, fit: BoxFit.contain)),
                  ),
                  const SizedBox(height: 16),
                  const Text("DL4ALL - Jalingo", style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Colors.green)),
                  const Text("Digital Literacy For All", style: TextStyle(color: Colors.black54)),
                ],
              ),
            ),
            const SizedBox(height: 24),
            const Divider(),
            const SizedBox(height: 16),
            _sectionTitle("ABOUT DL4ALL"),
            const Text(
              "DL4ALL - Digital Literacy For All is a Community Development Service (CDS) under the National Youth Service Corps (NYSC), aimed at training corps members and community members on basic digital skills, computer literacy, and safe use of the internet.",
              style: TextStyle(fontSize: 14, height: 1.5, color: Colors.black87),
            ),
            const SizedBox(height: 24),
            _sectionTitle("CDS SCHEDULE"),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: Colors.green.shade50, borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.green.shade100)),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text("CDS Day: Every Wednesday", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                  SizedBox(height: 4),
                  Text("Time: 10:00 AM - 12:00 PM", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                  SizedBox(height: 4),
                  Text("Venue: NYSC Secretariat, Hammaruwa Way, Jalingo", style: TextStyle(fontSize: 14)),
                ],
              ),
            ),
            const SizedBox(height: 24),
            _sectionTitle("OUR OFFICE"),
            const Text(
              "DL4ALL CDS Office,\nNYSC Secretariat, Hammaruwa Way, Jalingo,\nTaraba State.",
              style: TextStyle(fontSize: 14, height: 1.5, color: Colors.black87),
            ),
            const SizedBox(height: 24),
            const Divider(),
            const SizedBox(height: 16),
            _sectionTitle("NYSC LEADERSHIP (TARABA STATE)"),
            _personCard(role: "NYSC State Coordinator", name: "Mr. Ella Aji Williams"),
            _personCard(role: "Zonal Inspector", name: "Mr. Yakubu Bitrus"),
            _personCard(role: "LGI - Jalingo", name: "Mr. Lafal Clement"),
            _personCard(role: "DL4ALL Schedule Officer", name: "Mr. Eze Ikechukwu"),
            const SizedBox(height: 12),
            const Divider(),
            const SizedBox(height: 16),
            _sectionTitle("DL4ALL LEADERSHIP (JALINGO)"),
            const Text("Elected 21st October 2026", style: TextStyle(color: Colors.grey, fontSize: 12, fontStyle: FontStyle.italic)),
            const SizedBox(height: 12),
            _personCard(role: "President", name: "IDAJILI JOHN OJOCHEGBE", highlight: true),
            _personCard(role: "Vice President", name: "Abdulganiyu Nafisat"),
            _personCard(role: "General Secretary", name: "Obas Deborah Bosede"),
            _personCard(role: "Assistant General Secretary", name: "Clementine Anthony"),
            _personCard(role: "Treasurer", name: "Kenger Kagher"),
            _personCard(role: "Financial Secretary", name: "Solomon Mchiater Ibo"),
            _personCard(role: "Welfare Secretary", name: "Aikoye Iko-Ojo Loveth"),
            _personCard(role: "Project Manager", name: "HABIBU ARMAYAU ISAH", highlight: true),
            _personCard(role: "Provost", name: "Emmanuel Joshua Godwin"),
            _personCard(role: "Director of Socials", name: "Maimunat Muhammed Babale"),
            _personCard(role: "Head of Hackathon", name: "Israel Igbana"),
            _personCard(role: "Head of School Adoption", name: "Ali Emmanuel"),
            _personCard(role: "PRO I", name: "Ritgak Aaron Meji"),
            _personCard(role: "PRO II", name: "Michael Abednego"),
            const SizedBox(height: 12),
            const Divider(),
            const SizedBox(height: 16),
            _sectionTitle("APP DEVELOPER"),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: Colors.green.shade50, borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.green.shade200)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text("APP DEVELOPED BY", style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: Colors.green, letterSpacing: 0.5)),
                  const SizedBox(height: 6),
                  const Text("HABIBU ARMAYAU ISAH", style: TextStyle(fontWeight: FontWeight.w900, fontSize: 19)),
                  const SizedBox(height: 4),
                  const Text("TR/26B/1651  |  DL4ALL Project Manager", style: TextStyle(color: Colors.green, fontWeight: FontWeight.bold, fontSize: 13)),
                  const SizedBox(height: 12),
                  GestureDetector(
                    onTap: () {
                      Clipboard.setData(const ClipboardData(text: developerPhone));
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Developer number copied'), duration: Duration(seconds: 2)));
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: Colors.green.shade100)),
                      child: Text("Developer Contact: $developerPhone  •  Tap to copy", style: const TextStyle(color: Colors.green, fontWeight: FontWeight.bold, fontSize: 13)),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            const Divider(),
            const SizedBox(height: 12),
            const Center(child: Text("Version 1.0.0+9", textAlign: TextAlign.center, style: TextStyle(color: Colors.grey, fontSize: 12))),
            const SizedBox(height: 8),
            const Center(child: Text("© 2026 DL4ALL - Jalingo | Real Impact, Not Just Numbers", textAlign: TextAlign.center, style: TextStyle(color: Colors.grey, fontSize: 11))),
          ],
        ),
      ),
    );
  }
}

// ---------------- LEADER LOGIN ----------------
class LeaderLoginScreen extends StatefulWidget {
  const LeaderLoginScreen({super.key});
  @override
  State<LeaderLoginScreen> createState() => _LeaderLoginScreenState();
}
class _LeaderLoginScreenState extends State<LeaderLoginScreen> {
  final userController = TextEditingController();
  final passController = TextEditingController();
  String status = "";
  bool isLoading = false;
  bool showPassword = false;

  void login() async {
    final username = userController.text.trim().toUpperCase();
    final password = passController.text.trim();

    if (username.isEmpty || password.isEmpty) {
      setState(() => status = "Enter Username and Password");
      return;
    }
    setState(() { isLoading = true; status = ""; });

    try {
      final docSnap = await FirebaseFirestore.instance
          .collection('app_config')
          .doc('leader_auth')
          .get();

      if (docSnap.exists) {
        String expectedUsername = docSnap.data()?['username'] ?? "DL4ALL";
        String expectedPassword = docSnap.data()?['password'] ?? "";

        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('cached_leader_user', expectedUsername);
        await prefs.setString('cached_leader_pass', expectedPassword);

        if (username == expectedUsername && password == expectedPassword) {
          if (!mounted) return;
          Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const LeaderScreen()));
        } else {
          setState(() {
            isLoading = false;
            status = "Wrong Username or Password";
          });
        }
      } else {
        await _verifyWithLocalCache(username, password);
      }
    } catch (e) {
      await _verifyWithLocalCache(username, password);
    }
  }

  Future<void> _verifyWithLocalCache(String username, String password) async {
    final prefs = await SharedPreferences.getInstance();
    String expectedUsername = prefs.getString('cached_leader_user') ?? "DL4ALL";
    String expectedPassword = prefs.getString('cached_leader_pass') ?? "JALINGO2026";

    if (username == expectedUsername && password == expectedPassword) {
      if (!mounted) return;
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const LeaderScreen()));
    } else {
      setState(() {
        isLoading = false;
        status = "Wrong Username or Password (Offline mode)";
      });
    }
  }

  @override
  void dispose() {
    userController.dispose();
    passController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Leader Login"), backgroundColor: Colors.green, foregroundColor: Colors.white, centerTitle: true),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 120, height: 120, padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, border: Border.all(color: Colors.green.shade100, width: 3), boxShadow: [BoxShadow(color: Colors.green.withOpacity(0.12), blurRadius: 15, offset: const Offset(0, 6))]),
              child: ClipOval(child: Image.asset(appLogo, width: 104, height: 104, fit: BoxFit.contain)),
            ),
            const SizedBox(height: 16),
            const Text("LEADER ONLY", style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: Colors.green)),
            const SizedBox(height: 30),
            TextField(
              controller: userController,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(labelText: "Username", hintText: "DL4ALL", border: OutlineInputBorder(), prefixIcon: Icon(Icons.person)),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: passController,
              obscureText: !showPassword,
              decoration: InputDecoration(
                labelText: "Password",
                border: const OutlineInputBorder(),
                prefixIcon: const Icon(Icons.lock),
                suffixIcon: IconButton(
                  icon: Icon(showPassword ? Icons.visibility : Icons.visibility_off),
                  onPressed: () => setState(() => showPassword = !showPassword),
                ),
              ),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity, height: 54,
              child: ElevatedButton(
                onPressed: isLoading ? null : login,
                style: ElevatedButton.styleFrom(backgroundColor: Colors.green, foregroundColor: Colors.white),
                child: isLoading ? const CircularProgressIndicator(color: Colors.white) : const Text("LOGIN AS LEADER", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              ),
            ),
            const SizedBox(height: 16),
            if (status.isNotEmpty) Text(status, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.red)),
          ],
        ),
      ),
    );
  }
}

// ---------------- LEADER ----------------
class LeaderScreen extends StatefulWidget {
  const LeaderScreen({super.key});
  @override
  State<LeaderScreen> createState() => _LeaderScreenState();
}
class _LeaderScreenState extends State<LeaderScreen> {
  String status = "";
  int tabIndex = 0;
  String sessionCode = "";
  String wallQrData = "";
  bool _backupScanLocked = false;
  String _lastScannedCode = "";
  final GlobalKey _wallQrKey = GlobalKey();
  bool isSavingWallQr = false;
  Timer? _statusTimer;
  String savedSessionCode = "";
  bool hasSavedSession = false;
  String _lastMarkedName = "";
  bool _showMarkedPopup = false;
  String searchQuery = "";
  final searchController = TextEditingController();
  final List<String> batchOrder = ['A1', 'A2', 'B1', 'B2', 'C1', 'C2'];
  List<AttendanceRecord> attendanceList = [];
  StreamSubscription? _attendanceSubscription;

  void showMsg(String msg) {
    _statusTimer?.cancel();
    setState(() => status = msg);
    _statusTimer = Timer(const Duration(seconds: 3), () {
      if (!mounted) return;
      setState(() => status = "");
    });
  }

  @override
  void initState() {
    super.initState();
    _loadSavedSession();
  }

  @override
  void dispose() {
    _statusTimer?.cancel();
    _attendanceSubscription?.cancel();
    searchController.dispose();
    super.dispose();
  }

  String getTodayDate() {
    final now = DateTime.now();
    return "${now.day.toString().padLeft(2, '0')}/${now.month.toString().padLeft(2, '0')}/${now.year}";
  }

  Future<void> _saveSession() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('dl4all_session_date', getTodayDate());
    await prefs.setString('dl4all_session_code', sessionCode);
  }

  Future<void> _clearSavedSession() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('dl4all_session_date');
    await prefs.remove('dl4all_session_code');
  }

  Future<void> _loadSavedSession() async {
    final prefs = await SharedPreferences.getInstance();
    final String? savedDate = prefs.getString('dl4all_session_date');
    final String? savedCode = prefs.getString('dl4all_session_code');
    if (savedDate == getTodayDate() && savedCode != null && savedCode.isNotEmpty) {
      if (!mounted) return;
      setState(() {
        savedSessionCode = savedCode;
        hasSavedSession = true;
      });
      _listenToLiveAttendance(savedCode);
    } else {
      if (savedDate != null && savedDate != getTodayDate()) {
        await _clearSavedSession();
      }
    }
  }

  void _listenToLiveAttendance(String code) {
    _attendanceSubscription?.cancel();
    _attendanceSubscription = FirebaseFirestore.instance
        .collection('attendance_records')
        .where('date', isEqualTo: getTodayDate())
        .snapshots()
        .listen((snapshot) {
      final records = snapshot.docs.map((doc) => AttendanceRecord.fromMap(doc.data())).toList();
      if (mounted) {
        setState(() {
          attendanceList = records;
        });
      }
    }, onError: (e) {
      showMsg("Connection issue: ${e.toString()}");
    });
  }

  void _generateSession() {
    final rnd = Random();
    sessionCode = (1000 + rnd.nextInt(9000)).toString();
  }

  void start() async {
    final prefs = await SharedPreferences.getInstance();
    final String? savedDate = prefs.getString('dl4all_session_date');
    final String? savedCode = prefs.getString('dl4all_session_code');
    if (savedDate == getTodayDate() && savedCode != null && savedCode.isNotEmpty) {
      sessionCode = savedCode;
    } else {
      _generateSession();
      await _saveSession();
    }
    _listenToLiveAttendance(sessionCode);
    setState(() {
      wallQrData = "DL4ALL|$sessionCode";
      hasSavedSession = true;
      savedSessionCode = sessionCode;
      tabIndex = 0;
    });
    showMsg("Session Live: $sessionCode");
  }

  void startNewSession() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text("Start New Session?"),
        content: const Text("This will generate a new Meeting Code."),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text("CANCEL")),
          ElevatedButton(
            onPressed: () => Navigator.pop(c, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
            child: const Text("YES, NEW CODE"),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    await _clearSavedSession();
    _generateSession();
    await _saveSession();
    _listenToLiveAttendance(sessionCode);
    setState(() {
      wallQrData = "DL4ALL|$sessionCode";
      hasSavedSession = true;
      savedSessionCode = sessionCode;
      tabIndex = 0;
    });
  }

  void onBackupScan(BarcodeCapture capture) async {
    if (_backupScanLocked) return;
    final String? code = capture.barcodes.first.rawValue;
    if (code == null || !code.startsWith("DL4ALL-MEMBER|")) return;
    if (code == _lastScannedCode) return;
    _backupScanLocked = true;
    _lastScannedCode = code;
    final parts = code.split("|");
    if (parts.length < 4) {
      _backupScanLocked = false;
      return;
    }
    final name = parts[1];
    final memberCode = parts[2].toUpperCase();
    final batch = parts[3];
    final now = DateTime.now();
    final time = "${now.hour}:${now.minute.toString().padLeft(2, '0')}";
    final date = getTodayDate();
    
    final docId = "${date.replaceAll('/', '-')}_${memberCode.replaceAll('/', '-')}";
    final docRef = FirebaseFirestore.instance.collection('attendance_records').doc(docId);
    
    final docSnap = await docRef.get();
    if (docSnap.exists) {
      HapticFeedback.heavyImpact();
      SystemSound.play(SystemSoundType.alert);
      setState(() {
        _lastMarkedName = "$name\nALREADY MARKED";
        _showMarkedPopup = true;
      });
      showMsg("$memberCode already marked");
    } else {
      final newRecord = AttendanceRecord(
        name: name,
        code: memberCode,
        batch: batch,
        time: time,
        date: date,
        meetingCode: sessionCode.isEmpty ? savedSessionCode : sessionCode,
      );
      await docRef.set(newRecord.toMap());
      
      HapticFeedback.vibrate();
      SystemSound.play(SystemSoundType.click);
      Future.delayed(const Duration(milliseconds: 300), () {
        SystemSound.play(SystemSoundType.click);
        HapticFeedback.vibrate();
      });
      setState(() {
        _lastMarkedName = "$name\n$memberCode - Batch $batch";
        _showMarkedPopup = true;
      });
      showMsg("$name marked");
    }
    Future.delayed(const Duration(milliseconds: 2500), () {
      if (mounted) setState(() => _showMarkedPopup = false);
    });
    Future.delayed(const Duration(seconds: 2), () {
      _backupScanLocked = false;
      _lastScannedCode = "";
    });
  }

  void copyList() {
    if (attendanceList.isEmpty) {
      showMsg("No attendance yet");
      return;
    }
    String text = "DL4ALL JALINGO ATTENDANCE - ${getTodayDate()}\n\n";
    for (var batch in batchOrder) {
      final group = attendanceList.where((e) => e.batch == batch).toList();
      if (group.isEmpty) continue;
      text += "BATCH $batch - ${group.length} Present\n";
      for (int i = 0; i < group.length; i++) {
        text += "${i + 1}. ${group[i].name} | ${group[i].code} | Batch ${group[i].batch} | ${group[i].date} | ${group[i].time}\n";
      }
      text += "\n";
    }
    Clipboard.setData(ClipboardData(text: text));
    showMsg("Copied");
  }

  void exportToExcel() async {
    if (attendanceList.isEmpty) {
      showMsg("No attendance yet");
      return;
    }
    try {
      var excel = Excel.createExcel();
      Sheet sheet = excel['DL4ALL Attendance'];
      excel.setDefaultSheet('DL4ALL Attendance');

      sheet.appendRow([
        TextCellValue('S/N'),
        TextCellValue('Full Name'),
        TextCellValue('State Code'),
        TextCellValue('Batch'),
        TextCellValue('Date'),
        TextCellValue('Time Marked'),
      ]);

      for (int col = 0; col < 6; col++) {
        var cell = sheet.cell(CellIndex.indexByColumnRow(columnIndex: col, rowIndex: 0));
        cell.cellStyle = CellStyle(bold: true, backgroundColorHex: ExcelColor.green, fontColorHex: ExcelColor.white);
      }

      int sn = 1;
      for (var batch in batchOrder) {
        final group = attendanceList.where((e) => e.batch == batch).toList();
        for (var r in group) {
          sheet.appendRow([
            IntCellValue(sn++),
            TextCellValue(r.name),
            TextCellValue(r.code),
            TextCellValue(r.batch),
            TextCellValue(r.date),
            TextCellValue(r.time),
          ]);
        }
      }

      sheet.setColumnWidth(0, 8);
      sheet.setColumnWidth(1, 30);
      sheet.setColumnWidth(2, 18);
      sheet.setColumnWidth(3, 10);
      sheet.setColumnWidth(4, 15);
      sheet.setColumnWidth(5, 15);

      final fileBytes = excel.save();
      if (fileBytes == null) {
        showMsg("Export failed");
        return;
      }
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/DL4ALL_Attendance_${getTodayDate().replaceAll('/', '-')}.xlsx');
      await file.writeAsBytes(fileBytes);
      await Share.shareXFiles([XFile(file.path)], text: 'DL4ALL Jalingo Attendance - ${getTodayDate()}', subject: 'DL4ALL Attendance');
      showMsg("Excel Ready");
    } catch (e) {
      showMsg("Export failed");
    }
  }

  void clearList() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text("Clear Today's List?"),
        content: const Text("This will remove present members for this date locally and on Cloud."),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text("CANCEL")),
          ElevatedButton(onPressed: () => Navigator.pop(c, true), style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white), child: const Text("CLEAR ALL")),
        ],
      ),
    );
    if (confirm != true) return;
    
    final snap = await FirebaseFirestore.instance.collection('attendance_records').where('date', isEqualTo: getTodayDate()).get();
    for (var doc in snap.docs) {
      await doc.reference.delete();
    }

    setState(() {
      attendanceList.clear();
      searchQuery = "";
      searchController.clear();
    });
    showMsg("List cleared");
  }

  void _showFullRosterModal(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return DraggableScrollableSheet(
          initialChildSize: 0.9,
          maxChildSize: 0.95,
          minChildSize: 0.5,
          builder: (context, scrollController) {
            return Container(
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Column(
                children: [
                  Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2)),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        "Full Roster (${attendanceList.length} Present)",
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.green),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.pop(context),
                      ),
                    ],
                  ),
                  const Divider(),
                  Expanded(
                    child: ListView.builder(
                      controller: scrollController,
                      padding: const EdgeInsets.only(bottom: 24),
                      itemCount: attendanceList.length,
                      itemBuilder: (context, index) {
                        final item = attendanceList[index];
                        return Card(
                          margin: const EdgeInsets.only(bottom: 6),
                          child: ListTile(
                            dense: true,
                            leading: CircleAvatar(
                              radius: 14,
                              backgroundColor: Colors.green,
                              foregroundColor: Colors.white,
                              child: Text(
                                "${index + 1}",
                                style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold),
                              ),
                            ),
                            title: Text(
                              item.name,
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                            ),
                            subtitle: Text("${item.code} • Batch ${item.batch}"),
                            trailing: Text(
                              item.time,
                              style: const TextStyle(color: Colors.grey, fontSize: 12),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _showChangePasswordDialog(BuildContext context) {
    final newPassController = TextEditingController();
    
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Change Leader Password"),
        content: TextField(
          controller: newPassController,
          obscureText: true,
          decoration: const InputDecoration(
            labelText: "New Password",
            border: OutlineInputBorder(),
            hintText: "Enter at least 6 characters",
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("CANCEL"),
          ),
          ElevatedButton(
            onPressed: () async {
              final newPass = newPassController.text.trim();
              if (newPass.length < 6) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text("Password must be at least 6 characters")),
                );
                return;
              }

              try {
                await FirebaseFirestore.instance.collection('app_config').doc('leader_auth').set({
                  'username': 'DL4ALL',
                  'password': newPass,
                  'updatedAt': FieldValue.serverTimestamp(),
                }, SetOptions(merge: true));

                final prefs = await SharedPreferences.getInstance();
                await prefs.setString('cached_leader_pass', newPass);

                if (!context.mounted) return;
                Navigator.pop(context);
                showMsg("Password updated successfully!");
              } catch (e) {
                showMsg("Failed to update password. Check connection.");
              }
            },
            child: const Text("SAVE"),
          ),
        ],
      ),
    );
  }

  Future<void> _saveWallQrToGallery() async {
    if (wallQrData.isEmpty) return;
    setState(() { isSavingWallQr = true; });
    try {
      final RenderRepaintBoundary boundary = _wallQrKey.currentContext!.findRenderObject() as RenderRepaintBoundary;
      var image = await boundary.toImage(pixelRatio: 3.0);
      ByteData? byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) throw "Could not capture";
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/DL4ALL_WALL_QR_$sessionCode.png');
      await file.writeAsBytes(byteData.buffer.asUint8List());
      if (await Gal.hasAccess()) {
        await Gal.putImage(file.path);
      } else {
        bool granted = await Gal.requestAccess();
        if (!granted) {
          setState(() { isSavingWallQr = false; });
          showMsg("Allow Gallery permission");
          return;
        }
        await Gal.putImage(file.path);
      }
      setState(() { isSavingWallQr = false; });
      showMsg("Wall QR Saved");
    } catch (e) {
      setState(() { isSavingWallQr = false; });
      showMsg("Save failed");
    }
  }

  Future<void> _shareWallQr() async {
    try {
      final RenderRepaintBoundary boundary = _wallQrKey.currentContext!.findRenderObject() as RenderRepaintBoundary;
      var image = await boundary.toImage(pixelRatio: 3.0);
      ByteData? byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) return;
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/DL4ALL_WALL_QR_$sessionCode.png');
      await file.writeAsBytes(byteData.buffer.asUint8List());
      await Share.shareXFiles([XFile(file.path)], text: 'DL4ALL Jalingo - WALL QR - Meeting Code $sessionCode');
    } catch (e) {
      showMsg("Share failed");
    }
  }

  List<AttendanceRecord> get _filteredList {
    if (searchQuery.trim().isEmpty) return attendanceList;
    final q = searchQuery.trim().toLowerCase();
    return attendanceList.where((e) => e.name.toLowerCase().contains(q) || e.code.toLowerCase().contains(q)).toList();
  }

  @override
  Widget build(BuildContext context) {
    if (tabIndex == 1) {
      return Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(
          title: const Text("WALL QR"),
          backgroundColor: Colors.green,
          foregroundColor: Colors.white,
          centerTitle: true,
          leading: IconButton(icon: const Icon(Icons.arrow_back), onPressed: () => setState(() => tabIndex = 0)),
        ),
        body: _buildWallQr(),
      );
    }
    if (tabIndex == 2) {
      return Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          title: const Text("BACKUP SCAN"),
          backgroundColor: Colors.orange,
          foregroundColor: Colors.white,
          centerTitle: true,
          leading: IconButton(icon: const Icon(Icons.arrow_back), onPressed: () => setState(() => tabIndex = 0)),
          actions: [
            Center(child: Padding(padding: const EdgeInsets.only(right: 12), child: Text("${attendanceList.length}", style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)))),
          ],
        ),
        body: Column(
          children: [
            if (status.isNotEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                color: Colors.orange.shade50,
                child: Text(status, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
              child: Row(
                children: [
                  Expanded(child: _tabButton(0, "LIVE LIST")),
                  const SizedBox(width: 6),
                  Expanded(child: _tabButton(1, "WALL QR")),
                  const SizedBox(width: 6),
                  Expanded(child: _tabButton(2, "BACKUP SCAN")),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Stack(
                    children: [
                      MobileScanner(onDetect: onBackupScan),
                      Center(
                        child: Container(
                          width: 280, height: 280,
                          decoration: BoxDecoration(border: Border.all(color: Colors.green, width: 3), borderRadius: BorderRadius.circular(16)),
                        ),
                      ),
                      if (_showMarkedPopup)
                        Positioned.fill(
                          child: Container(
                            color: _lastMarkedName.contains("ALREADY") ? Colors.red.withOpacity(0.9) : Colors.green.withOpacity(0.92),
                            child: Center(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(_lastMarkedName.contains("ALREADY") ? Icons.error : Icons.check_circle, size: 100, color: Colors.white),
                                  const SizedBox(height: 16),
                                  Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: Text(_lastMarkedName, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold))),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text("PRESENT: ${attendanceList.length}  |  ${getTodayDate()}", style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
            ),
            const SizedBox(height: 12),
          ],
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text("Leader - Live List"), backgroundColor: Colors.green, foregroundColor: Colors.white, centerTitle: true),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: Colors.green[50], borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.green.shade100)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(sessionCode.isEmpty ? (hasSavedSession ? "SAVED SESSION: $savedSessionCode" : "MEETING CODE: --") : "MEETING CODE: $sessionCode", style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 20, color: Colors.green)),
                  if (status.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(status, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: _tabButton(0, "LIVE LIST")),
                const SizedBox(width: 6),
                Expanded(child: _tabButton(1, "WALL QR")),
                const SizedBox(width: 6),
                Expanded(child: _tabButton(2, "BACKUP SCAN")),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 48,
                    child: ElevatedButton(
                      onPressed: start,
                      style: ElevatedButton.styleFrom(backgroundColor: Colors.green, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 6)),
                      child: FittedBox(child: Text(hasSavedSession && sessionCode.isEmpty ? "RESUME SESSION" : "START ATTENDANCE", style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13))),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: SizedBox(
                    height: 48,
                    child: ElevatedButton(
                      onPressed: copyList,
                      style: ElevatedButton.styleFrom(backgroundColor: Colors.blue, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 6)),
                      child: const FittedBox(child: Text("COPY LIST", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13))),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  height: 48, width: 48,
                  decoration: BoxDecoration(color: Colors.red.shade50, borderRadius: BorderRadius.circular(24)),
                  child: IconButton(onPressed: clearList, icon: const Icon(Icons.delete, color: Colors.red, size: 22)),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (hasSavedSession) ...[
              SizedBox(
                width: double.infinity, height: 44,
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.refresh, size: 18),
                  label: const Text("START NEW SESSION", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                  style: OutlinedButton.styleFrom(foregroundColor: Colors.red, side: const BorderSide(color: Colors.red)),
                  onPressed: startNewSession,
                ),
              ),
              const SizedBox(height: 8),
            ],
            SizedBox(
              width: double.infinity, height: 44,
              child: OutlinedButton.icon(
                icon: const Icon(Icons.lock_reset, size: 18),
                label: const Text("CHANGE LEADER PASSWORD", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                style: OutlinedButton.styleFrom(foregroundColor: Colors.green, side: const BorderSide(color: Colors.green)),
                onPressed: () => _showChangePasswordDialog(context),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 48,
                    child: ElevatedButton.icon(
                      icon: const Icon(Icons.table_chart, size: 18),
                      label: const FittedBox(child: Text("EXPORT EXCEL", style: TextStyle(fontWeight: FontWeight.bold))),
                      style: ElevatedButton.styleFrom(backgroundColor: Colors.green.shade800, foregroundColor: Colors.white),
                      onPressed: exportToExcel,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: SizedBox(
                    height: 48,
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.format_list_bulleted, size: 18),
                      label: const FittedBox(child: Text("VIEW ROSTER", style: TextStyle(fontWeight: FontWeight.bold))),
                      style: OutlinedButton.styleFrom(foregroundColor: Colors.green, side: const BorderSide(color: Colors.green, width: 1.5)),
                      onPressed: () => _showFullRosterModal(context),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text("DATE: ${getTodayDate()}  |  PRESENT: ${attendanceList.length}", style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: Colors.green)),
            const SizedBox(height: 8),
            TextField(
              controller: searchController,
              onChanged: (v) => setState(() => searchQuery = v),
              decoration: InputDecoration(
                hintText: "Search name or State Code...",
                prefixIcon: const Icon(Icons.search, color: Colors.green),
                suffixIcon: searchQuery.isEmpty ? null : IconButton(icon: const Icon(Icons.clear), onPressed: () { searchController.clear(); setState(() => searchQuery = ""); }),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(30)),
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                filled: true,
                fillColor: Colors.white,
              ),
            ),
            const SizedBox(height: 8),
            const Divider(),
            _buildLiveList(),
            const SizedBox(height: 4),
            const Center(child: Text("© 2026 DL4ALL - Jalingo", textAlign: TextAlign.center, style: TextStyle(fontSize: 11, color: Colors.black54, fontWeight: FontWeight.bold))),
          ],
        ),
      ),
    );
  }

  Widget _tabButton(int index, String label) {
    final bool active = tabIndex == index;
    return SizedBox(
      height: 40,
      child: ElevatedButton(
        onPressed: () => setState(() => tabIndex = index),
        style: ElevatedButton.styleFrom(backgroundColor: active ? Colors.green : Colors.grey.shade200, foregroundColor: active ? Colors.white : Colors.black87, padding: const EdgeInsets.symmetric(horizontal: 4)),
        child: FittedBox(child: Text(label, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11))),
      ),
    );
  }

  Widget _buildLiveList() {
    final list = _filteredList;
    if (attendanceList.isEmpty) {
      return const Expanded(
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.groups_outlined, size: 64, color: Colors.grey),
              SizedBox(height: 12),
              Text("No one has marked yet.", style: TextStyle(color: Colors.grey, fontSize: 16, fontWeight: FontWeight.bold)),
            ],
          ),
        ),
      );
    }
    if (list.isEmpty) {
      return const Expanded(
        child: Center(
          child: Text("No match found", style: TextStyle(color: Colors.grey, fontWeight: FontWeight.bold)),
        ),
      );
    }
    List<Widget> widgets = [];
    for (var batch in batchOrder) {
      final group = list.where((e) => e.batch == batch).toList();
      if (group.isEmpty) continue;
      widgets.add(
        Container(
          width: double.infinity,
          margin: const EdgeInsets.only(top: 10, bottom: 6),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(color: Colors.green, borderRadius: BorderRadius.circular(20)),
          child: Text("BATCH $batch - ${group.length} Present", style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13)),
        ),
      );
      for (int i = 0; i < group.length; i++) {
        final r = group[i];
        widgets.add(
          Card(
            elevation: 1,
            margin: const EdgeInsets.only(bottom: 6),
            child: ListTile(
              leading: CircleAvatar(backgroundColor: Colors.green, foregroundColor: Colors.white, child: Text(r.batch, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold))),
              title: Text("${i + 1}. ${r.name}", style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text("${r.code} - Batch ${r.batch}"),
              trailing: Text(r.time, style: const TextStyle(fontWeight: FontWeight.bold)),
            ),
          ),
        );
      }
    }
    return Expanded(
      child: ListView(
        padding: const EdgeInsets.only(bottom: 90, top: 4),
        children: widgets,
      ),
    );
  }

  Widget _buildWallQr() {
    if (wallQrData.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.qr_code_2, size: 80, color: Colors.grey.shade300),
              const SizedBox(height: 16),
              const Text("No QR Yet", style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: () => setState(() => tabIndex = 0),
                style: ElevatedButton.styleFrom(backgroundColor: Colors.green, foregroundColor: Colors.white),
                child: const Text("GO BACK"),
              ),
            ],
          ),
        ),
      );
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
      child: Column(
        children: [
          RepaintBoundary(
            key: _wallQrKey,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Colors.green.shade200),
              ),
              child: Column(
                children: [
                  Container(
                    width: 76, height: 76, padding: const EdgeInsets.all(5),
                    decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                    child: ClipOval(child: Image.asset(appLogo, width: 66, height: 66, fit: BoxFit.contain)),
                  ),
                  const SizedBox(height: 8),
                  const Text("DL4ALL - JALINGO", style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Colors.green, letterSpacing: 0.5)),
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    decoration: BoxDecoration(color: Colors.green, borderRadius: BorderRadius.circular(20)),
                    child: Text("MEETING CODE: $sessionCode", style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Colors.white)),
                  ),
                  const SizedBox(height: 20),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final double qrSize = constraints.maxWidth * 0.82;
                      return SizedBox(width: qrSize, height: qrSize, child: QrImageView(data: wallQrData, size: qrSize));
                    },
                  ),
                  const SizedBox(height: 12),
                  const Text("© 2026 DL4ALL Jalingo", style: TextStyle(fontSize: 10, color: Colors.grey, fontWeight: FontWeight.bold)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity, height: 54,
            child: ElevatedButton.icon(
              icon: isSavingWallQr ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)) : const Icon(Icons.photo_library),
              label: Text(isSavingWallQr ? "SAVING..." : "SAVE TO GALLERY", style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
              style: ElevatedButton.styleFrom(backgroundColor: Colors.green, foregroundColor: Colors.white),
              onPressed: isSavingWallQr ? null : _saveWallQrToGallery,
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity, height: 50,
            child: OutlinedButton.icon(
              icon: const Icon(Icons.share),
              label: const Text("SHARE", style: TextStyle(fontWeight: FontWeight.bold)),
              style: OutlinedButton.styleFrom(foregroundColor: Colors.blue, side: const BorderSide(color: Colors.blue)),
              onPressed: _shareWallQr,
            ),
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity, height: 50,
            child: OutlinedButton.icon(
              icon: const Icon(Icons.arrow_back),
              label: const Text("BACK TO LIVE LIST", style: TextStyle(fontWeight: FontWeight.bold)),
              style: OutlinedButton.styleFrom(foregroundColor: Colors.green, side: const BorderSide(color: Colors.green)),
              onPressed: () => setState(() => tabIndex = 0),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------- MEMBER ----------------
class MemberScreen extends StatefulWidget {
  const MemberScreen({super.key});
  @override
  State<MemberScreen> createState() => _MemberScreenState();
}

class _MemberScreenState extends State<MemberScreen> {
  final nameController = TextEditingController();
  final codeController = TextEditingController();
  final meetingCodeController = TextEditingController();
  String? selectedBatch;
  String status = "";
  bool isError = false;
  bool showScanner = false;
  bool isLoading = false;
  bool _wallScanLocked = false;
  Timer? _msgTimer;
  final List<String> batches = ['A1', 'A2', 'B1', 'B2', 'C1', 'C2'];

  void showMsg(String msg, bool error) {
    _msgTimer?.cancel();
    setState(() { status = msg; isError = error; });
    _msgTimer = Timer(const Duration(seconds: 5), () {
      if (!mounted) return;
      setState(() { status = ""; isError = false; });
    });
  }

  @override
  void dispose() {
    _msgTimer?.cancel();
    nameController.dispose();
    codeController.dispose();
    meetingCodeController.dispose();
    super.dispose();
  }

  String _todayKey() {
    final now = DateTime.now();
    return "${now.day.toString().padLeft(2, '0')}/${now.month.toString().padLeft(2, '0')}/${now.year}";
  }

  bool _validateStateCode(String stateCode) {
    final code = stateCode.trim().toUpperCase();
    final RegExp nyscPattern = RegExp(r'^TR\/(25|26)[ABC]\/\d{3,4}$');
    return nyscPattern.hasMatch(code);
  }

  void _processWallQrCode(String code) {
    if (!code.startsWith("DL4ALL|")) {
      showMsg("Not a valid DL4ALL QR", true);
      return;
    }
    final parts = code.split("|");
    if (parts.length >= 2) {
      final codeExtracted = parts[1];
      setState(() {
        meetingCodeController.text = codeExtracted;
        showScanner = false;
      });
      showMsg("QR Scanned - Meeting Code $codeExtracted Loaded", false);
    }
  }

  void onWallQrScan(BarcodeCapture capture) async {
    if (_wallScanLocked) return;
    final String? code = capture.barcodes.first.rawValue;
    if (code == null) return;
    _wallScanLocked = true;
    _processWallQrCode(code);
    Future.delayed(const Duration(seconds: 2), () => _wallScanLocked = false);
  }

  Future<void> _uploadQrFromGallery() async {
    try {
      final picker = ImagePicker();
      final XFile? picked = await picker.pickImage(source: ImageSource.gallery);
      if (picked == null) return;
      setState(() { status = "Reading QR..."; isError = false; });
      final controller = MobileScannerController();
      final BarcodeCapture? result = await controller.analyzeImage(picked.path);
      await controller.dispose();
      if (result == null || result.barcodes.isEmpty) {
        showMsg("No QR found", true);
        return;
      }
      final String? code = result.barcodes.first.rawValue;
      if (code == null) return;
      _processWallQrCode(code);
    } catch (e) {
      showMsg("Could not read QR", true);
    }
  }

  void mark() async {
    final name = nameController.text.trim();
    final stateCode = codeController.text.trim().toUpperCase();
    final meetingCode = meetingCodeController.text.trim();

    if (name.isEmpty) {
      showMsg("Please enter your Full Name", true);
      return;
    }
    if (stateCode.isEmpty) {
      showMsg("Please enter your State Code", true);
      return;
    }
    if (!_validateStateCode(stateCode)) {
      showMsg("Invalid format! Use format: TR/26B/1651", true);
      return;
    }
    if (selectedBatch == null) {
      showMsg("Please select your Batch", true);
      return;
    }

    // --- DYNAMIC BATCH CORRESPONDENCE CHECK ---
    final upperCode = stateCode.toUpperCase();
    if (upperCode.contains('A') && selectedBatch != 'A1' && selectedBatch != 'A2') {
      showMsg("Batch mismatch! Members with Batch A state codes must select Batch A1 or A2.", true);
      return;
    }
    if (upperCode.contains('B') && selectedBatch != 'B1' && selectedBatch != 'B2') {
      showMsg("Batch mismatch! Members with Batch B state codes must select Batch B1 or B2.", true);
      return;
    }
    if (upperCode.contains('C') && selectedBatch != 'C1' && selectedBatch != 'C2') {
      showMsg("Batch mismatch! Members with Batch C state codes must select Batch C1 or C2.", true);
      return;
    }
    // ------------------------------------------

    if (meetingCode.isEmpty) {
      showMsg("Scan Wall QR or type the Meeting Code", true);
      return;
    }

    // --- DEVICE LOCK CHECK ---
    final prefs = await SharedPreferences.getInstance();
    final today = _todayKey();
    final lastMarkedDate = prefs.getString('device_marked_date') ?? "";
    final lastMarkedCode = prefs.getString('device_marked_code') ?? "";

    if (lastMarkedDate == today) {
      showMsg("This phone already submitted attendance today for ($lastMarkedCode). Only one attendance per device is allowed.", true);
      return;
    }
    // -------------------------

    setState(() { isLoading = true; status = "Submitting attendance..."; isError = false; });

    final docId = "${today.replaceAll('/', '-')}_${stateCode.replaceAll('/', '-')}";
    final docRef = FirebaseFirestore.instance.collection('attendance_records').doc(docId);

    try {
      final docSnap = await docRef.get();
      if (docSnap.exists) {
        setState(() => isLoading = false);
        showMsg("Attendance already marked for today.", true);
        return;
      }

      final now = DateTime.now();
      final timeStr = "${now.hour}:${now.minute.toString().padLeft(2, '0')}";

      final record = AttendanceRecord(
        name: name.toUpperCase(),
        code: stateCode,
        batch: selectedBatch!,
        time: timeStr,
        date: today,
        meetingCode: meetingCode,
      );

      await docRef.set(record.toMap());

      // Save device lock so this phone can't submit again today
      await prefs.setString('device_marked_date', today);
      await prefs.setString('device_marked_code', stateCode);

      setState(() => isLoading = false);
      showMsg("Attendance marked successfully! - Batch $selectedBatch", false);
    } catch (e) {
      setState(() => isLoading = false);
      showMsg("Connection error. Please check your internet connection.", true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Member Check-in"), backgroundColor: Colors.blue, foregroundColor: Colors.white, centerTitle: true),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            const Text("DL4ALL Jalingo", style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 54,
                    child: ElevatedButton.icon(
                      icon: const Icon(Icons.qr_code_scanner, size: 20),
                      label: const FittedBox(child: Text("SCAN WALL QR", style: TextStyle(fontWeight: FontWeight.bold))),
                      style: ElevatedButton.styleFrom(backgroundColor: Colors.green, foregroundColor: Colors.white),
                      onPressed: () => setState(() => showScanner = !showScanner),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: SizedBox(
                    height: 54,
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.photo_library, size: 20),
                      label: const FittedBox(child: Text("GALLERY QR", style: TextStyle(fontWeight: FontWeight.bold))),
                      style: OutlinedButton.styleFrom(foregroundColor: Colors.green, side: const BorderSide(color: Colors.green)),
                      onPressed: _uploadQrFromGallery,
                    ),
                  ),
                ),
              ],
            ),
            if (showScanner) ...[
              const SizedBox(height: 12),
              SizedBox(
                height: 240,
                child: ClipRRect(borderRadius: BorderRadius.circular(12), child: MobileScanner(onDetect: onWallQrScan)),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                const Expanded(child: Divider()),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Text("OR TYPE MEETING CODE", style: TextStyle(fontWeight: FontWeight.bold, color: Colors.grey.shade700, fontSize: 12)),
                ),
                const Expanded(child: Divider()),
              ],
            ),
            const SizedBox(height: 16),
            TextField(
              controller: meetingCodeController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: "Meeting Code (e.g. 4521)",
                hintText: "Enter Code shown on Leader Screen",
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.key, color: Colors.green),
              ),
            ),
            const SizedBox(height: 14),
            TextField(controller: nameController, decoration: const InputDecoration(labelText: "Full Name", border: OutlineInputBorder(), prefixIcon: Icon(Icons.person))),
            const SizedBox(height: 14),
            TextField(controller: codeController, textCapitalization: TextCapitalization.characters, decoration: const InputDecoration(labelText: "State Code e.g TR/26B/1651", border: OutlineInputBorder(), prefixIcon: Icon(Icons.badge))),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              value: selectedBatch,
              decoration: const InputDecoration(labelText: "Select Batch", border: OutlineInputBorder(), prefixIcon: Icon(Icons.group)),
              items: batches.map((b) => DropdownMenuItem(value: b, child: Text('Batch $b'))).toList(),
              onChanged: (v) => setState(() => selectedBatch = v),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity, height: 56,
              child: ElevatedButton(
                onPressed: isLoading ? null : mark,
                style: ElevatedButton.styleFrom(backgroundColor: Colors.blue, foregroundColor: Colors.white),
                child: isLoading
                    ? const CircularProgressIndicator(color: Colors.white)
                    : const Text("MARK MY ATTENDANCE", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity, height: 50,
              child: OutlinedButton.icon(
                icon: const Icon(Icons.badge_outlined),
                label: const Text("MY ID CARD", style: TextStyle(fontWeight: FontWeight.bold)),
                style: OutlinedButton.styleFrom(foregroundColor: Colors.green, side: const BorderSide(color: Colors.green)),
                onPressed: () {
                  if (nameController.text.trim().isEmpty || codeController.text.trim().isEmpty || selectedBatch == null) {
                    showMsg("Please enter Name, State Code, and Batch first.", true);
                    return;
                  }
                  if (!_validateStateCode(codeController.text.trim())) {
                    showMsg("Please check your State Code format.", true);
                    return;
                  }
                  Navigator.push(context, MaterialPageRoute(builder: (_) => MemberIdCard(name: nameController.text.trim().toUpperCase(), stateCode: codeController.text.trim().toUpperCase(), batch: selectedBatch!)));
                },
              ),
            ),
            const SizedBox(height: 20),
            if (status.isNotEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: isError ? Colors.amber.shade50 : Colors.green.shade50,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: isError ? Colors.amber.shade300 : Colors.green.shade300),
                ),
                child: Row(
                  children: [
                    Icon(
                      isError ? Icons.info_outline : Icons.check_circle_outline,
                      color: isError ? Colors.amber.shade800 : Colors.green.shade700,
                      size: 22,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        status,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                          color: isError ? Colors.amber.shade900 : Colors.green.shade900,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 30),
            const Divider(),
            const SizedBox(height: 8),
            const Text("© 2026 DL4ALL - Jalingo", style: TextStyle(fontSize: 11, color: Colors.black54, fontWeight: FontWeight.bold), textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}

// ---------------- MEMBER ID CARD ----------------
class MemberIdCard extends StatefulWidget {
  final String name;
  final String stateCode;
  final String batch;
  const MemberIdCard({super.key, required this.name, required this.stateCode, required this.batch});
  @override
  State<MemberIdCard> createState() => _MemberIdCardState();
}
class _MemberIdCardState extends State<MemberIdCard> {
  final GlobalKey _cardKey = GlobalKey();
  String status = "";
  bool isSaving = false;
  Timer? _timer;

  void _showTemp(String msg) {
    _timer?.cancel();
    setState(() => status = msg);
    _timer = Timer(const Duration(seconds: 3), () {
      if (!mounted) return;
      setState(() => status = "");
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<File?> _captureCard() async {
    try {
      final RenderRepaintBoundary boundary = _cardKey.currentContext!.findRenderObject() as RenderRepaintBoundary;
      var image = await boundary.toImage(pixelRatio: 3.0);
      ByteData? byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) return null;
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/DL4ALL_ID_${widget.stateCode.replaceAll('/', '_')}.png');
      await file.writeAsBytes(byteData.buffer.asUint8List());
      return file;
    } catch (e) {
      _showTemp("Could not capture card");
      return null;
    }
  }

  void _saveDirectToGallery() async {
    setState(() { isSaving = true; status = "Saving..."; });
    try {
      final file = await _captureCard();
      if (file == null) {
        setState(() { isSaving = false; status = "Failed to save"; });
        return;
      }
      if (await Gal.hasAccess()) {
        await Gal.putImage(file.path);
      } else {
        bool granted = await Gal.requestAccess();
        if (!granted) {
          setState(() { isSaving = false; });
          _showTemp("Allow Gallery permission");
          return;
        }
        await Gal.putImage(file.path);
      }
      setState(() { isSaving = false; });
      _showTemp("Saved");
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('ID Card Saved'), backgroundColor: Colors.green, duration: Duration(seconds: 2)),
      );
    } catch (e) {
      setState(() { isSaving = false; });
      _showTemp("Save failed");
    }
  }

  void _shareCard() async {
    final file = await _captureCard();
    if (file == null) return;
    await Share.shareXFiles([XFile(file.path)], text: 'My DL4ALL ID Card - ${widget.name} | ${widget.stateCode} | Batch ${widget.batch}');
    _showTemp("Shared");
  }

  @override
  Widget build(BuildContext context) {
    final String cardData = "DL4ALL-MEMBER|${widget.name}|${widget.stateCode}|${widget.batch}";
    return Scaffold(
      appBar: AppBar(title: const Text("My ID Card"), backgroundColor: Colors.green, foregroundColor: Colors.white, centerTitle: true),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            RepaintBoundary(
              key: _cardKey,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.green.shade300, width: 2)),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 56, height: 56, padding: const EdgeInsets.all(3),
                          decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                          child: ClipOval(child: Image.asset(appLogo, width: 50, height: 50, fit: BoxFit.contain)),
                        ),
                        const SizedBox(width: 10),
                        const Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text("DL4ALL - JALINGO", style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Colors.green)),
                            Text("COMMUNITY DEVELOPMENT SERVICE", style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.black54)),
                          ],
                        ),
                      ],
                    ),
                    const Divider(height: 24),
                    QrImageView(data: cardData, size: 220),
                    const SizedBox(height: 12),
                    Text(widget.name, textAlign: TextAlign.center, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900)),
                    Text(widget.stateCode, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.green)),
                    Container(
                      margin: const EdgeInsets.only(top: 6),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                      decoration: BoxDecoration(color: Colors.green, borderRadius: BorderRadius.circular(20)),
                      child: Text("BATCH ${widget.batch}", style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                    ),
                    const SizedBox(height: 6),
                    const Text("© 2026 DL4ALL Jalingo", style: TextStyle(fontSize: 10, color: Colors.grey, fontWeight: FontWeight.bold)),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity, height: 54,
              child: ElevatedButton.icon(
                icon: isSaving ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)) : const Icon(Icons.photo_library),
                label: Text(isSaving ? "SAVING..." : "SAVE TO GALLERY", style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                style: ElevatedButton.styleFrom(backgroundColor: Colors.green, foregroundColor: Colors.white),
                onPressed: isSaving ? null : _saveDirectToGallery,
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity, height: 52,
              child: OutlinedButton.icon(
                icon: const Icon(Icons.share),
                label: const Text("SHARE", style: TextStyle(fontWeight: FontWeight.bold)),
                style: OutlinedButton.styleFrom(foregroundColor: Colors.blue, side: const BorderSide(color: Colors.blue)),
                onPressed: _shareCard,
              ),
            ),
            const SizedBox(height: 16),
            if (status.isNotEmpty)
              Text(status, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.green)),
          ],
        ),
      ),
    );
  }
}
