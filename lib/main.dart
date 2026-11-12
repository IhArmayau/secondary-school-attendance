import 'dart:io';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:gal/gal.dart';
import 'package:excel/excel.dart' hide Border, TextSpan;
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:url_launcher/url_launcher.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();
  await loadSchoolDataOffline();
  await loadAttendanceOffline();
  await loadTeachersOffline();
  runApp(const SchoolApp());
}

const String appLogo = 'assets/icon/dl4all_logo.jpeg';
enum IdCardStyle { vertical, horizontal }
IdCardStyle schoolIdCardStyle = IdCardStyle.vertical;
List<String> schoolClasses = [
  'SS1A',
  'SS1B',
  'SS1C',
  'SS2A',
  'SS2B',
  'SS3A',
];
List<String> schoolSubjects = [
  'English',
  'Mathematics',
  'Biology',
  'Chemistry',
  'Physics',
  'Economics',
  'CRS',
  'Geography',
];
String currentTerm = '1st Term';
String currentSession = '2025/2026';

class Teacher {
  String name;
  String username;
  String password;
  List<String> assignedClasses;
  List<String> assignedSubjects;
  Teacher({
    required this.name,
    required this.username,
    required this.password,
    required this.assignedClasses,
    required this.assignedSubjects,
  });
}

List<Teacher> schoolTeachers = [
  Teacher(
    name: 'Mr. Musa Ibrahim',
    username: 'MUSA',
    password: '1234',
    assignedClasses: ['SS1A', 'SS1B'],
    assignedSubjects: ['Mathematics'],
  ),
  Teacher(
    name: 'Mrs. Amina Yusuf',
    username: 'AMINA',
    password: '1234',
    assignedClasses: ['SS1A', 'SS2A'],
    assignedSubjects: ['English'],
  ),
  Teacher(
    name: 'Mr. John Okafor',
    username: 'JOHN',
    password: '1234',
    assignedClasses: ['SS1A', 'SS1B', 'SS2A'],
    assignedSubjects: ['Biology', 'Chemistry'],
  ),
];

Teacher? currentTeacher;
bool isAdminLoggedIn = false;

Future<void> saveTeachersOffline() async {
  final p = await SharedPreferences.getInstance();
  await p.setStringList(
    'schoolTeachers',
    schoolTeachers.map((t) {
      return jsonEncode({
        'name': t.name,
        'user': t.username,
        'pass': t.password,
        'classes': t.assignedClasses,
        'subjects': t.assignedSubjects,
      });
    }).toList(),
  );
}

Future<void> loadTeachersOffline() async {
  final p = await SharedPreferences.getInstance();
  final list = p.getStringList('schoolTeachers');
  if (list != null && list.isNotEmpty) {
    schoolTeachers = list.map((e) {
      final m = jsonDecode(e);
      return Teacher(
        name: m['name'],
        username: m['user'],
        password: m['pass'],
        assignedClasses: List<String>.from(m['classes']),
        assignedSubjects: List<String>.from(m['subjects']),
      );
    }).toList();
  }
  try {
    final snap = await FirebaseFirestore.instance
        .collection('school_teachers')
        .get();
    if (snap.docs.isNotEmpty) {
      schoolTeachers = snap.docs.map((d) {
        final m = d.data();
        return Teacher(
          name: m['name'],
          username: m['username'],
          password: m['password'],
          assignedClasses: List<String>.from(m['classes'] ?? []),
          assignedSubjects: List<String>.from(m['subjects'] ?? []),
        );
      }).toList();
      await saveTeachersOffline();
    }
  } catch (e) {}
}

class Student {
  String name;
  String admissionNo;
  String studentClass;
  String gender;
  String parentPhone;
  String teacherNote;
  String teacherRemark;
  Student({
    required this.name,
    required this.admissionNo,
    required this.studentClass,
    this.gender = 'Male',
    this.parentPhone = '',
    this.teacherNote = '',
    this.teacherRemark = '',
  });
}

