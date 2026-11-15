import 'dart:async';
import 'dart:io';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:share_plus/share_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:excel/excel.dart';

import 'models/student.dart';
import 'tabs/portal_tabs.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp().timeout(const Duration(seconds: 3));
  } catch (e) {
    debugPrint("Firebase initialization warning: $e");
  }
  runApp(const SchoolApp());
  Future.microtask(() async {
    try {
      await loadAiSettings().timeout(const Duration(seconds: 3));
    } catch (e) {}
    try {
      await loadSchoolDataOffline().timeout(const Duration(seconds: 6));
    } catch (e) {
      debugPrint("Offline loading warning: $e");
    }
    try {
      await loadAttendanceOffline().timeout(const Duration(seconds: 3));
    } catch (e) {}
    try {
      await loadTeachersOffline().timeout(const Duration(seconds: 6));
    } catch (e) {}
    try {
      await syncAttendanceToFirebase().timeout(const Duration(seconds: 5));
    } catch (e) {
      debugPrint("Background sync warning: $e");
    }
  });
}

const String appLogo = 'assets/icon/fstc_logo.jpeg';
IdCardStyle schoolIdCardStyle = IdCardStyle.vertical;
List<String> schoolClasses = ['SS1A','SS1B','SS1C','SS2A','SS2B','SS3A'];
List<String> schoolSubjects = ['English','Mathematics','Biology','Chemistry','Physics','Economics','CRS','Geography'];
String currentTerm = '1st Term';
String currentSession = '2025/2026';
String schoolName = 'Federal Science & Technical College';
String schoolNameCaps = 'FEDERAL SCIENCE AND TECHNICAL COLLEGE, JALINGO';
String schoolAddress = 'Jalingo - Taraba State';
String adminDashboardFilter = 'All';
String idCardValidTill = 'June 2028';
String schoolEmergencyNumber = '0800 000 0000';

String openRouterApiKey = "";
// LOCKED - Professional: Only GPT-4o Mini. No model picker.
const String lockedAiModel = "openai/gpt-4o-mini";
String openRouterModel = lockedAiModel;

Future<void> loadAiSettings() async {
  final p = await SharedPreferences.getInstance();
  openRouterApiKey = p.getString('openRouterApiKey') ?? "";
  // Force locked model - ignore any old saved model (Llama, Gemini, etc.)
  openRouterModel = lockedAiModel;
  await p.setString('openRouterModel', lockedAiModel);
}

// Second param kept optional so old calls still compile, but it is IGNORED - model is locked.
Future<void> saveAiSettings(String key, [String? ignoredModel]) async {
  openRouterApiKey = key.trim();
  openRouterModel = lockedAiModel;
  final p = await SharedPreferences.getInstance();
  await p.setString('openRouterApiKey', openRouterApiKey);
  await p.setString('openRouterModel', lockedAiModel);
}

pw.MemoryImage? cachedPdfLogo;
Future<pw.MemoryImage?> loadLogoForPdf() async {
  if (cachedPdfLogo != null) return cachedPdfLogo;
  try {
    final data = await rootBundle.load(appLogo);
    cachedPdfLogo = pw.MemoryImage(data.buffer.asUint8List());
    return cachedPdfLogo;
  } catch (e) { return null; }
}

Future<pw.MemoryImage?> loadStudentPhotoForPdf(String? path) async {
  if (path == null || path.isEmpty) return null;
  try {
    final file = File(path);
    if (await file.exists()) {
      final bytes = await file.readAsBytes();
      return pw.MemoryImage(bytes);
    }
  } catch(e){}
  return null;
}

pw.Widget pdfLogoWidget(pw.MemoryImage? logo, double size){
  if (logo == null) return pw.Container(width: size, height: size, decoration: pw.BoxDecoration(shape: pw.BoxShape.circle, border: pw.Border.all(color: PdfColors.green900)), child: pw.Center(child: pw.Text("FSTC", style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: PdfColors.green900))));
  return pw.Container(width: size, height: size, decoration: pw.BoxDecoration(shape: pw.BoxShape.circle, border: pw.Border.all(color: PdfColors.green900, width: 1)), child: pw.ClipOval(child: pw.Image(logo, width: size, height: size, fit: pw.BoxFit.cover)));
}

pw.Widget pdfStudentPhotoWidget(pw.MemoryImage? photo, String name, double size){
  if (photo == null) {
    return pw.Container(
      width: size, height: size,
      decoration: pw.BoxDecoration(shape: pw.BoxShape.circle, border: pw.Border.all(color: PdfColors.green900, width: 1.5)),
      child: pw.Center(child: pw.Text(getDisplayInitial(name), style: pw.TextStyle(fontSize: size * 0.4, fontWeight: pw.FontWeight.bold, color: PdfColors.green900)))
    );
  }
  return pw.Container(
    width: size, height: size,
    decoration: pw.BoxDecoration(shape: pw.BoxShape.circle, border: pw.Border.all(color: PdfColors.green900, width: 1.5)),
    child: pw.ClipOval(child: pw.Image(photo, width: size, height: size, fit: pw.BoxFit.cover))
  );
}

// ================= PROFESSIONAL WELCOME HELPERS =================
String formatProfessionalName(String raw) {
  String n = raw.trim();
  if (n.isEmpty) return "Admin";
  if (n.toUpperCase() == "ADMIN") return "Admin";
  if (n.toUpperCase() == "PRINCIPAL") return "Principal";
  if (n.toUpperCase().contains("COLLEGE ADMIN")) return "Admin";
  if (n.toUpperCase().contains("(OFFLINE)")) {
    n = n.replaceAll(RegExp(r'\(offline\)', caseSensitive: false), '').trim();
    if (n.isEmpty) return "Admin";
  }
  String prefix = "";
  if (n.startsWith("Mr. ")) { prefix = "Mr. "; n = n.substring(4); }
  else if (n.startsWith("Mrs. ")) { prefix = "Mrs. "; n = n.substring(5); }
  else if (n.startsWith("Miss ")) { prefix = "Miss "; n = n.substring(6); }
  else if (n.toUpperCase().startsWith("MR ")) { prefix = "Mr. "; n = n.substring(3); }
  else if (n.toUpperCase().startsWith("MRS ")) { prefix = "Mrs. "; n = n.substring(4); }
  final parts = n.toLowerCase().split(' ').where((e) => e.isNotEmpty).toList();
  final formatted = parts.map((p) {
    if (p.contains("'")) {
      final sub = p.split("'");
      return sub[0][0].toUpperCase() + sub[0].substring(1) + "'" + (sub.length > 1 ? sub[1] : "");
    }
    return p[0].toUpperCase() + p.substring(1);
  }).join(' ');
  return "$prefix$formatted".trim();
}

