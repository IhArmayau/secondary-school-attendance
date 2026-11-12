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
import 'package:image_picker/image_picker.dart';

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
String schoolName = 'FEDERAL SCIENCE AND TECHNICAL SCHOOL, JALINGO';
String schoolAddress = 'Hammaruwa Way, Jalingo - Taraba State';

// ===== ADMIN LOGIN - FIREBASE =====
const String defaultAdminUser = 'ADMIN';
const String defaultAdminPass = 'admin1234';
String? currentAdminName;
String? currentAdminUsername;
String? currentAdminDocId;
bool isAdminLoggedIn = false;

Future<bool> checkAdminLogin(String username, String password) async {
  final u = username.trim().toUpperCase();
  final p = password.trim();
  try {
    final snap = await FirebaseFirestore.instance
        .collection('school_admins')
        .where('username', isEqualTo: u)
        .get();
    if (snap.docs.isNotEmpty) {
      final data = snap.docs.first.data();
      if (data['password'] == p) {
        currentAdminName = data['name'] ?? u;
        currentAdminUsername = u;
        currentAdminDocId = snap.docs.first.id;
        return true;
      } else {
        return false;
      }
    }
    final snap2 = await FirebaseFirestore.instance
        .collection('school_admins')
        .get();
    for (var d in snap2.docs) {
      final data = d.data();
      final dbUser = (data['username'] ?? '').toString().toUpperCase();
      if (dbUser == u && data['password'] == p) {
        currentAdminName = data['name'] ?? u;
        currentAdminUsername = u;
        currentAdminDocId = d.id;
        return true;
      }
    }
  } catch (e) {}
  if (u == defaultAdminUser && p == defaultAdminPass) {
    currentAdminName = 'School Admin (Offline)';
    currentAdminUsername = u;
    currentAdminDocId = null;
    return true;
  }
  return false;
}

Future<bool> changeAdminPassword(String oldPass, String newPass) async {
  final u = currentAdminUsername ?? defaultAdminUser;
  try {
    if (currentAdminDocId != null) {
      await FirebaseFirestore.instance
          .collection('school_admins')
          .doc(currentAdminDocId)
          .update({'password': newPass.trim()});
      return true;
    }
    final snap = await FirebaseFirestore.instance
        .collection('school_admins')
        .where('username', isEqualTo: u)
        .get();
    if (snap.docs.isNotEmpty) {
      await FirebaseFirestore.instance
          .collection('school_admins')
          .doc(snap.docs.first.id)
          .update({'password': newPass.trim()});
      currentAdminDocId = snap.docs.first.id;
      return true;
    }
    final doc = await FirebaseFirestore.instance
        .collection('school_admins')
        .add({
      'username': u,
      'password': newPass.trim(),
      'name': currentAdminName ?? u,
      'createdAt': FieldValue.serverTimestamp(),
    });
    currentAdminDocId = doc.id;
    return true;
  } catch (e) {
    return false;
  }
}

Future<void> saveNewAdminToFirebase(
  String username,
  String password,
  String name,
) async {
  try {
    await FirebaseFirestore.instance.collection('school_admins').add({
      'username': username.trim().toUpperCase(),
      'password': password.trim(),
      'name': name.trim(),
      'createdAt': FieldValue.serverTimestamp(),
    });
  } catch (e) {}
}

// ===== STUDENT PHOTO HELPER =====
Future<String?> pickStudentPhoto(
  BuildContext context,
  ImageSource source,
) async {
  try {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: source,
      maxWidth: 800,
      maxHeight: 800,
      imageQuality: 80,
    );
    if (picked == null) return null;
    // Copy to app documents so it stays after picker cache clears
    final dir = await getApplicationDocumentsDirectory();
    final ext = picked.path.split('.').last;
    final fileName =
        'student_${DateTime.now().millisecondsSinceEpoch}.$ext';
    final saved = await File(picked.path).copy('${dir.path}/$fileName');
    return saved.path;
  } catch (e) {
    return null;
  }
}

Widget studentPhotoWidget(Student s, double radius) {
  if (s.photoPath.isNotEmpty && File(s.photoPath).existsSync()) {
    return CircleAvatar(
      radius: radius,
      backgroundImage: FileImage(File(s.photoPath)),
    );
  }
  return CircleAvatar(
    radius: radius,
    child: Text(s.name.isNotEmpty ? s.name[0] : 'S'),
  );
}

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
  String photoPath;
  Student({
    required this.name,
    required this.admissionNo,
    required this.studentClass,
    this.gender = 'Male',
    this.parentPhone = '',
    this.teacherNote = '',
    this.teacherRemark = '',
    this.photoPath = '',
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
              schoolName,
              style: pw.TextStyle(
                fontSize: 16,
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.green900,
              ),
            ),
          ),
          pw.Center(
            child: pw.Text(
              schoolAddress,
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
                  pw.Text("Teacher"),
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
                    pw.Text(teacherForSubject(subj)),
                  ],
                ),
            ],
          ),
          pw.SizedBox(height: 12),
          if (s.teacherRemark.isNotEmpty)
            pw.Text("Remark: ${s.teacherRemark}"),
          if (s.teacherNote.isNotEmpty)
            pw.Text("Note: ${s.teacherNote}"),
          pw.SizedBox(height: 20),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text("Teacher Sign: __________"),
              pw.Text("Principal Sign: __________"),
            ],
          ),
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