List<Student> schoolStudents = [
  Student(
    name: 'Amina Bello',
    admissionNo: 'FSTC/JAL/025',
    studentClass: 'SS1A',
    gender: 'Female',
    parentPhone: '08030000000',
  ),
  Student(
    name: 'Musa Ibrahim',
    admissionNo: 'FSTC/JAL/026',
    studentClass: 'SS1A',
    gender: 'Male',
    parentPhone: '08031111111',
  ),
  Student(
    name: 'John Doe',
    admissionNo: 'FSTC/JAL/030',
    studentClass: 'SS1B',
    gender: 'Male',
    parentPhone: '08032222222',
  ),
];

Map<String, Map<String, List<int>>> resultScores = {};
Map<String, List<String>> attendanceMap = {};
List<Map<String, dynamic>> pendingSyncAttendance = [];

String todayKey() {
  final n = DateTime.now();
  final m = n.month.toString().padLeft(2, '0');
  final d = n.day.toString().padLeft(2, '0');
  return "${n.year}-$m-$d";
}

String todayDisplay() {
  final n = DateTime.now();
  final m = n.month.toString().padLeft(2, '0');
  final d = n.day.toString().padLeft(2, '0');
  return "$d/$m/${n.year}";
}

String gradeFor(int t) {
  if (t >= 70) return 'A';
  if (t >= 60) return 'B';
  if (t >= 50) return 'C';
  if (t >= 40) return 'D';
  return 'F';
}

String remarkFor(int t) {
  if (t >= 70) return 'Excellent';
  if (t >= 60) return 'Very Good';
  if (t >= 50) return 'Good';
  if (t >= 40) return 'Fair';
  return 'Poor';
}

String teacherForSubject(String subj) {
  try {
    final t = schoolTeachers.firstWhere(
      (e) => e.assignedSubjects.contains(subj),
    );
    return t.name;
  } catch (e) {
    return "No Teacher Assigned";
  }
}

String positionSuffix(int pos) {
  if (pos == 1) return "1st";
  if (pos == 2) return "2nd";
  if (pos == 3) return "3rd";
  return "${pos}th";
}

int totalForStudent(String adm) {
  final m = resultScores[adm] ?? {};
  int t = 0;
  m.forEach((k, v) {
    t += v[0] + v[1];
  });
  return t;
}

double avgForStudent(String adm) {
  final m = resultScores[adm] ?? {};
  if (m.isEmpty) return 0;
  return totalForStudent(adm) / m.length;
}

int positionForStudent(Student s) {
  final classmates = schoolStudents
      .where((e) => e.studentClass == s.studentClass)
      .toList();
  List<Map<String, dynamic>> ranked = [];
  for (var c in classmates) {
    ranked.add({
      'student': c,
      'total': totalForStudent(c.admissionNo),
    });
  }
  ranked.sort(
    (a, b) => (b['total'] as int).compareTo(a['total'] as int),
  );
  return ranked.indexWhere(
        (e) => (e['student'] as Student).admissionNo == s.admissionNo,
      ) +
      1;
}

int totalInClass(String cls) {
  return schoolStudents.where((s) => s.studentClass == cls).length;
}

String formatPhoneForWhatsApp(String raw) {
  String p = raw.replaceAll(RegExp(r'[^0-9]'), '');
  if (p.startsWith('0')) {
    p = '234' + p.substring(1);
  }
  if (p.startsWith('+234')) {
    p = p.substring(1);
  }
  return p;
}

String whatsappMessageForStudent(Student s) {
  final total = totalForStudent(s.admissionNo);
  final avg = avgForStudent(s.admissionNo).toStringAsFixed(1);
  final pos = positionSuffix(positionForStudent(s));
  final count = totalInClass(s.studentClass);
  final remark = s.teacherRemark.isEmpty ? 'Good' : s.teacherRemark;
  return "Hello, this is FSTC Jalingo.\n\n"
      "Report Sheet for ${s.name} (${s.studentClass})\n"
      "$currentTerm - $currentSession\n\n"
      "Total: $total | Average: $avg | Position: $pos out of $count\n\n"
      "Teacher Remark: $remark\n\n"
      "Please sign and return. Thank you.\nFSTC Jalingo";
}

Future<File> makeReportPdfFile(Student s) async {
  final pdf = pw.Document();
  pdf.addPage(buildReportSheetPage(s));
  final bytes = await pdf.save();
  final dir = await getTemporaryDirectory();
  final safeName = s.name.replaceAll(' ', '_');
  final f = File('${dir.path}/Report_${safeName}_${s.studentClass}.pdf');
  await f.writeAsBytes(bytes);
  return f;
}