String greetingForNow() {
  final hour = DateTime.now().hour;
  if (hour < 12) return "Good Morning";
  if (hour < 17) return "Good Afternoon";
  return "Good Evening";
}

String todayDisplayLong() {
  final n = DateTime.now();
  const weekdays = ['Monday','Tuesday','Wednesday','Thursday','Friday','Saturday','Sunday'];
  const months = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
  return "${weekdays[n.weekday - 1]}, ${n.day} ${months[n.month - 1]} ${n.year}";
}

String getDisplayInitial(String fullName){
  String n = formatProfessionalName(fullName);
  if(n.startsWith('Mr. ')) n = n.substring(4);
  if(n.startsWith('Mrs. ')) n = n.substring(5);
  if(n.startsWith('Miss ')) n = n.substring(6);
  if(n.isEmpty) return "S";
  return n[0].toUpperCase();
}

List<String> allowedClassesForCurrentUser() {
  if (isAdminLoggedIn || isPrincipalLoggedIn) return schoolClasses;
  if (currentTeacher != null) return currentTeacher!.assignedClasses;
  return schoolClasses;
}
List<String> allowedSubjectsForCurrentUser() {
  if (isAdminLoggedIn || isPrincipalLoggedIn) return schoolSubjects;
  if (currentTeacher != null) return currentTeacher!.assignedSubjects;
  return schoolSubjects;
}

const String defaultAdminUser = 'ADMIN';
const String defaultAdminPass = 'admin1234';
String? currentAdminName;
String? currentAdminUsername;
String? currentAdminDocId;
bool isAdminLoggedIn = false;
bool isPrincipalLoggedIn = false;
bool get isAdminViewOnlyForComments => isAdminLoggedIn && !isPrincipalLoggedIn;

Future<void> cacheAdminOffline(String username, String password, String name, String? docId) async {
  final p = await SharedPreferences.getInstance();
  final raw = p.getString('offline_admins_map') ?? '{}';
  final Map<String, dynamic> admins = jsonDecode(raw);
  admins[username.trim().toUpperCase()] = {
    'password': password.trim(),
    'name': formatProfessionalName(name),
    'docId': docId,
  };
  await p.setString('offline_admins_map', jsonEncode(admins));
}

Future<bool> checkAdminLogin(String username, String password) async {
  final u = username.trim().toUpperCase();
  final p = password.trim();
  final prefs = await SharedPreferences.getInstance();
  final raw = prefs.getString('offline_admins_map');
  if (raw != null) {
    try {
      final Map<String, dynamic> admins = jsonDecode(raw);
      if (admins.containsKey(u)) {
        if (admins[u]['password'] == p) {
          currentAdminName = formatProfessionalName(admins[u]['name'] ?? u);
          currentAdminUsername = u;
          currentAdminDocId = admins[u]['docId'];
          return true;
        } else {
          return false;
        }
      }
    } catch (_) {}
  }
  try {
    final snap = await FirebaseFirestore.instance.collection('school_admins').where('username', isEqualTo: u).get().timeout(const Duration(seconds: 4));
    if (snap.docs.isNotEmpty) {
      final data = snap.docs.first.data();
      if (data['password'] == p) {
        currentAdminName = formatProfessionalName(data['name'] ?? u);
        currentAdminUsername = u;
        currentAdminDocId = snap.docs.first.id;
        await cacheAdminOffline(u, p, currentAdminName!, currentAdminDocId);
        return true;
      } else {
        return false;
      }
    }
  } catch (e) {}
  if (u == defaultAdminUser && p == defaultAdminPass) {
    currentAdminName = 'Admin';
    currentAdminUsername = u;
    currentAdminDocId = null;
    return true;
  }
  return false;
}

Future<bool> changeAdminPassword(String oldPass, String newPass) async {
  final u = currentAdminUsername ?? defaultAdminUser;
  final cleanNew = newPass.trim();
  try {
    if (currentAdminDocId != null) {
      await FirebaseFirestore.instance.collection('school_admins').doc(currentAdminDocId).update({'password': cleanNew}).timeout(const Duration(seconds: 4));
    } else {
      final snap = await FirebaseFirestore.instance.collection('school_admins').where('username', isEqualTo: u).get().timeout(const Duration(seconds: 4));
      if (snap.docs.isNotEmpty) {
        await FirebaseFirestore.instance.collection('school_admins').doc(snap.docs.first.id).update({'password': cleanNew});
        currentAdminDocId = snap.docs.first.id;
      } else {
        final doc = await FirebaseFirestore.instance.collection('school_admins').add({
          'username': u,
          'password': cleanNew,
          'name': currentAdminName ?? u,
          'createdAt': FieldValue.serverTimestamp(),
        }).timeout(const Duration(seconds: 4));
        currentAdminDocId = doc.id;
      }
    }
    await cacheAdminOffline(u, cleanNew, currentAdminName ?? u, currentAdminDocId);
    return true;
  } catch (e) {
    await cacheAdminOffline(u, cleanNew, currentAdminName ?? u, currentAdminDocId);
    return true;
  }
}