// ===== ID CARD PDF - WITH PHOTO =====
pw.Widget idPhotoWidget(Student s, double w, double h) {
  try {
    if (s.photoPath.isNotEmpty && File(s.photoPath).existsSync()) {
      final bytes = File(s.photoPath).readAsBytesSync();
      return pw.ClipRRect(
        horizontalRadius: 35,
        verticalRadius: 35,
        child: pw.Image(
          pw.MemoryImage(bytes),
          width: w,
          height: h,
          fit: pw.BoxFit.cover,
        ),
      );
    }
  } catch (e) {}
  return pw.Container(
    width: w,
    height: h,
    decoration: pw.BoxDecoration(
      shape: pw.BoxShape.circle,
      border: pw.Border.all(color: PdfColors.green900),
    ),
    child: pw.Center(
      child: pw.Text(
        s.name.isNotEmpty ? s.name[0] : "S",
        style: pw.TextStyle(
          fontSize: 28,
          fontWeight: pw.FontWeight.bold,
          color: PdfColors.green900,
        ),
      ),
    ),
  );
}

pw.Widget buildIdCardPdfWidget(Student s) {
  final isVertical = schoolIdCardStyle == IdCardStyle.vertical;
  if (isVertical) {
    return pw.Container(
      width: 230,
      height: 360,
      padding: const pw.EdgeInsets.all(12),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: PdfColors.green900, width: 2),
        borderRadius: pw.BorderRadius.circular(12),
        color: PdfColors.white,
      ),
      child: pw.Column(
        children: [
          pw.Text(
            "FSTC JALINGO",
            style: pw.TextStyle(
              fontSize: 14,
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.green900,
            ),
          ),
          pw.Text(
            "Federal Science & Technical School",
            style: const pw.TextStyle(
              fontSize: 7,
              color: PdfColors.grey700,
            ),
          ),
          pw.Divider(color: PdfColors.green900, thickness: 1.5),
          idPhotoWidget(s, 70, 70),
          pw.SizedBox(height: 8),
          pw.Text(
            s.name,
            style: pw.TextStyle(
              fontSize: 13,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
          pw.Text(s.admissionNo, style: const pw.TextStyle(fontSize: 9)),
          pw.Text(
            "Class: ${s.studentClass}  |  ${s.gender}",
            style: const pw.TextStyle(fontSize: 9),
          ),
          pw.Text(
            "Session: $currentSession",
            style: const pw.TextStyle(fontSize: 9),
          ),
          pw.SizedBox(height: 8),
          pw.BarcodeWidget(
            barcode: pw.Barcode.qrCode(),
            data: s.admissionNo,
            width: 90,
            height: 90,
          ),
          pw.SizedBox(height: 4),
          pw.Text(
            "SCAN FOR ATTENDANCE",
            style: const pw.TextStyle(fontSize: 7, color: PdfColors.grey700),
          ),
          pw.Spacer(),
          pw.Text(
            "Principal Signature",
            style: const pw.TextStyle(fontSize: 7),
          ),
          pw.Text(
            "________________",
            style: const pw.TextStyle(fontSize: 7),
          ),
        ],
      ),
    );
  } else {
    return pw.Container(
      width: 360,
      height: 230,
      padding: const pw.EdgeInsets.all(12),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: PdfColors.green900, width: 2),
        borderRadius: pw.BorderRadius.circular(12),
        color: PdfColors.white,
      ),
      child: pw.Row(
        children: [
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  "FSTC JALINGO",
                  style: pw.TextStyle(
                    fontSize: 14,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.green900,
                  ),
                ),
                pw.Text(
                  "Federal Science & Technical School",
                  style: const pw.TextStyle(
                    fontSize: 7,
                    color: PdfColors.grey700,
                  ),
                ),
                pw.SizedBox(height: 10),
                pw.Text(
                  s.name,
                  style: pw.TextStyle(
                    fontSize: 14,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.Text(
                  s.admissionNo,
                  style: const pw.TextStyle(fontSize: 10),
                ),
                pw.Text(
                  "Class: ${s.studentClass}  |  ${s.gender}",
                  style: const pw.TextStyle(fontSize: 10),
                ),
                pw.Text(
                  "Session: $currentSession",
                  style: const pw.TextStyle(fontSize: 10),
                ),
                pw.Spacer(),
                pw.Text(
                  "Principal Sign: ________",
                  style: const pw.TextStyle(fontSize: 8),
                ),
              ],
            ),
          ),
          pw.Column(
            children: [
              idPhotoWidget(s, 80, 80),
              pw.SizedBox(height: 6),
              pw.BarcodeWidget(
                barcode: pw.Barcode.qrCode(),
                data: s.admissionNo,
                width: 100,
                height: 100,
              ),
              pw.Text(
                "SCAN FOR ATTENDANCE",
                style: const pw.TextStyle(
                  fontSize: 7,
                  color: PdfColors.grey700,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

pw.Page buildIdCardPdfPage(Student s) {
  return pw.Page(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.all(20),
    build: (ctx) => pw.Center(child: buildIdCardPdfWidget(s)),
  );
}

Future<void> printOneIdCard(Student s) async {
  final pdf = pw.Document();
  pdf.addPage(buildIdCardPdfPage(s));
  await Printing.layoutPdf(
    onLayout: (f) async => pdf.save(),
    name: "ID_${s.name}",
  );
}

Future<void> shareOneIdCardPdf(Student s) async {
  final pdf = pw.Document();
  pdf.addPage(buildIdCardPdfPage(s));
  final bytes = await pdf.save();
  final dir = await getTemporaryDirectory();
  final f = File('${dir.path}/ID_${s.name.replaceAll(' ', '_')}.pdf');
  await f.writeAsBytes(bytes);
  await Share.shareXFiles(
    [XFile(f.path)],
    text: "ID Card - ${s.name} - ${s.admissionNo}",
  );
}

Future<void> printAllIdCardsInClass(String cls) async {
  final pdf = pw.Document();
  final students = schoolStudents
      .where((s) => cls == 'All' ? true : s.studentClass == cls)
      .toList();
  for (int i = 0; i < students.length; i += 2) {
    final first = students[i];
    final second = i + 1 < students.length ? students[i + 1] : null;
    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(20),
        build: (ctx) {
          return pw.Column(
            children: [
              buildIdCardPdfWidget(first),
              pw.SizedBox(height: 20),
              if (second != null) buildIdCardPdfWidget(second),
            ],
          );
        },
      ),
    );
  }
  await Printing.layoutPdf(
    onLayout: (f) async => pdf.save(),
    name: "ID_Cards_$cls",
  );
}

Future<void> shareAllIdCardsPdf(String cls) async {
  final pdf = pw.Document();
  final students = schoolStudents
      .where((s) => cls == 'All' ? true : s.studentClass == cls)
      .toList();
  for (int i = 0; i < students.length; i += 2) {
    final first = students[i];
    final second = i + 1 < students.length ? students[i + 1] : null;
    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(20),
        build: (ctx) => pw.Column(
          children: [
            buildIdCardPdfWidget(first),
            pw.SizedBox(height: 20),
            if (second != null) buildIdCardPdfWidget(second),
          ],
        ),
      ),
    );
  }
  final bytes = await pdf.save();
  final dir = await getTemporaryDirectory();
  final f = File('${dir.path}/ID_Cards_$cls.pdf');
  await f.writeAsBytes(bytes);
  await Share.shareXFiles(
    [XFile(f.path)],
    text: "ID Cards - $cls",
  );
}

Future<File> exportResultsToExcel(String cls) async {
  var excel = Excel.createExcel();
  Sheet sheet = excel['Results $cls'];
  sheet.appendRow([
    TextCellValue('Name'),
    TextCellValue('Admission'),
    TextCellValue('Class'),
    TextCellValue('Total'),
    TextCellValue('Average'),
    TextCellValue('Position'),
  ]);
  final students = schoolStudents
      .where((s) => s.studentClass == cls)
      .toList();
  for (var s in students) {
    sheet.appendRow([
      TextCellValue(s.name),
      TextCellValue(s.admissionNo),
      TextCellValue(s.studentClass),
      IntCellValue(totalForStudent(s.admissionNo)),
      DoubleCellValue(avgForStudent(s.admissionNo)),
      TextCellValue(positionSuffix(positionForStudent(s))),
    ]);
  }
  final dir = await getTemporaryDirectory();
  final f = File('${dir.path}/Results_$cls.xlsx');
  await f.writeAsBytes(excel.encode()!);
  return f;
}

Future<File> exportAttendanceToExcel(String dateKey, String cls) async {
  var excel = Excel.createExcel();
  Sheet sheet = excel['Attendance'];
  sheet.appendRow([
    TextCellValue('Date'),
    TextCellValue('Class'),
    TextCellValue('Name'),
    TextCellValue('Admission'),
    TextCellValue('Status'),
  ]);
  final key = "${dateKey}_$cls";
  final present = attendanceMap[key] ?? [];
  final students = schoolStudents
      .where((s) => s.studentClass == cls)
      .toList();
  for (var s in students) {
    sheet.appendRow([
      TextCellValue(dateKey),
      TextCellValue(cls),
      TextCellValue(s.name),
      TextCellValue(s.admissionNo),
      TextCellValue(
        present.contains(s.admissionNo) ? 'Present' : 'Absent',
      ),
    ]);
  }
  final dir = await getTemporaryDirectory();
  final f = File('${dir.path}/Attendance_${cls}_$dateKey.xlsx');
  await f.writeAsBytes(excel.encode()!);
  return f;
}

Future<void> saveSchoolDataOffline() async {
  final p = await SharedPreferences.getInstance();
  await p.setStringList('schoolClasses', schoolClasses);
  await p.setStringList('schoolSubjects', schoolSubjects);
  await p.setString('schoolTerm', currentTerm);
  await p.setString('schoolSession', currentSession);
  await p.setString('schoolName', schoolName);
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
        'photo': s.photoPath,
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
  schoolName = p.getString('schoolName') ?? schoolName;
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
        photoPath: m['photo'] ?? '',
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

  Widget _adminBtn() {
    return SizedBox(
      width: double.infinity,
      height: 56,
      child: ElevatedButton.icon(
        icon: const Icon(Icons.settings),
        label: Text(
          isAdminLoggedIn
              ? "Admin Settings - ${currentAdminName ?? 'Admin'}"
              : "Admin Settings (Login)",
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.grey,
          foregroundColor: Colors.white,
        ),
        onPressed: () async {
          if (isAdminLoggedIn) {
            await Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const AdminScreen()),
            );
          } else {
            await Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const AdminLoginScreen()),
            );
          }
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
                          });
                        },
                        child: const Text("LOGOUT"),
                      ),
                    ],
                  ),
                ),
              if (isAdminLoggedIn)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade200,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.admin_panel_settings,
                        color: Colors.grey,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          "Admin: ${currentAdminName ?? 'Admin'} (${currentAdminUsername ?? ''})",
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () {
                          setState(() {
                            isAdminLoggedIn = false;
                            currentAdminName = null;
                            currentAdminUsername = null;
                            currentAdminDocId = null;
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
                icon: Icons.qr_code_scanner,
                label: "Scan ID / QR Attendance",
                color: Colors.redAccent,
                screen: const QrScanScreen(),
              ),
              const SizedBox(height: 12),
              _adminBtn(),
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

class AdminLoginScreen extends StatefulWidget {
  const AdminLoginScreen({super.key});
  @override
  State<AdminLoginScreen> createState() => _AdminLoginScreenState();
}

class _AdminLoginScreenState extends State<AdminLoginScreen> {
  final userC = TextEditingController();
  final passC = TextEditingController();
  bool loading = false;
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Admin Login"),
        backgroundColor: Colors.grey.shade700,
        foregroundColor: Colors.white,
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            const Icon(
              Icons.admin_panel_settings,
              size: 80,
              color: Colors.grey,
            ),
            const SizedBox(height: 12),
            const Text(
              "Only Admin can open Settings",
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 20),
            TextField(
              controller: userC,
              decoration: const InputDecoration(
                labelText: "Admin Username (e.g ADMIN)",
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.person),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: passC,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: "Admin Password",
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.lock),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.grey.shade800,
                  foregroundColor: Colors.white,
                ),
                onPressed: () async {
                  if (userC.text.trim().isEmpty ||
                      passC.text.trim().isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text("Enter username and password"),
                      ),
                    );
                    return;
                  }
                  setState(() => loading = true);
                  final ok = await checkAdminLogin(userC.text, passC.text);
                  setState(() => loading = false);
                  if (ok) {
                    setState(() => isAdminLoggedIn = true);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          "Welcome Admin - ${currentAdminName ?? ''}",
                        ),
                      ),
                    );
                    Navigator.pushReplacement(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const AdminScreen(),
                      ),
                    );
                  } else {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          "Wrong admin username or password - Check Firebase school_admins",
                        ),
                      ),
                    );
                  }
                },
                child: loading
                    ? const CircularProgressIndicator(color: Colors.white)
                    : const Text("LOGIN AS ADMIN"),
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              "Default: ADMIN / admin1234\nYou can change it in Firebase > school_admins",
              textAlign: TextAlign.center,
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
      appBar: AppBar(
        title: const Text("Students"),
        actions: [
          IconButton(
            icon: const Icon(Icons.file_download),
            onPressed: () async {
              final f = await exportResultsToExcel(
                filterClass == 'All' ? 'SS1A' : filterClass,
              );
              await Share.shareXFiles([XFile(f.path)]);
            },
          ),
        ],
      ),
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
                    leading: studentPhotoWidget(s, 22),
                    title: Text(
                      s.name,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    subtitle: Text(
                      "${s.admissionNo} - ${s.studentClass} - ${s.gender}\nParent: ${s.parentPhone}",
                    ),
                    isThreeLine: true,
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.picture_as_pdf),
                          onPressed: () => printOneStudentReport(s),
                        ),
                        IconButton(
                          icon: const Icon(Icons.share),
                          onPressed: () => shareOneStudentPdf(s),
                        ),
                        IconButton(
                          icon: const Icon(
                            Icons.delete,
                            color: Colors.red,
                          ),
                          onPressed: () async {
                            setState(() {
                              schoolStudents.remove(s);
                            });
                            await saveSchoolDataOffline();
                          },
                        ),
                      ],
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
    String photoPath = '';
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (ctx, setD) {
          return AlertDialog(
            title: const Text("Add Student"),
            content: SingleChildScrollView(
              child: Column(
                children: [
                  // ===== PHOTO UPLOAD =====
                  GestureDetector(
                    onTap: () async {
                      final p = await pickStudentPhoto(
                        context,
                        ImageSource.camera,
                      );
                      if (p != null) setD(() => photoPath = p);
                    },
                    child: Container(
                      width: 100,
                      height: 100,
                      decoration: BoxDecoration(
                        color: Colors.grey.shade200,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.green),
                      ),
                      child: photoPath.isNotEmpty
                          ? ClipOval(
                              child: Image.file(
                                File(photoPath),
                                fit: BoxFit.cover,
                              ),
                            )
                          : const Icon(
                              Icons.camera_alt,
                              size: 40,
                              color: Colors.grey,
                            ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    "Tap photo to take with Camera",
                    style: TextStyle(fontSize: 11, color: Colors.black54),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.camera_alt),
                          label: const Text("Camera"),
                          onPressed: () async {
                            final p = await pickStudentPhoto(
                              context,
                              ImageSource.camera,
                            );
                            if (p != null) setD(() => photoPath = p);
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.photo),
                          label: const Text("Gallery"),
                          onPressed: () async {
                            final p = await pickStudentPhoto(
                              context,
                              ImageSource.gallery,
                            );
                            if (p != null) setD(() => photoPath = p);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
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
                    keyboardType: TextInputType.phone,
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
                  DropdownButtonFormField(
                    value: gender,
                    items: ['Male', 'Female'].map((e) {
                      return DropdownMenuItem(value: e, child: Text(e));
                    }).toList(),
                    onChanged: (v) => gender = v!,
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
          );
        },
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
            photoPath: photoPath,
          ),
        );
      });
      await saveSchoolDataOffline();
    }
  }

  void _editStudent(Student s) async {
    final noteC = TextEditingController(text: s.teacherNote);
    final remarkC = TextEditingController(text: s.teacherRemark);
    String photoPath = s.photoPath;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (ctx, setD) {
          return AlertDialog(
            title: Text(s.name),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  GestureDetector(
                    onTap: () async {
                      final p = await pickStudentPhoto(
                        context,
                        ImageSource.camera,
                      );
                      if (p != null) setD(() => photoPath = p);
                    },
                    child: Container(
                      width: 90,
                      height: 90,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.green),
                        color: Colors.grey.shade200,
                      ),
                      child: photoPath.isNotEmpty &&
                              File(photoPath).existsSync()
                          ? ClipOval(
                              child: Image.file(
                                File(photoPath),
                                fit: BoxFit.cover,
                              ),
                            )
                          : const Icon(Icons.camera_alt, size: 35),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.camera_alt),
                          label: const Text("Camera"),
                          onPressed: () async {
                            final p = await pickStudentPhoto(
                              context,
                              ImageSource.camera,
                            );
                            if (p != null) setD(() => photoPath = p);
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.photo),
                          label: const Text("Gallery"),
                          onPressed: () async {
                            final p = await pickStudentPhoto(
                              context,
                              ImageSource.gallery,
                            );
                            if (p != null) setD(() => photoPath = p);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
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
          );
        },
      ),
    );
    if (ok == true) {
      setState(() {
        s.teacherRemark = remarkC.text;
        s.teacherNote = noteC.text;
        s.photoPath = photoPath;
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
        actions: [
          IconButton(
            icon: const Icon(Icons.file_download),
            onPressed: () async {
              final f = await exportAttendanceToExcel(todayKey(), cls);
              await Share.shareXFiles([XFile(f.path)]);
            },
          ),
          IconButton(
            icon: const Icon(Icons.cloud_download),
            onPressed: () async {
              await loadAttendanceFromFirebase(todayKey(), cls);
              setState(() {});
            },
          ),
        ],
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
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text(
              "${present.length} / ${students.length} Present",
              style: const TextStyle(fontWeight: FontWeight.bold),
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
                  secondary: studentPhotoWidget(s, 20),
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
      appBar: AppBar(
        title: const Text("Results / Scores"),
        actions: [
          IconButton(
            icon: const Icon(Icons.file_download),
            onPressed: () async {
              final f = await exportResultsToExcel(cls);
              await Share.shareXFiles([XFile(f.path)]);
            },
          ),
        ],
      ),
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
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text(
              "Teacher: ${teacherForSubject(subj)}",
              style: const TextStyle(color: Colors.black54),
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
    final cur = resultScores[s.admissionNo]?[subj];
    final caC = TextEditingController(
      text: cur == null ? '' : cur[0].toString(),
    );
    final exC = TextEditingController(
      text: cur == null ? '' : cur[1].toString(),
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

class IdCardScreen extends StatefulWidget {
  const IdCardScreen({super.key});
  @override
  State<IdCardScreen> createState() => _IdCardScreenState();
}

class _IdCardScreenState extends State<IdCardScreen> {
  String filterClass = 'All';
  @override
  Widget build(BuildContext context) {
    final list = filterClass == 'All'
        ? schoolStudents
        : schoolStudents
            .where((s) => s.studentClass == filterClass)
            .toList();
    return Scaffold(
      appBar: AppBar(
        title: const Text("ID Cards"),
        actions: [
          IconButton(
            icon: const Icon(Icons.swap_horiz),
            onPressed: () async {
              setState(() {
                schoolIdCardStyle =
                    schoolIdCardStyle == IdCardStyle.vertical
                        ? IdCardStyle.horizontal
                        : IdCardStyle.vertical;
              });
              await saveSchoolDataOffline();
            },
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: DropdownButtonFormField(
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
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    icon: const Icon(Icons.print),
                    label: Text("PRINT ALL - $filterClass"),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.teal,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () => printAllIdCardsInClass(filterClass),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.share),
                    label: const Text("SHARE ALL PDF"),
                    onPressed: () => shareAllIdCardsPdf(filterClass),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: ListView.builder(
              itemCount: list.length,
              itemBuilder: (c, i) {
                final s = list[i];
                return Card(
                  child: ListTile(
                    leading: studentPhotoWidget(s, 22),
                    title: Text(s.name),
                    subtitle: Text(
                      "${s.admissionNo} - ${s.studentClass}",
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: const Icon(
                            Icons.print,
                            color: Colors.teal,
                          ),
                          onPressed: () => printOneIdCard(s),
                        ),
                        IconButton(
                          icon: const Icon(
                            Icons.share,
                            color: Colors.blue,
                          ),
                          onPressed: () => shareOneIdCardPdf(s),
                        ),
                      ],
                    ),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => IdCardDetailScreen(student: s),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class IdCardDetailScreen extends StatelessWidget {
  final Student student;
  const IdCardDetailScreen({super.key, required this.student});
  @override
  Widget build(BuildContext context) {
    final isVertical = schoolIdCardStyle == IdCardStyle.vertical;
    final hasPhoto = student.photoPath.isNotEmpty &&
        File(student.photoPath).existsSync();
    return Scaffold(
      appBar: AppBar(
        title: Text(student.name),
        actions: [
          IconButton(
            icon: const Icon(Icons.share),
            onPressed: () => shareOneIdCardPdf(student),
          ),
        ],
      ),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: isVertical ? 320 : 520,
              height: isVertical ? 520 : 320,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.green, width: 2),
              ),
              child: isVertical
                  ? Column(
                      children: [
                        hasPhoto
                            ? ClipOval(
                                child: Image.file(
                                  File(student.photoPath),
                                  width: 90,
                                  height: 90,
                                  fit: BoxFit.cover,
                                ),
                              )
                            : Image.asset(appLogo, width: 90, height: 90),
                        const Text(
                          "FSTC JALINGO",
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            color: Colors.green,
                          ),
                        ),
                        Text(
                          student.name,
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(student.admissionNo),
                        Text(student.studentClass),
                        Text("Session: $currentSession"),
                        const SizedBox(height: 10),
                        QrImageView(
                          data: student.admissionNo,
                          size: 120,
                        ),
                        const Text(
                          "Scan for Attendance",
                          style: TextStyle(fontSize: 11),
                        ),
                        const Spacer(),
                        const Text(
                          "Principal Signature: __________",
                          style: TextStyle(fontSize: 11),
                        ),
                      ],
                    )
                  : Row(
                      children: [
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              hasPhoto
                                  ? ClipOval(
                                      child: Image.file(
                                        File(student.photoPath),
                                        width: 80,
                                        height: 80,
                                        fit: BoxFit.cover,
                                      ),
                                    )
                                  : Image.asset(
                                      appLogo,
                                      width: 80,
                                      height: 80,
                                    ),
                              Text(
                                student.name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(student.admissionNo),
                              Text(student.studentClass),
                            ],
                          ),
                        ),
                        QrImageView(
                          data: student.admissionNo,
                          size: 130,
                        ),
                      ],
                    ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    icon: const Icon(Icons.print),
                    label: const Text("PRINT THIS ONE"),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.teal,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () => printOneIdCard(student),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.share),
                    label: const Text("SHARE PDF"),
                    onPressed: () => shareOneIdCardPdf(student),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                icon: const Icon(Icons.print),
                label: Text("PRINT ALL - ${student.studentClass}"),
                onPressed: () =>
                    printAllIdCardsInClass(student.studentClass),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class QrScanScreen extends StatefulWidget {
  const QrScanScreen({super.key});
  @override
  State<QrScanScreen> createState() => _QrScanScreenState();
}

class _QrScanScreenState extends State<QrScanScreen> {
  String? lastScanned;
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Scan ID - Attendance")),
      body: Column(
        children: [
          Expanded(
            child: MobileScanner(
              onDetect: (cap) {
                final code = cap.barcodes.first.rawValue;
                if (code != null && code != lastScanned) {
                  setState(() => lastScanned = code);
                  _markAttendance(code);
                }
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              lastScanned == null
                  ? "Point camera at student QR"
                  : "Scanned: $lastScanned",
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
          if (lastScanned != null)
            Padding(
              padding: const EdgeInsets.all(12),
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
                },
                child: const Text("SAVE & SYNC"),
              ),
            ),
        ],
      ),
    );
  }

  void _markAttendance(String adm) async {
    final s = schoolStudents.where((e) => e.admissionNo == adm).toList();
    if (s.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Student not found")),
      );
      return;
    }
    final student = s.first;
    final key = "${todayKey()}_${student.studentClass}";
    final present = attendanceMap[key] ?? [];
    if (!present.contains(adm)) {
      present.add(adm);
      attendanceMap[key] = present;
      pendingSyncAttendance.add({
        'date': todayKey(),
        'class': student.studentClass,
        'adm': adm,
        'name': student.name,
      });
      await saveAttendanceOffline();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("${student.name} marked Present")),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("${student.name} already present")),
      );
    }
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
    if (!isAdminLoggedIn) {
      return Scaffold(
        appBar: AppBar(title: const Text("Admin - Locked")),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.lock, size: 60, color: Colors.grey),
              const Text("Please login as Admin first"),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: () => Navigator.pushReplacement(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const AdminLoginScreen(),
                  ),
                ),
                child: const Text("GO TO ADMIN LOGIN"),
              ),
            ],
          ),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: Text("Admin - ${currentAdminName ?? 'Admin'}"),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: () {
              setState(() {
                isAdminLoggedIn = false;
                currentAdminName = null;
                currentAdminUsername = null;
                currentAdminDocId = null;
              });
              Navigator.pop(context);
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.green.shade50,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "Logged in as: ${currentAdminName ?? 'Admin'}",
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.green,
                    ),
                  ),
                  Text("Username: ${currentAdminUsername ?? ''}"),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.orange.shade50,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.orange.shade200),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.lock_reset, color: Colors.orange),
                      SizedBox(width: 8),
                      Text(
                        "Admin Password",
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    "Change your own password. Old password will stop working.",
                    style: TextStyle(fontSize: 12, color: Colors.black54),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      icon: const Icon(Icons.lock_reset),
                      label: const Text("CHANGE MY PASSWORD"),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.orange,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () => _changePassword(),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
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
            const Text(
              "Teachers",
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            ...schoolTeachers.map(
              (t) => Card(
                child: ListTile(
                  title: Text(t.name),
                  subtitle: Text(
                    "${t.username} - ${t.assignedClasses.join(', ')} - ${t.assignedSubjects.join(', ')}",
                  ),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete, color: Colors.red),
                    onPressed: () async {
                      setState(() {
                        schoolTeachers.remove(t);
                      });
                      await saveTeachersOffline();
                    },
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                icon: const Icon(Icons.person_add),
                label: const Text("ADD TEACHER"),
                onPressed: () => _addTeacher(),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              "Add New Admin (Saves to Firebase)",
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                icon: const Icon(Icons.admin_panel_settings),
                label: const Text("ADD NEW ADMIN"),
                onPressed: () => _addAdmin(),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () async {
                  await saveSchoolDataOffline();
                  await saveTeachersOffline();
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text("Saved")),
                  );
                },
                child: const Text("SAVE ALL"),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _addTeacher() async {
    final nC = TextEditingController();
    final uC = TextEditingController();
    final pC = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text("Add Teacher"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nC,
              decoration: const InputDecoration(labelText: "Full Name"),
            ),
            TextField(
              controller: uC,
              decoration: const InputDecoration(
                labelText: "Username e.g MUSA",
              ),
            ),
            TextField(
              controller: pC,
              decoration: const InputDecoration(labelText: "Password"),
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
    if (ok == true && nC.text.isNotEmpty) {
      setState(() {
        schoolTeachers.add(
          Teacher(
            name: nC.text,
            username: uC.text.trim().toUpperCase(),
            password: pC.text.trim(),
            assignedClasses: [schoolClasses[0]],
            assignedSubjects: [schoolSubjects[0]],
          ),
        );
      });
      await saveTeachersOffline();
    }
  }

  void _addAdmin() async {
    final nC = TextEditingController();
    final uC = TextEditingController();
    final pC = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text("Add New Admin"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nC,
              decoration: const InputDecoration(
                labelText: "Admin Full Name",
              ),
            ),
            TextField(
              controller: uC,
              decoration: const InputDecoration(
                labelText: "Username e.g PRINCIPAL",
              ),
            ),
            TextField(
              controller: pC,
              decoration: const InputDecoration(labelText: "Password"),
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
            child: const Text("Save to Firebase"),
          ),
        ],
      ),
    );
    if (ok == true && uC.text.isNotEmpty && pC.text.isNotEmpty) {
      await saveNewAdminToFirebase(
        uC.text,
        pC.text,
        nC.text.isEmpty ? uC.text : nC.text,
      );
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            "Admin ${uC.text.toUpperCase()} saved to Firebase",
          ),
        ),
      );
    }
  }

  void _changePassword() async {
    final oldC = TextEditingController();
    final newC = TextEditingController();
    final confirmC = TextEditingController();
    bool showOld = false;
    bool showNew = false;
    bool showConfirm = false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (ctx, setD) {
          return AlertDialog(
            title: const Text("Change My Password"),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    "Admin: ${currentAdminUsername ?? ''}",
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: oldC,
                    obscureText: !showOld,
                    decoration: InputDecoration(
                      labelText: "Old Password",
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                        icon: Icon(
                          showOld
                              ? Icons.visibility_off
                              : Icons.visibility,
                        ),
                        onPressed: () => setD(() => showOld = !showOld),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: newC,
                    obscureText: !showNew,
                    decoration: InputDecoration(
                      labelText: "New Password",
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                        icon: Icon(
                          showNew
                              ? Icons.visibility_off
                              : Icons.visibility,
                        ),
                        onPressed: () => setD(() => showNew = !showNew),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: confirmC,
                    obscureText: !showConfirm,
                    decoration: InputDecoration(
                      labelText: "Confirm New Password",
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                        icon: Icon(
                          showConfirm
                              ? Icons.visibility_off
                              : Icons.visibility,
                        ),
                        onPressed: () =>
                            setD(() => showConfirm = !showConfirm),
                      ),
                    ),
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
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.orange,
                ),
                onPressed: () {
                  if (oldC.text.isEmpty ||
                      newC.text.isEmpty ||
                      confirmC.text.isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text("Fill all 3 fields"),
                      ),
                    );
                    return;
                  }
                  if (newC.text != confirmC.text) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text("New passwords do not match"),
                      ),
                    );
                    return;
                  }
                  if (newC.text.length < 4) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          "New password must be at least 4 characters",
                        ),
                      ),
                    );
                    return;
                  }
                  Navigator.pop(c, true);
                },
                child: const Text(
                  "CHANGE PASSWORD",
                  style: TextStyle(color: Colors.white),
                ),
              ),
            ],
          );
        },
      ),
    );
    if (ok == true) {
      final isOldCorrect = await checkAdminLogin(
        currentAdminUsername ?? '',
        oldC.text,
      );
      if (!isOldCorrect) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Old password is WRONG - not changed"),
          ),
        );
        return;
      }
      final success = await changeAdminPassword(oldC.text, newC.text);
      if (success) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              "Password changed! Use new password next time. Saved to Firebase.",
            ),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Failed - Check internet and try again"),
          ),
        );
      }
    }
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
            const SizedBox(height: 12),
            ElevatedButton.icon(
              icon: const Icon(Icons.save_alt),
              label: const Text("Save ID Card Sample to Gallery"),
              onPressed: () async {
                try {
                  await Gal.putImage(appLogo);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text("Saved")),
                  );
                } catch (e) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text("Could not save"),
                    ),
                  );
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}