Future<void> shareReportToParentWhatsApp(Student s) async {
  if (s.parentPhone.isEmpty) {
    throw Exception("No parent phone");
  }
  final file = await makeReportPdfFile(s);
  final message = whatsappMessageForStudent(s);
  await Share.shareXFiles(
    [XFile(file.path)],
    text: message,
    subject: "Report Sheet - ${s.name}",
  );
}

Future<void> openParentWhatsAppChat(Student s) async {
  if (s.parentPhone.isEmpty) return;
  final waPhone = formatPhoneForWhatsApp(s.parentPhone);
  final message = whatsappMessageForStudent(s);
  final waUrl = Uri.parse(
    "https://wa.me/$waPhone?text=${Uri.encodeComponent(message)}",
  );
  if (await canLaunchUrl(waUrl)) {
    await launchUrl(waUrl, mode: LaunchMode.externalApplication);
  }
}

Future<void> shareAllReportsToParents(
  String cls,
  BuildContext context,
) async {
  final students = schoolStudents
      .where((s) => s.studentClass == cls)
      .toList();
  for (var s in students) {
    if (s.parentPhone.isEmpty) continue;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text("Now sending: ${s.name}"),
      ),
    );
    await shareReportToParentWhatsApp(s);
    await Future.delayed(const Duration(seconds: 1));
  }
}

Widget scoreText(List<int>? existing) {
  if (existing == null) {
    return const Text(
      "NO SCORE YET",
      style: TextStyle(
        fontWeight: FontWeight.bold,
        color: Colors.red,
        fontSize: 12,
      ),
    );
  }
  final total = existing[0] + existing[1];
  final grade = gradeFor(total);
  final label = "$total - $grade";
  return Text(
    label,
    style: const TextStyle(fontWeight: FontWeight.bold),
  );
}

pw.Page buildReportSheetPage(Student s) {
  final scores = resultScores[s.admissionNo] ?? {};
  final total = totalForStudent(s.admissionNo);
  final avg = avgForStudent(s.admissionNo);
  final pos = positionForStudent(s);
  final totalStudents = totalInClass(s.studentClass);
  return pw.Page(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.all(20),
    build: (context) {
      return pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Center(
            child: pw.Text(
              "FEDERAL SCIENCE AND TECHNICAL SCHOOL, JALINGO",
              style: pw.TextStyle(
                fontSize: 16,
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.green900,
              ),
            ),
          ),
          pw.Center(
            child: pw.Text(
              "Hammaruwa Way, Jalingo - Taraba State",
              style: const pw.TextStyle(
                fontSize: 10,
                color: PdfColors.grey700,
              ),
            ),
          ),
          pw.Divider(
            thickness: 2,
            color: PdfColors.green900,
          ),
          pw.Center(
            child: pw.Text(
              "$currentTerm REPORT SHEET - $currentSession",
              style: pw.TextStyle(
                fontSize: 13,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
          ),
          pw.SizedBox(height: 12),
          pw.Text("Name: ${s.name}"),
          pw.Text("Admission No: ${s.admissionNo}"),
          pw.Text("Class: ${s.studentClass}"),
          pw.Text("Gender: ${s.gender}"),
          pw.Text("Parent Phone: ${s.parentPhone}"),
          pw.SizedBox(height: 10),
          pw.Text("Total: $total"),
          pw.Text("Average: ${avg.toStringAsFixed(1)}"),
          pw.Text(
            "Position: ${positionSuffix(pos)} / $totalStudents",
          ),
          pw.SizedBox(height: 10),
          pw.Table(
            border: pw.TableBorder.all(color: PdfColors.grey400),
            children: [
              pw.TableRow(
                children: [
                  pw.Text("Subject"),
                  pw.Text("CA"),
                  pw.Text("Exam"),
                  pw.Text("Total"),
                  pw.Text("Grade"),
                ],
              ),
              for (var subj in schoolSubjects)
                pw.TableRow(
                  children: [
                    pw.Text(subj),
                    pw.Text(
                      scores.containsKey(subj)
                          ? "${scores[subj]![0]}"
                          : "-",
                    ),
                    pw.Text(
                      scores.containsKey(subj)
                          ? "${scores[subj]![1]}"
                          : "-",
                    ),
                    pw.Text(
                      scores.containsKey(subj)
                          ? "${scores[subj]![0] + scores[subj]![1]}"
                          : "No Score",
                    ),
                    pw.Text(
                      scores.containsKey(subj)
                          ? gradeFor(
                              scores[subj]![0] + scores[subj]![1],
                            )
                          : "-",
                    ),
                  ],
                ),
            ],
          ),
          pw.SizedBox(height: 12),
          if (s.teacherRemark.isNotEmpty)
            pw.Text("Remark: ${s.teacherRemark}"),
          if (s.teacherNote.isNotEmpty)
            pw.Text("Note: ${s.teacherNote}"),
        ],
      );
    },
  );
}