Future<void> saveNewAdminToFirebase(String username, String password, String name) async {
  final u = username.trim().toUpperCase();
  final p = password.trim();
  final n = formatProfessionalName(name);
  String? docId;
  try {
    final doc = await FirebaseFirestore.instance.collection('school_admins').add({
      'username': u,
      'password': p,
      'name': n,
      'createdAt': FieldValue.serverTimestamp(),
    }).timeout(const Duration(seconds: 4));
    docId = doc.id;
  } catch (e) {}
  await cacheAdminOffline(u, p, n, docId);
}

List<Teacher> schoolTeachers = [
  Teacher(name: 'Mr. Habibu Armaya\'u', username: 'HABIBU', password: '1234', assignedClasses: ['SS1A'], assignedSubjects: ['English'], isClassTeacher: true),
  Teacher(name: 'Mr. Musa Ibrahim', username: 'MUSA', password: '1234', assignedClasses: ['SS1A','SS1B'], assignedSubjects: ['Mathematics']),
  Teacher(name: 'Mrs. Amina Yusuf', username: 'AMINA', password: '1234', assignedClasses: ['SS1A','SS2A'], assignedSubjects: ['English']),
  Teacher(name: 'Mr. John Okafor', username: 'JOHN', password: '1234', assignedClasses: ['SS1A','SS1B','SS2A'], assignedSubjects: ['Biology','Chemistry']),
];
Teacher? currentTeacher;

Future<void> saveTeachersOffline() async {
  final p = await SharedPreferences.getInstance();
  await p.setStringList('schoolTeachers', schoolTeachers.map((t) => jsonEncode({'name':t.name,'user':t.username,'pass':t.password,'classes':t.assignedClasses,'subjects':t.assignedSubjects,'isClassTeacher':t.isClassTeacher})).toList());
  try {
    for (var t in schoolTeachers) {
      await FirebaseFirestore.instance.collection('school_teachers').doc(t.username).set({'name': t.name,'username': t.username,'password': t.password,'classes': t.assignedClasses,'subjects': t.assignedSubjects,'isClassTeacher': t.isClassTeacher}).timeout(const Duration(seconds: 3));
    }
  } catch(e){}
}

Future<void> loadTeachersOffline() async {
  final p = await SharedPreferences.getInstance();
  final list = p.getStringList('schoolTeachers');
  if (list != null && list.isNotEmpty) { schoolTeachers = list.map((e){ final m=jsonDecode(e); return Teacher(name:m['name'],username:m['user'],password:m['pass'],assignedClasses:List<String>.from(m['classes']),assignedSubjects:List<String>.from(m['subjects']),isClassTeacher:m['isClassTeacher']??false); }).toList(); }
  try {
    final snap = await FirebaseFirestore.instance.collection('school_teachers').get().timeout(const Duration(seconds: 4));
    if (snap.docs.isNotEmpty) { schoolTeachers = snap.docs.map((d){ final m=d.data(); return Teacher(name:m['name'],username:m['username'],password:m['password'],assignedClasses:List<String>.from(m['classes']??[]),assignedSubjects:List<String>.from(m['subjects']??[]),isClassTeacher:m['isClassTeacher']??false); }).toList(); }
  } catch(e){}
}

List<Student> schoolStudents = [
  Student(name:'Amina Bello', admissionNo:'FSTC/JAL/025', studentClass:'SS1A', gender:'Female', parentPhone:'08030000000'),
  Student(name:'Musa Ibrahim', admissionNo:'FSTC/JAL/026', studentClass:'SS1A', gender:'Male', parentPhone:'08031111111'),
];

Map resultScores = {};
Map attendanceMap = {};
List pendingSyncAttendance = [];

String todayKey(){ final n=DateTime.now(); return "${n.year}-${n.month.toString().padLeft(2,'0')}-${n.day.toString().padLeft(2,'0')}"; }
String todayDisplay(){ final n=DateTime.now(); return "${n.day.toString().padLeft(2,'0')}/${n.month.toString().padLeft(2,'0')}/${n.year}"; }
String gradeFor(int t){ if(t>=70) return 'A'; if(t>=60) return 'B'; if(t>=50) return 'C'; if(t>=40) return 'D'; return 'F'; }
String remarkFor(int t){ if(t>=70) return 'Excellent'; if(t>=60) return 'Very Good'; if(t>=50) return 'Good'; if(t>=40) return 'Fair'; return 'Needs Improvement'; }
String teacherForSubject(String subj){ try{ return schoolTeachers.firstWhere((e)=>e.assignedSubjects.contains(subj)).name; }catch(e){ return "No Teacher Assigned"; } }
String positionSuffix(int pos){ if(pos==1) return "1st"; if(pos==2) return "2nd"; if(pos==3) return "3rd"; return "${pos}th"; }
String expiryForStudent(Student s){ return idCardValidTill; }

int totalForStudent(String adm){
  final m=resultScores[adm]??{};
  if(m.isEmpty) return 0;
  int t=0;
  m.forEach((k,v){
    final list = v as List;
    t+= (list[0] as num).toInt() + (list[1] as num).toInt();
  });
  return t;
}

double avgForStudent(String adm){ final m=resultScores[adm]??{}; if(m.isEmpty) return 0; return totalForStudent(adm)/m.length; }

int positionForStudent(Student s){
  final classmates=schoolStudents.where((e)=>e.studentClass==s.studentClass).toList();
  var ranked = [];
  for(var c in classmates){ ranked.add({'student':c,'total':totalForStudent(c.admissionNo)}); }
  ranked.sort((a,b)=>(b['total'] as int).compareTo(a['total'] as int));
  return ranked.indexWhere((e)=>(e['student'] as Student).admissionNo==s.admissionNo)+1;
}

int totalInClass(String cls)=>schoolStudents.where((s)=>s.studentClass==cls).length;
String formatPhoneForWhatsApp(String raw){ String p=raw.replaceAll(RegExp(r'[^0-9]'),''); if(p.startsWith('0')) p='234'+p.substring(1); if(p.startsWith('+234')) p=p.substring(1); return p; }

String whatsappMessageForStudent(Student s){
  final scores = resultScores[s.admissionNo] ?? {};
  final hasScores = scores.isNotEmpty;
  final total = hasScores ? totalForStudent(s.admissionNo).toString() : '-';
  final avg = hasScores ? avgForStudent(s.admissionNo).toStringAsFixed(1) : '-';
  final pos = hasScores ? "${positionSuffix(positionForStudent(s))} out of ${totalInClass(s.studentClass)}" : '-';
  return "Hello, this is FSTC Jalingo.\n\nReport Sheet for ${s.name} (${s.studentClass})\n$currentTerm - $currentSession\n\nTotal: $total | Average: $avg | Position: $pos\n\nClass Teacher Comment: ${s.classTeacherComment}\nPrincipal Comment: ${s.principalComment}\n\nPlease sign and return. Thank you.\nFSTC Jalingo";
}

Future<void> openWhatsAppForStudent(Student s, BuildContext context) async {
  if(s.parentPhone.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text("No parent phone provided")));
    return;
  }
  final phone = formatPhoneForWhatsApp(s.parentPhone);
  final msg = whatsappMessageForStudent(s);
  final url = Uri.parse("https://wa.me/$phone?text=${Uri.encodeComponent(msg)}");
  try {
    if(await canLaunchUrl(url)){
      await launchUrl(url, mode: LaunchMode.externalApplication);
      return;
    }
  } catch(e){}
  await shareReportToParentWhatsApp(s);
}

pw.Page buildReportSheetPage(Student s, [pw.MemoryImage? logo]){
  final scores=resultScores[s.admissionNo]??{};
  final total=totalForStudent(s.admissionNo);
  final hasScores = scores.isNotEmpty;
  final avg=hasScores ? avgForStudent(s.admissionNo) : 0.0;
  final pos=hasScores ? positionForStudent(s) : 0;
  final totalStudents=totalInClass(s.studentClass);
  final qrData = "${s.admissionNo}|${s.name}|${s.studentClass}|$currentTerm|$currentSession|Total:$total|Avg:${hasScores ? avg.toStringAsFixed(1) : '-'}";
  return pw.Page(pageFormat:PdfPageFormat.a4, margin:const pw.EdgeInsets.all(20), build:(context){
    return pw.Column(crossAxisAlignment:pw.CrossAxisAlignment.start, children:[
      pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: [
                pdfLogoWidget(logo, 55),
                pw.SizedBox(height: 6),
                pw.Text(schoolNameCaps, style:pw.TextStyle(fontSize:15,fontWeight:pw.FontWeight.bold,color:PdfColors.green900), textAlign: pw.TextAlign.center),
                pw.Text(schoolAddress, style: const pw.TextStyle(fontSize:10,color:PdfColors.grey700)),
              ],
            ),
          ),
          pw.SizedBox(width: 10),
          pw.Column(
            children: [
              pw.BarcodeWidget(barcode: pw.Barcode.qrCode(), data: qrData, width: 68, height: 68),
              pw.SizedBox(height: 2),
              pw.Text("SCAN TO VERIFY", style: pw.TextStyle(fontSize: 6, fontWeight: pw.FontWeight.bold, color: PdfColors.green900)),
              pw.Text(s.admissionNo, style: const pw.TextStyle(fontSize: 6, color: PdfColors.grey700)),
            ],
          ),
        ],
      ),
      pw.Divider(thickness:2,color:PdfColors.green900),
      pw.Center(child:pw.Text("$currentTerm REPORT SHEET - $currentSession", style:pw.TextStyle(fontSize:13,fontWeight:pw.FontWeight.bold))),
      pw.SizedBox(height:10),
      pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text("Name: ${s.name}"), pw.Text("Admission No: ${s.admissionNo}"), pw.Text("Class: ${s.studentClass}"),
          ]),
          pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text("Gender: ${s.gender}"), pw.Text("No. in Class: $totalStudents"),
          ]),
        ],
      ),
      pw.SizedBox(height:8),
      pw.Row(
        children: [
          pw.Expanded(child: pw.Container(padding: const pw.EdgeInsets.all(6), decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.green900)), child: pw.Text("Total: ${hasScores ? total.toString() : '-'}", style: pw.TextStyle(fontWeight: pw.FontWeight.bold)))),
          pw.SizedBox(width: 6),
          pw.Expanded(child: pw.Container(padding: const pw.EdgeInsets.all(6), decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.green900)), child: pw.Text("Average: ${hasScores ? avg.toStringAsFixed(1) : '-'}", style: pw.TextStyle(fontWeight: pw.FontWeight.bold)))),
          pw.SizedBox(width: 6),
          pw.Expanded(child: pw.Container(padding: const pw.EdgeInsets.all(6), decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.green900)), child: pw.Text("Position: ${hasScores ? '${positionSuffix(pos)} / $totalStudents' : '-'}", style: pw.TextStyle(fontWeight: pw.FontWeight.bold)))),
        ],
      ),
      pw.SizedBox(height:8),
      pw.Table(border:pw.TableBorder.all(color:PdfColors.grey400), children:[
        pw.TableRow(children:[pw.Text("Subject"),pw.Text("CA"),pw.Text("Exam"),pw.Text("Total"),pw.Text("Grade"),pw.Text("Remark")]),
        for(var subj in schoolSubjects) pw.TableRow(children:[
          pw.Text(subj),
          pw.Text(scores.containsKey(subj) ? "${(scores[subj] as List)[0]}" : "No Score"),
          pw.Text(scores.containsKey(subj) ? "${(scores[subj] as List)[1]}" : "No Score"),
          pw.Text(scores.containsKey(subj) ? "${(scores[subj] as List)[0] + (scores[subj] as List)[1]}" : "-"),
          pw.Text(scores.containsKey(subj) ? gradeFor((scores[subj] as List)[0] + (scores[subj] as List)[1]) : "-"),
          pw.Text(scores.containsKey(subj) ? remarkFor((scores[subj] as List)[0] + (scores[subj] as List)[1]) : "-"),
        ]),
      ]),
      pw.SizedBox(height:12),
      pw.Text("Class Teacher's Comment:", style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11)), pw.SizedBox(height: 2),
      pw.Text(s.classTeacherComment.isEmpty ? "________________________________________________________________________" : s.classTeacherComment, style: const pw.TextStyle(fontSize: 11)),
      pw.SizedBox(height: 8),
      pw.Text("Principal's Comment:", style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11)), pw.SizedBox(height: 2),
      pw.Text(s.principalComment.isEmpty ? "________________________________________________________________________" : s.principalComment, style: const pw.TextStyle(fontSize: 11)),
      pw.SizedBox(height: 8),
      pw.Text("Next Term Begins: __________________    Fees Paid: __________________"), pw.SizedBox(height:14),
      pw.Row(mainAxisAlignment:pw.MainAxisAlignment.spaceBetween, children:[pw.Text("Class Teacher Sign: __________"), pw.Text("Principal Sign: __________")]),
      pw.SizedBox(height: 12),
      pw.Divider(color: PdfColors.grey300),
      pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text("FSTC JALINGO - Verify by scanning QR Code", style: const pw.TextStyle(fontSize: 7, color: PdfColors.grey700)),
          pw.Text("Emergency: $schoolEmergencyNumber", style: const pw.TextStyle(fontSize: 7, color: PdfColors.grey700)),
        ],
      ),
    ]);
  });
}