Future<void> printOneStudentReport(Student s) async {
  final pdf = pw.Document();
  pdf.addPage(buildReportSheetPage(s));
  await Printing.layoutPdf(
    onLayout: (format) async => pdf.save(),
  );
}

Future<void> printAllStudentsInClass(String cls) async {
  final pdf = pw.Document();
  final students = schoolStudents
      .where((s) => s.studentClass == cls)
      .toList();
  students.sort(
    (a, b) => totalForStudent(b.admissionNo).compareTo(
      totalForStudent(a.admissionNo),
    ),
  );
  for (var s in students) {
    pdf.addPage(buildReportSheetPage(s));
  }
  await Printing.layoutPdf(
    onLayout: (format) async => pdf.save(),
  );
}

Future<void> shareOneStudentPdf(Student s) async {
  final file = await makeReportPdfFile(s);
  await Share.shareXFiles(
    [XFile(file.path)],
    text: whatsappMessageForStudent(s),
  );
}

Future<void> saveSchoolDataOffline() async {
  final p = await SharedPreferences.getInstance();
  await p.setStringList('schoolClasses', schoolClasses);
  await p.setStringList('schoolSubjects', schoolSubjects);
  await p.setString('schoolTerm', currentTerm);
  await p.setString('schoolSession', currentSession);
  await p.setString(
    'idCardStyle',
    schoolIdCardStyle == IdCardStyle.vertical
        ? 'vertical'
        : 'horizontal',
  );
  await p.setStringList(
    'schoolStudents',
    schoolStudents.map((s) {
      return jsonEncode({
        'name': s.name,
        'adm': s.admissionNo,
        'cls': s.studentClass,
        'gender': s.gender,
        'phone': s.parentPhone,
        'note': s.teacherNote,
        'remark': s.teacherRemark,
      });
    }).toList(),
  );
  await p.setString('resultScores', jsonEncode(resultScores));
}

Future<void> loadSchoolDataOffline() async {
  final p = await SharedPreferences.getInstance();
  final c = p.getStringList('schoolClasses');
  if (c != null && c.isNotEmpty) schoolClasses = c;
  final s = p.getStringList('schoolSubjects');
  if (s != null && s.isNotEmpty) schoolSubjects = s;
  currentTerm = p.getString('schoolTerm') ?? currentTerm;
  currentSession = p.getString('schoolSession') ?? currentSession;
  if (p.getString('idCardStyle') == 'horizontal') {
    schoolIdCardStyle = IdCardStyle.horizontal;
  }
  final stu = p.getStringList('schoolStudents');
  if (stu != null && stu.isNotEmpty) {
    schoolStudents = stu.map((e) {
      final m = jsonDecode(e);
      return Student(
        name: m['name'],
        admissionNo: m['adm'],
        studentClass: m['cls'],
        gender: m['gender'] ?? 'Male',
        parentPhone: m['phone'] ?? '',
        teacherNote: m['note'] ?? '',
        teacherRemark: m['remark'] ?? '',
      );
    }).toList();
  }
  final res = p.getString('resultScores');
  if (res != null && res.isNotEmpty) {
    try {
      final d = jsonDecode(res) as Map<String, dynamic>;
      resultScores = d.map((k, v) {
        final inner = (v as Map<String, dynamic>).map(
          (sk, sv) => MapEntry(sk, List<int>.from(sv)),
        );
        return MapEntry(k, inner);
      });
    } catch (e) {}
  }
}