Future<File> makeReportPdfFile(Student s) async {
  final logo = await loadLogoForPdf();
  final pdf=pw.Document(); pdf.addPage(buildReportSheetPage(s, logo)); final bytes=await pdf.save(); final dir=await getTemporaryDirectory(); final f=File('${dir.path}/Report_${s.name.replaceAll(' ','_')}_${s.studentClass}.pdf'); await f.writeAsBytes(bytes); return f;
}
Future<void> shareReportToParentWhatsApp(Student s) async {
  final file=await makeReportPdfFile(s); await Share.shareXFiles([XFile(file.path)], text:whatsappMessageForStudent(s), subject:"Report Sheet - ${s.name}");
}

Widget scoreText(List? existing){
  if(existing==null) return const Text("-", style:TextStyle(fontWeight:FontWeight.bold,color:Color(0xFFB42318),fontSize:12));
  final total= (existing[0] as num).toInt() + (existing[1] as num).toInt();
  return Text("$total - ${gradeFor(total)}", style:const TextStyle(fontWeight:FontWeight.bold));
}

Future<void> printOneStudentReport(Student s) async { final logo=await loadLogoForPdf(); final pdf=pw.Document(); pdf.addPage(buildReportSheetPage(s, logo)); await Printing.layoutPdf(onLayout:(format) async=>pdf.save()); }
Future<void> printAllStudentsInClass(String cls) async {
  final logo=await loadLogoForPdf();
  final pdf=pw.Document(); final students=schoolStudents.where((s)=>s.studentClass==cls).toList(); students.sort((a,b)=>totalForStudent(b.admissionNo).compareTo(totalForStudent(a.admissionNo))); for(var s in students){ pdf.addPage(buildReportSheetPage(s, logo)); } await Printing.layoutPdf(onLayout:(format) async=>pdf.save());
}
Future<void> shareOneStudentPdf(Student s) async { final file=await makeReportPdfFile(s); await Share.shareXFiles([XFile(file.path)], text:whatsappMessageForStudent(s)); }

pw.Widget buildIdCardFront(Student s, [pw.MemoryImage? logo, pw.MemoryImage? photo]){
  if(schoolIdCardStyle == IdCardStyle.horizontal){
    return pw.Container(
      width: 243,
      height: 153,
      padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.green900, width: 1.5), borderRadius: pw.BorderRadius.circular(6), color: PdfColors.white),
      child: pw.Column(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children:[
          pw.Row(children:[ pdfLogoWidget(logo, 24), pw.SizedBox(width: 6), pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children:[ pw.Text("FSTC JALINGO", style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: PdfColors.green900)), pw.Text("STUDENT IDENTITY CARD", style: const pw.TextStyle(fontSize: 6, color: PdfColors.grey700)), ]))]),
          pw.Divider(color: PdfColors.green900, thickness: 1, height: 4),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children:[
              pdfStudentPhotoWidget(photo, s.name, 50),
              pw.SizedBox(width: 12),
              pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children:[
                pw.Text(s.name, style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
                pw.SizedBox(height: 3),
                pw.Text(s.admissionNo, style: const pw.TextStyle(fontSize: 8)),
                pw.SizedBox(height: 3),
                pw.Text("Class: ${s.studentClass}", style: const pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold)),
                pw.SizedBox(height: 3),
                pw.Text(s.gender, style: const pw.TextStyle(fontSize: 8)),
                pw.SizedBox(height: 3),
                pw.Text("Valid Till: ${expiryForStudent(s)}", style: const pw.TextStyle(fontSize: 7.5, fontWeight: pw.FontWeight.bold, color: PdfColors.grey800)),
              ])),
            ],
          ),
          pw.Divider(color: PdfColors.grey300, thickness: 0.5, height: 4),
          pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children:[ pw.Text("Principal Sign: _____________", style: const pw.TextStyle(fontSize: 6.5)), pw.Text("FSTC", style: const pw.TextStyle(fontSize: 6.5, fontWeight: pw.FontWeight.bold)) ]),
        ],
      ),
    );
  }
  return pw.Container(
    width: 153,
    height: 243,
    padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 10),
    decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.green900, width: 1.5), borderRadius: pw.BorderRadius.circular(6), color: PdfColors.white),
    child: pw.Column(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children:[
        pw.Row(children:[ pdfLogoWidget(logo, 22), pw.SizedBox(width: 5), pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children:[ pw.Text("FSTC JALINGO", style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: PdfColors.green900)), pw.Text("STUDENT IDENTITY CARD", style: const pw.TextStyle(fontSize: 5, color: PdfColors.grey700)), ]))]),
        pw.Divider(color: PdfColors.green900, thickness: 1, height: 4),
        pw.Center(child: pdfStudentPhotoWidget(photo, s.name, 56)),
        pw.Column(
          children: [
            pw.Text(s.name, style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold), textAlign: pw.TextAlign.center),
            pw.SizedBox(height: 3),
            pw.Text(s.admissionNo, style: const pw.TextStyle(fontSize: 8)),
            pw.SizedBox(height: 3),
            pw.Text("Class: ${s.studentClass}", style: const pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 3),
            pw.Text(s.gender, style: const pw.TextStyle(fontSize: 8)),
            pw.SizedBox(height: 3),
            pw.Text("Valid Till: ${expiryForStudent(s)}", style: const pw.TextStyle(fontSize: 7.5, fontWeight: pw.FontWeight.bold, color: PdfColors.grey800)),
          ],
        ),
        pw.Divider(color: PdfColors.grey300, thickness: 0.5, height: 4),
        pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children:[ pw.Text("Sign: _________", style: const pw.TextStyle(fontSize: 6.5)), pw.Container() ]),
      ],
    ),
  );
}

pw.Widget buildIdCardBack(Student s, [pw.MemoryImage? logo]){
  if(schoolIdCardStyle == IdCardStyle.horizontal){
    return pw.Container(
      width: 243,
      height: 153,
      padding: const pw.EdgeInsets.all(10),
      decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.green900, width: 1.5), borderRadius: pw.BorderRadius.circular(6), color: PdfColors.white),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children:[
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              mainAxisAlignment: pw.MainAxisAlignment.center,
              children:[
                pw.Text("SCAN FOR ATTENDANCE", style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: PdfColors.green900)),
                pw.SizedBox(height: 4),
                pw.Text("1. Wear ID at all times.", style: const pw.TextStyle(fontSize: 6.5)),
                pw.SizedBox(height: 2),
                pw.Text("2. If lost, report to Admin.", style: const pw.TextStyle(fontSize: 6.5)),
                pw.SizedBox(height: 2),
                pw.Text("3. Card is not transferable.", style: const pw.TextStyle(fontSize: 6.5)),
                pw.SizedBox(height: 6),
                pw.Text("Emergency: $schoolEmergencyNumber", style: const pw.TextStyle(fontSize: 7, fontWeight: pw.FontWeight.bold, color: PdfColors.grey900)),
                pw.SizedBox(height: 2),
                pw.Text("FSTC Jalingo", style: const pw.TextStyle(fontSize: 6.5, fontWeight: pw.FontWeight.bold)),
              ],
            ),
          ),
          pw.SizedBox(width: 8),
          pw.BarcodeWidget(barcode: pw.Barcode.qrCode(), data: s.admissionNo, width: 72, height: 72),
        ],
      ),
    );
  }
  return pw.Container(
    width: 153,
    height: 243,
    padding: const pw.EdgeInsets.all(10),
    decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.green900, width: 1.5), borderRadius: pw.BorderRadius.circular(6), color: PdfColors.white),
    child: pw.Column(
      mainAxisAlignment: pw.MainAxisAlignment.center,
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children:[
        pw.Text("SCAN FOR ATTENDANCE", style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: PdfColors.green900)),
        pw.SizedBox(height: 8),
        pw.BarcodeWidget(barcode: pw.Barcode.qrCode(), data: s.admissionNo, width: 75, height: 75),
        pw.SizedBox(height: 10),
        pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text("1. Wear ID at all times.", style: const pw.TextStyle(fontSize: 6)),
            pw.SizedBox(height: 2),
            pw.Text("2. If lost, report to Admin.", style: const pw.TextStyle(fontSize: 6)),
            pw.SizedBox(height: 2),
            pw.Text("3. Card is not transferable.", style: const pw.TextStyle(fontSize: 6)),
          ],
        ),
        pw.SizedBox(height: 10),
        pw.Text("Emergency: $schoolEmergencyNumber", style: const pw.TextStyle(fontSize: 6.5, fontWeight: pw.FontWeight.bold, color: PdfColors.grey900), textAlign: pw.TextAlign.center),
        pw.SizedBox(height: 2),
        pw.Text("FSTC Jalingo", style: const pw.TextStyle(fontSize: 6, fontWeight: pw.FontWeight.bold)),
      ],
    ),
  );
}

pw.Page buildIdCardPdfPage(Student s, [pw.MemoryImage? logo, pw.MemoryImage? photo]){
  final format = schoolIdCardStyle == IdCardStyle.horizontal
      ? const PdfPageFormat(85.6 * PdfPageFormat.mm, 53.98 * PdfPageFormat.mm)
      : const PdfPageFormat(53.98 * PdfPageFormat.mm, 85.6 * PdfPageFormat.mm);
  return pw.Page(
    pageFormat: format,
    margin: pw.EdgeInsets.zero,
    build: (ctx) => buildIdCardFront(s, logo, photo)
  );
}

pw.Page buildIdCardBackPdfPage(Student s, [pw.MemoryImage? logo]){
  final format = schoolIdCardStyle == IdCardStyle.horizontal
      ? const PdfPageFormat(85.6 * PdfPageFormat.mm, 53.98 * PdfPageFormat.mm)
      : const PdfPageFormat(53.98 * PdfPageFormat.mm, 85.6 * PdfPageFormat.mm);
  return pw.Page(
    pageFormat: format,
    margin: pw.EdgeInsets.zero,
    build: (ctx) => buildIdCardBack(s, logo)
  );
}

Future<void> printOneIdCard(Student s) async {
  final logo=await loadLogoForPdf();
  final photo = await loadStudentPhotoForPdf(s.photoPath);
  final pdf = pw.Document();
  pdf.addPage(buildIdCardPdfPage(s, logo, photo));
  pdf.addPage(buildIdCardBackPdfPage(s, logo));
  final format = schoolIdCardStyle == IdCardStyle.horizontal
      ? const PdfPageFormat(85.6 * PdfPageFormat.mm, 53.98 * PdfPageFormat.mm)
      : const PdfPageFormat(53.98 * PdfPageFormat.mm, 85.6 * PdfPageFormat.mm);
  await Printing.layoutPdf(
    onLayout: (f) async => pdf.save(),
    name: "ID_${s.name}",
    format: format,
    dynamicLayout: false,
  );
}