Future<void> saveAttendanceOffline() async {
  final p = await SharedPreferences.getInstance();
  await p.setString('attendanceMap', jsonEncode(attendanceMap));
  await p.setStringList(
    'pendingSync',
    pendingSyncAttendance.map((e) => jsonEncode(e)).toList(),
  );
}

Future<void> loadAttendanceOffline() async {
  final p = await SharedPreferences.getInstance();
  final a = p.getString('attendanceMap');
  if (a != null && a.isNotEmpty) {
    try {
      final d = jsonDecode(a) as Map<String, dynamic>;
      attendanceMap = d.map(
        (k, v) => MapEntry(k, List<String>.from(v)),
      );
    } catch (e) {}
  }
  final pen = p.getStringList('pendingSync');
  if (pen != null) {
    pendingSyncAttendance = pen.map((e) {
      return Map<String, dynamic>.from(jsonDecode(e));
    }).toList();
  }
}

Future<int> syncAttendanceToFirebase() async {
  if (pendingSyncAttendance.isEmpty) return 0;
  int synced = 0;
  try {
    for (var item in List.from(pendingSyncAttendance)) {
      final docId =
          "${item['date']}_${item['class']}_${item['adm']}"
              .replaceAll('/', '-');
      await FirebaseFirestore.instance
          .collection('school_attendance')
          .doc(docId)
          .set({
        ...item,
        'timestamp': FieldValue.serverTimestamp(),
      });
      pendingSyncAttendance.remove(item);
      synced++;
    }
    await saveAttendanceOffline();
  } catch (e) {}
  return synced;
}

Future<void> loadAttendanceFromFirebase(
  String dateKey,
  String cls,
) async {
  try {
    final snap = await FirebaseFirestore.instance
        .collection('school_attendance')
        .where('date', isEqualTo: dateKey)
        .where('class', isEqualTo: cls)
        .get();
    final key = "${dateKey}_$cls";
    attendanceMap[key] = snap.docs
        .map((d) => d.data()['adm'] as String)
        .toList();
    await saveAttendanceOffline();
  } catch (e) {}
}