Future<void> shareOneIdCardPdf(Student s) async {
  final logo=await loadLogoForPdf();
  final photo = await loadStudentPhotoForPdf(s.photoPath);
  final pdf = pw.Document();
  pdf.addPage(buildIdCardPdfPage(s, logo, photo));
  pdf.addPage(buildIdCardBackPdfPage(s, logo));
  final bytes = await pdf.save();
  final dir = await getTemporaryDirectory();
  final f = File('${dir.path}/ID_${s.name.replaceAll(' ','_')}.pdf');
  await f.writeAsBytes(bytes);
  await Share.shareXFiles([XFile(f.path)], text: "ID Card - ${s.name} - ${s.admissionNo}");
}

Future<void> printAllIdCardsInClass(String cls) async {
  final logo=await loadLogoForPdf();
  final pdf = pw.Document(); final students = schoolStudents.where((s)=> cls=='All' ? true : s.studentClass==cls).toList();
  for(var st in students){ final photo = await loadStudentPhotoForPdf(st.photoPath); pdf.addPage(buildIdCardPdfPage(st, logo, photo)); pdf.addPage(buildIdCardBackPdfPage(st, logo)); }
  final format = schoolIdCardStyle == IdCardStyle.horizontal
      ? const PdfPageFormat(85.6 * PdfPageFormat.mm, 53.98 * PdfPageFormat.mm)
      : const PdfPageFormat(53.98 * PdfPageFormat.mm, 85.6 * PdfPageFormat.mm);
  await Printing.layoutPdf(
    onLayout: (f) async => pdf.save(),
    name: "ID_Cards_$cls",
    format: format,
    dynamicLayout: false,
  );
}

Future<void> shareAllIdCardsPdf(String cls) async {
  final logo=await loadLogoForPdf();
  final pdf = pw.Document(); final students = schoolStudents.where((s)=> cls=='All' ? true : s.studentClass==cls).toList();
  for(var st in students){ final photo = await loadStudentPhotoForPdf(st.photoPath); pdf.addPage(buildIdCardPdfPage(st, logo, photo)); pdf.addPage(buildIdCardBackPdfPage(st, logo)); }
  final bytes = await pdf.save(); final dir = await getTemporaryDirectory(); final f = File('${dir.path}/ID_Cards_$cls.pdf'); await f.writeAsBytes(bytes); await Share.shareXFiles([XFile(f.path)], text: "ID Cards - $cls");
}

Future<File> exportResultsToExcel(String cls) async {
  var excel=Excel.createExcel(); Sheet sheet=excel['Results $cls'];
  sheet.appendRow([TextCellValue('Name'),TextCellValue('Admission'),TextCellValue('Class'),TextCellValue('Total'),TextCellValue('Average'),TextCellValue('Position')]);
  final students=schoolStudents.where((s)=>s.studentClass==cls).toList();
  for(var s in students){
    final scores = resultScores[s.admissionNo] ?? {};
    final hasScores = scores.isNotEmpty;
    sheet.appendRow([
      TextCellValue(s.name),
      TextCellValue(s.admissionNo),
      TextCellValue(s.studentClass),
      hasScores ? IntCellValue(totalForStudent(s.admissionNo)) : TextCellValue('-'),
      hasScores ? DoubleCellValue(avgForStudent(s.admissionNo)) : TextCellValue('-'),
      hasScores ? TextCellValue(positionSuffix(positionForStudent(s))) : TextCellValue('-')
    ]);
  }
  final dir=await getTemporaryDirectory(); final f=File('${dir.path}/Results_$cls.xlsx'); await f.writeAsBytes(excel.encode()!); return f;
}

Future<File> exportAttendanceToExcel(String dateKey, String cls) async {
  var excel=Excel.createExcel(); Sheet sheet=excel['Attendance'];
  sheet.appendRow([TextCellValue('Date'),TextCellValue('Class'),TextCellValue('Name'),TextCellValue('Admission'),TextCellValue('Status')]);
  final key="${dateKey}_$cls"; final present=attendanceMap[key]??[];
  final students=schoolStudents.where((s)=>s.studentClass==cls).toList();
  for(var s in students){ sheet.appendRow([TextCellValue(dateKey),TextCellValue(cls),TextCellValue(s.name),TextCellValue(s.admissionNo),TextCellValue(present.contains(s.admissionNo)?'Present':'Absent')]); }
  final dir=await getTemporaryDirectory(); final f=File('${dir.path}/Attendance_${cls}_$dateKey.xlsx'); await f.writeAsBytes(excel.encode()!); return f;
}

Future<void> saveSchoolDataOffline() async {
  final p=await SharedPreferences.getInstance();
  await p.setStringList('schoolClasses', schoolClasses);
  await p.setStringList('schoolSubjects', schoolSubjects);
  await p.setString('schoolTerm', currentTerm);
  await p.setString('schoolSession', currentSession);
  await p.setString('idCardValidTill', idCardValidTill);
  await p.setString('schoolEmergencyNumber', schoolEmergencyNumber);
  await p.setString('idCardStyle', schoolIdCardStyle==IdCardStyle.vertical?'vertical':'horizontal');
  await p.setStringList('schoolStudents', schoolStudents.map((s)=>jsonEncode({'name':s.name,'adm':s.admissionNo,'cls':s.studentClass,'gender':s.gender,'phone':s.parentPhone,'note':s.teacherNote,'remark':s.teacherRemark,'photo':s.photoPath,'ctComment':s.classTeacherComment,'prComment':s.principalComment})).toList());
  await p.setString('resultScores', jsonEncode(resultScores));
  try {
    await FirebaseFirestore.instance.collection('school_config').doc('classes_and_subjects').set({
      'classes': schoolClasses,
      'subjects': schoolSubjects,
    }).timeout(const Duration(seconds: 4));
    for (var s in schoolStudents) {
      await FirebaseFirestore.instance.collection('school_students').doc(s.admissionNo.replaceAll('/', '_')).set({
        'name': s.name, 'admissionNo': s.admissionNo, 'studentClass': s.studentClass,
        'gender': s.gender, 'parentPhone': s.parentPhone, 'photoPath': s.photoPath,
        'classTeacherComment': s.classTeacherComment, 'principalComment': s.principalComment
      }).timeout(const Duration(seconds: 3));
    }
    await FirebaseFirestore.instance.collection('school_results').doc('term_scores').set(Map<String, dynamic>.from(resultScores)).timeout(const Duration(seconds: 4));
  } catch(e){}
}