class SchoolApp extends StatelessWidget {
  const SchoolApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'FSTC Jalingo - School App',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.green),
        useMaterial3: true,
      ),
      home: const HomeScreen(),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  @override
  void initState() {
    super.initState();
    _trySync();
  }

  void _trySync() async {
    final s = await syncAttendanceToFirebase();
    if (s > 0 && mounted) setState(() {});
  }

  Widget _btn({
    required IconData icon,
    required String label,
    required Color color,
    required Widget screen,
  }) {
    return SizedBox(
      width: double.infinity,
      height: 56,
      child: ElevatedButton.icon(
        icon: Icon(icon),
        label: Text(label),
        style: ElevatedButton.styleFrom(
          backgroundColor: color,
          foregroundColor: Colors.white,
        ),
        onPressed: () async {
          await Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => screen),
          );
          setState(() {});
        },
      ),
    );
  }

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
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const AboutScreen(),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              Container(
                width: 150,
                height: 150,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Colors.green.shade100,
                    width: 3,
                  ),
                ),
                child: ClipOval(
                  child: Image.asset(
                    appLogo,
                    width: 130,
                    height: 130,
                    fit: BoxFit.contain,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                "FSTC JALINGO",
                style: TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.w900,
                  color: Colors.green,
                ),
              ),
              const Text(
                "Federal Science & Technical School",
                style: TextStyle(
                  fontSize: 15,
                  color: Colors.black54,
                ),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: Colors.green,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Text(
                  "SCHOOL APP - OFFLINE + AUTO SYNC",
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              if (currentTeacher != null)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.blue.shade50,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "Logged in as: ${currentTeacher!.name}",
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          color: Colors.blue,
                        ),
                      ),
                      Text(
                        "My Classes: ${currentTeacher!.assignedClasses.join(', ')}",
                      ),
                      Text(
                        "My Subjects: ${currentTeacher!.assignedSubjects.join(', ')}",
                      ),
                      TextButton(
                        onPressed: () {
                          setState(() {
                            currentTeacher = null;
                            isAdminLoggedIn = false;
                          });
                        },
                        child: const Text("LOGOUT"),
                      ),
                    ],
                  ),
                ),
              if (pendingSyncAttendance.isNotEmpty)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(top: 8),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.amber.shade50,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.cloud_off,
                        color: Colors.orange,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          "${pendingSyncAttendance.length} waiting to sync",
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () async {
                          final s = await syncAttendanceToFirebase();
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                s > 0
                                    ? "$s synced!"
                                    : "No internet yet",
                              ),
                            ),
                          );
                          setState(() {});
                        },
                        child: const Text("SYNC NOW"),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 16),
              _btn(
                icon: Icons.login,
                label: "Teacher Login",
                color: Colors.green,
                screen: const LoginScreen(),
              ),
              const SizedBox(height: 12),
              _btn(
                icon: Icons.people,
                label: "Students",
                color: Colors.blue,
                screen: const StudentsScreen(),
              ),
              const SizedBox(height: 12),
              _btn(
                icon: Icons.check_circle,
                label: "Attendance",
                color: Colors.orange,
                screen: const AttendanceScreen(),
              ),
              const SizedBox(height: 12),
              _btn(
                icon: Icons.grade,
                label: "Results / Scores",
                color: Colors.purple,
                screen: const ResultsScreen(),
              ),
              const SizedBox(height: 12),
              _btn(
                icon: Icons.badge,
                label: "ID Cards",
                color: Colors.teal,
                screen: const IdCardScreen(),
              ),
              const SizedBox(height: 12),
              _btn(
                icon: Icons.settings,
                label: "Admin Settings",
                color: Colors.grey,
                screen: const AdminScreen(),
              ),
              const SizedBox(height: 20),
              Text(
                "$currentTerm - $currentSession - ${schoolStudents.length} Students",
                style: const TextStyle(
                  color: Colors.black54,
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final userC = TextEditingController();
  final passC = TextEditingController();
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Teacher Login")),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            TextField(
              controller: userC,
              decoration: const InputDecoration(
                labelText: "Username (e.g MUSA)",
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: passC,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: "Password",
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                onPressed: () {
                  final u = userC.text.trim().toUpperCase();
                  try {
                    final t = schoolTeachers.firstWhere(
                      (e) =>
                          e.username == u &&
                          e.password == passC.text.trim(),
                    );
                    setState(() {
                      currentTeacher = t;
                    });
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text("Welcome ${t.name}"),
                      ),
                    );
                    Navigator.pop(context);
                  } catch (e) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text("Wrong username or password"),
                      ),
                    );
                  }
                },
                child: const Text("LOGIN"),
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              "Demo: MUSA / 1234 - AMINA / 1234 - JOHN / 1234",
              style: TextStyle(fontSize: 11, color: Colors.black54),
            ),
          ],
        ),
      ),
    );
  }
}

class StudentsScreen extends StatefulWidget {
  const StudentsScreen({super.key});
  @override
  State<StudentsScreen> createState() => _StudentsScreenState();
}