Future<void> loadSchoolDataOffline() async {
  final p=await SharedPreferences.getInstance();
  final c=p.getStringList('schoolClasses'); if(c!=null&&c.isNotEmpty) schoolClasses=c;
  final s=p.getStringList('schoolSubjects'); if(s!=null&&s.isNotEmpty) schoolSubjects=s;
  currentTerm=p.getString('schoolTerm')??currentTerm; currentSession=p.getString('schoolSession')??currentSession;
  idCardValidTill=p.getString('idCardValidTill')??'June 2028';
  schoolEmergencyNumber=p.getString('schoolEmergencyNumber')??'0800 000 0000';
  String? styleStr = p.getString('idCardStyle');
  if(styleStr == 'horizontal') {
    schoolIdCardStyle = IdCardStyle.horizontal;
  } else {
    schoolIdCardStyle = IdCardStyle.vertical;
  }
  final stu=p.getStringList('schoolStudents');
  if(stu!=null&&stu.isNotEmpty){ schoolStudents=stu.map((e){ final m=jsonDecode(e); return Student(name:m['name'],admissionNo:m['adm'],studentClass:m['cls'],gender:m['gender']??'Male',parentPhone:m['phone']??'',teacherNote:m['note']??'',teacherRemark:m['remark']??'',photoPath:m['photo'],classTeacherComment:m['ctComment']??'',principalComment:m['prComment']??''); }).toList(); }
  final res=p.getString('resultScores'); if(res!=null&&res.isNotEmpty){ try{ final d=jsonDecode(res) as Map<String,dynamic>; resultScores=d.map((k,v){ final inner=(v as Map<String,dynamic>).map((sk,sv)=>MapEntry(sk,(sv as List).map((e)=>(e as num).toInt()).toList())); return MapEntry(k,inner); }); }catch(e){} }
  try {
    final configSnap = await FirebaseFirestore.instance.collection('school_config').doc('classes_and_subjects').get().timeout(const Duration(seconds: 4));
    if (configSnap.exists && configSnap.data() != null) {
      final data = configSnap.data()!;
      if (data['classes'] != null) {
        schoolClasses = List<String>.from(data['classes']);
      }
      if (data['subjects'] != null) {
        schoolSubjects = List<String>.from(data['subjects']);
      }
    }
    final snapStu = await FirebaseFirestore.instance.collection('school_students').get().timeout(const Duration(seconds: 4));
    if (snapStu.docs.isNotEmpty) {
      final cloudStudents = snapStu.docs.map((d){
        final m = d.data();
        return Student(name: m['name'] ?? '', admissionNo: m['admissionNo'] ?? '', studentClass: m['studentClass'] ?? '', gender: m['gender'] ?? 'Male', parentPhone: m['parentPhone'] ?? '', photoPath: m['photoPath'], classTeacherComment: m['classTeacherComment'] ?? '', principalComment: m['principalComment'] ?? '');
      }).toList();
      for(var cs in cloudStudents) {
        if(!schoolStudents.any((loc) => loc.admissionNo == cs.admissionNo)) {
          schoolStudents.add(cs);
        }
      }
    }
    final snapRes = await FirebaseFirestore.instance.collection('school_results').doc('term_scores').get().timeout(const Duration(seconds: 4));
    if (snapRes.exists && snapRes.data() != null) {
      final d = snapRes.data() as Map<String, dynamic>;
      resultScores = d.map((k,v){ final inner=(v as Map<String,dynamic>).map((sk,sv)=>MapEntry(sk,(sv as List).map((e)=>(e as num).toInt()).toList())); return MapEntry(k,inner); });
    }
  } catch(e){}
}

Future<void> saveAttendanceOffline() async { final p=await SharedPreferences.getInstance(); await p.setString('attendanceMap', jsonEncode(attendanceMap)); await p.setStringList('pendingSync', pendingSyncAttendance.map((e)=>jsonEncode(e)).toList()); }

Future<void> loadAttendanceOffline() async {
  final p=await SharedPreferences.getInstance(); final a=p.getString('attendanceMap'); if(a!=null&&a.isNotEmpty){ try{ final d=jsonDecode(a) as Map<String,dynamic>; attendanceMap=d.map((k,v)=>MapEntry(k,(v as List).map((e)=>e.toString()).toList())); }catch(e){} }
  final pen=p.getStringList('pendingSync'); if(pen!=null){ pendingSyncAttendance=pen.map((e)=>Map<String,dynamic>.from(jsonDecode(e))).toList(); }
}

Future<int> syncAttendanceToFirebase() async {
  if(pendingSyncAttendance.isEmpty) return 0; int synced=0;
  try{
    for(var item in List.from(pendingSyncAttendance)){
      final docId="${item['date']}_${item['class']}_${item['adm']}".replaceAll('/','-');
      await FirebaseFirestore.instance.collection('school_attendance').doc(docId).set({...item,'timestamp':FieldValue.serverTimestamp()}).timeout(const Duration(seconds: 3));
      pendingSyncAttendance.remove(item);
      synced++;
    }
    await saveAttendanceOffline();
  }catch(e){}
  return synced;
}

class SchoolApp extends StatelessWidget { const SchoolApp({super.key}); @override Widget build(BuildContext context){ return MaterialApp(title:'FSTC Jalingo', debugShowCheckedModeBanner:false, theme:ThemeData(primarySwatch:Colors.green, useMaterial3:false), home:const LoginScreen()); } }