class _StudentsScreenState extends State<StudentsScreen> {
  String filterClass = 'All';
  @override
  Widget build(BuildContext context) {
    final list = filterClass == 'All'
        ? schoolStudents
        : schoolStudents
            .where((s) => s.studentClass == filterClass)
            .toList();
    return Scaffold(
      appBar: AppBar(title: const Text("Students")),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _addStudent(),
        child: const Icon(Icons.add),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: DropdownButtonFormField<String>(
              value: filterClass,
              decoration: const InputDecoration(
                labelText: "Filter by Class",
                border: OutlineInputBorder(),
              ),
              items: ['All', ...schoolClasses].map((c) {
                return DropdownMenuItem(value: c, child: Text(c));
              }).toList(),
              onChanged: (v) => setState(() => filterClass = v!),
            ),
          ),
          Expanded(
            child: ListView.builder(
              itemCount: list.length,
              itemBuilder: (c, i) {
                final s = list[i];
                return Card(
                  child: ListTile(
                    leading: CircleAvatar(
                      child: Text(s.name[0]),
                    ),
                    title: Text(
                      s.name,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    subtitle: Text(
                      "${s.admissionNo} - ${s.studentClass} - ${s.gender}",
                    ),
                    trailing: IconButton(
                      icon: const Icon(Icons.picture_as_pdf),
                      onPressed: () => printOneStudentReport(s),
                    ),
                    onTap: () => _editStudent(s),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  void _addStudent() async {
    final nameC = TextEditingController();
    final admC = TextEditingController();
    final phoneC = TextEditingController();
    String cls = schoolClasses[0];
    String gender = 'Male';
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text("Add Student"),
        content: SingleChildScrollView(
          child: Column(
            children: [
              TextField(
                controller: nameC,
                decoration: const InputDecoration(
                  labelText: "Full Name",
                ),
              ),
              TextField(
                controller: admC,
                decoration: const InputDecoration(
                  labelText: "Admission No",
                ),
              ),
              TextField(
                controller: phoneC,
                decoration: const InputDecoration(
                  labelText: "Parent Phone",
                ),
              ),
              DropdownButtonFormField(
                value: cls,
                items: schoolClasses.map((e) {
                  return DropdownMenuItem(
                    value: e,
                    child: Text(e),
                  );
                }).toList(),
                onChanged: (v) => cls = v!,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text("Save"),
          ),
        ],
      ),
    );
    if (ok == true && nameC.text.isNotEmpty) {
      setState(() {
        schoolStudents.add(
          Student(
            name: nameC.text,
            admissionNo: admC.text,
            studentClass: cls,
            gender: gender,
            parentPhone: phoneC.text,
          ),
        );
      });
      await saveSchoolDataOffline();
    }
  }

  void _editStudent(Student s) async {
    final noteC = TextEditingController(text: s.teacherNote);
    final remarkC = TextEditingController(text: s.teacherRemark);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(s.name),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: remarkC,
              decoration: const InputDecoration(
                labelText: "Teacher Remark",
              ),
            ),
            TextField(
              controller: noteC,
              decoration: const InputDecoration(
                labelText: "Teacher Note",
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text("Save"),
          ),
        ],
      ),
    );
    if (ok == true) {
      setState(() {
        s.teacherRemark = remarkC.text;
        s.teacherNote = noteC.text;
      });
      await saveSchoolDataOffline();
    }
  }
}

class AttendanceScreen extends StatefulWidget {
  const AttendanceScreen({super.key});
  @override
  State<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends State<AttendanceScreen> {
  String cls = 'SS1A';
  @override
  Widget build(BuildContext context) {
    final key = "${todayKey()}_$cls";
    final present = attendanceMap[key] ?? [];
    final students = schoolStudents
        .where((s) => s.studentClass == cls)
        .toList();
    return Scaffold(
      appBar: AppBar(
        title: Text("Attendance - $cls - ${todayDisplay()}"),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: DropdownButtonFormField(
              value: cls,
              items: schoolClasses.map((e) {
                return DropdownMenuItem(value: e, child: Text(e));
              }).toList(),
              onChanged: (v) => setState(() => cls = v!),
            ),
          ),
          Expanded(
            child: ListView.builder(
              itemCount: students.length,
              itemBuilder: (c, i) {
                final s = students[i];
                final isPresent = present.contains(s.admissionNo);
                return CheckboxListTile(
                  value: isPresent,
                  title: Text(s.name),
                  subtitle: Text(s.admissionNo),
                  onChanged: (v) async {
                    setState(() {
                      if (v == true) {
                        present.add(s.admissionNo);
                        pendingSyncAttendance.add({
                          'date': todayKey(),
                          'class': cls,
                          'adm': s.admissionNo,
                          'name': s.name,
                        });
                      } else {
                        present.remove(s.admissionNo);
                      }
                      attendanceMap[key] = present;
                    });
                    await saveAttendanceOffline();
                  },
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () async {
                  final n = await syncAttendanceToFirebase();
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        n > 0 ? "$n synced" : "Saved offline",
                      ),
                    ),
                  );
                  setState(() {});
                },
                child: const Text("SAVE & SYNC"),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class ResultsScreen extends StatefulWidget {
  const ResultsScreen({super.key});
  @override
  State<ResultsScreen> createState() => _ResultsScreenState();
}

class _ResultsScreenState extends State<ResultsScreen> {
  String cls = 'SS1A';
  String subj = 'English';
  @override
  Widget build(BuildContext context) {
    final students = schoolStudents
        .where((s) => s.studentClass == cls)
        .toList();
    return Scaffold(
      appBar: AppBar(title: const Text("Results / Scores")),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField(
                    value: cls,
                    items: schoolClasses.map((e) {
                      return DropdownMenuItem(
                        value: e,
                        child: Text(e),
                      );
                    }).toList(),
                    onChanged: (v) => setState(() => cls = v!),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: DropdownButtonFormField(
                    value: subj,
                    items: schoolSubjects.map((e) {
                      return DropdownMenuItem(
                        value: e,
                        child: Text(e),
                      );
                    }).toList(),
                    onChanged: (v) => setState(() => subj = v!),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView.builder(
              itemCount: students.length,
              itemBuilder: (c, i) {
                final s = students[i];
                final existing =
                    resultScores[s.admissionNo]?[subj];
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment:
                                CrossAxisAlignment.start,
                            children: [
                              Text(
                                s.name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                s.admissionNo,
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: Colors.black54,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: scoreText(existing),
                        ),
                        IconButton(
                          icon: const Icon(Icons.edit),
                          onPressed: () => _enterScore(s),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(
                  child: ElevatedButton(
                    onPressed: () => printAllStudentsInClass(cls),
                    child: const Text("PRINT ALL"),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () =>
                        shareAllReportsToParents(cls, context),
                    child: const Text("SEND TO PARENTS"),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _enterScore(Student s) async {
    final caC = TextEditingController(
      text: (resultScores[s.admissionNo]?[subj]?[0] ?? '').toString(),
    );
    final exC = TextEditingController(
      text: (resultScores[s.admissionNo]?[subj]?[1] ?? '').toString(),
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text("${s.name} - $subj"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: caC,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: "CA /40"),
            ),
            TextField(
              controller: exC,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: "Exam /60",
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text("Save"),
          ),
        ],
      ),
    );
    if (ok == true) {
      final ca = int.tryParse(caC.text) ?? 0;
      final ex = int.tryParse(exC.text) ?? 0;
      setState(() {
        resultScores.putIfAbsent(s.admissionNo, () => {});
        resultScores[s.admissionNo]![subj] = [ca, ex];
      });
      await saveSchoolDataOffline();
    }
  }
}

class IdCardScreen extends StatelessWidget {
  const IdCardScreen({super.key});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("ID Cards")),
      body: ListView.builder(
        itemCount: schoolStudents.length,
        itemBuilder: (c, i) {
          final s = schoolStudents[i];
          return Card(
            child: ListTile(
              leading: CircleAvatar(
                backgroundImage: AssetImage(appLogo),
              ),
              title: Text(s.name),
              subtitle: Text(
                "${s.admissionNo} - ${s.studentClass}",
              ),
              trailing: const Icon(Icons.badge),
            ),
          );
        },
      ),
    );
  }
}

class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key});
  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Admin Settings")),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              "Term: $currentTerm",
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            DropdownButton<String>(
              value: currentTerm,
              items: ['1st Term', '2nd Term', '3rd Term'].map((e) {
                return DropdownMenuItem(value: e, child: Text(e));
              }).toList(),
              onChanged: (v) async {
                setState(() => currentTerm = v!);
                await saveSchoolDataOffline();
              },
            ),
            const SizedBox(height: 12),
            Text(
              "Session: $currentSession",
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text("Classes: ${schoolClasses.join(', ')}"),
            const SizedBox(height: 8),
            Text("Subjects: ${schoolSubjects.join(', ')}"),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () async {
                  await saveSchoolDataOffline();
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text("Saved")),
                  );
                },
                child: const Text("SAVE"),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("About")),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.asset(appLogo, width: 120, height: 120),
            const SizedBox(height: 12),
            const Text(
              "FSTC JALINGO",
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: Colors.green,
              ),
            ),
            const Text(
              "Federal Science & Technical School, Jalingo",
            ),
            const SizedBox(height: 8),
            Text("$currentTerm - $currentSession"),
          ],
        ),
      ),
    );
  }
}
