// ==========================================
// COMPLETE FINAL UPDATED CODE - FSTC JALINGO PORTAL WITH OPENROUTER AI MODULE
// ==========================================
import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:share_plus/share_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:excel/excel.dart' hide Border, TextSpan;
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:image_picker/image_picker.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:http/http.dart' as http;

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();
  await Hive.initFlutter();
  await Hive.openBox('offline_lesson_plans');
  await loadSchoolDataOffline();
  await loadAttendanceOffline();
  await loadTeachersOffline();
  try {
    await syncAttendanceToFirebase();
  } catch (e) {}
  runApp(const SchoolApp());
}

const String appLogo = 'assets/icon/fstc_logo.jpeg';
enum IdCardStyle { vertical, horizontal }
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
String openRouterApiKeyConfig = 'YOUR_OPENROUTER_API_KEY';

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

String getDisplayInitial(String fullName){
  String n = fullName.trim();
  if(n.startsWith('Mr. ')) n = n.substring(4);
  if(n.startsWith('Mrs. ')) n = n.substring(5);
  if(n.startsWith('Miss ')) n = n.substring(6);
  if(n.isEmpty) return "S";
  return n[0].toUpperCase();
}

List<String> allowedClassesForCurrentUser() {
  if (isAdminLoggedIn || isPrincipalLoggedIn || isVpLoggedIn) return schoolClasses;
  if (currentTeacher != null) return currentTeacher!.assignedClasses;
  return schoolClasses;
}
List<String> allowedSubjectsForCurrentUser() {
  if (isAdminLoggedIn || isPrincipalLoggedIn || isVpLoggedIn) return schoolSubjects;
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
bool isVpLoggedIn = false;
bool get isAdminViewOnlyForComments => isAdminLoggedIn && !isPrincipalLoggedIn;

Future<void> cacheAdminOffline(String username, String password, String name, String? docId) async {
  final p = await SharedPreferences.getInstance();
  final raw = p.getString('offline_admins_map') ?? '{}';
  final Map<String, dynamic> admins = jsonDecode(raw);
  admins[username.trim().toUpperCase()] = {
    'password': password.trim(),
    'name': name.trim(),
    'docId': docId,
  };
  await p.setString('offline_admins_map', jsonEncode(admins));
}

Future<bool> checkAdminLogin(String username, String password) async {
  final u = username.trim().toUpperCase();
  final p = password.trim();

  try {
    final snap = await FirebaseFirestore.instance.collection('school_admins').where('username', isEqualTo: u).get();
    if (snap.docs.isNotEmpty) {
      final data = snap.docs.first.data();
      if (data['password'] == p) {
        currentAdminName = data['name'] ?? u;
        currentAdminUsername = u;
        currentAdminDocId = snap.docs.first.id;
        await cacheAdminOffline(u, p, currentAdminName!, currentAdminDocId);
        return true;
      } else {
        return false;
      }
    }
  } catch (e) {}

  final prefs = await SharedPreferences.getInstance();
  final raw = prefs.getString('offline_admins_map');
  if (raw != null) {
    final Map<String, dynamic> admins = jsonDecode(raw);
    if (admins.containsKey(u)) {
      if (admins[u]['password'] == p) {
        currentAdminName = admins[u]['name'] ?? u;
        currentAdminUsername = u;
        currentAdminDocId = admins[u]['docId'];
        return true;
      } else {
        return false;
      }
    }
  }

  if (u == defaultAdminUser && p == defaultAdminPass) {
    currentAdminName = 'College Admin (Offline)';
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
      await FirebaseFirestore.instance.collection('school_admins').doc(currentAdminDocId).update({'password': cleanNew});
    } else {
      final snap = await FirebaseFirestore.instance.collection('school_admins').where('username', isEqualTo: u).get();
      if (snap.docs.isNotEmpty) {
        await FirebaseFirestore.instance.collection('school_admins').doc(snap.docs.first.id).update({'password': cleanNew});
        currentAdminDocId = snap.docs.first.id;
      } else {
        final doc = await FirebaseFirestore.instance.collection('school_admins').add({
          'username': u,
          'password': cleanNew,
          'name': currentAdminName ?? u,
          'createdAt': FieldValue.serverTimestamp(),
        });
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
  final n = name.trim();
  String? docId;
  try {
    final doc = await FirebaseFirestore.instance.collection('school_admins').add({
      'username': u,
      'password': p,
      'name': n,
      'createdAt': FieldValue.serverTimestamp(),
    });
    docId = doc.id;
  } catch (e) {}
  await cacheAdminOffline(u, p, n, docId);
}

class Teacher {
  String name; String username; String password;
  List<String> assignedClasses; List<String> assignedSubjects;
  bool isClassTeacher;
  Teacher({required this.name, required this.username, required this.password, required this.assignedClasses, required this.assignedSubjects, this.isClassTeacher=false});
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
      await FirebaseFirestore.instance.collection('school_teachers').doc(t.username).set({'name': t.name,'username': t.username,'password': t.password,'classes': t.assignedClasses,'subjects': t.assignedSubjects,'isClassTeacher': t.isClassTeacher});
    }
  } catch(e){}
}

Future<void> loadTeachersOffline() async {
  final p = await SharedPreferences.getInstance();
  final list = p.getStringList('schoolTeachers');
  if (list != null && list.isNotEmpty) { schoolTeachers = list.map((e){ final m=jsonDecode(e); return Teacher(name:m['name'],username:m['user'],password:m['pass'],assignedClasses:List<String>.from(m['classes']),assignedSubjects:List<String>.from(m['subjects']),isClassTeacher:m['isClassTeacher']??false); }).toList(); }
  try {
    final snap = await FirebaseFirestore.instance.collection('school_teachers').get();
    if (snap.docs.isNotEmpty) { schoolTeachers = snap.docs.map((d){ final m=d.data(); return Teacher(name:m['name'],username:m['username'],password:m['password'],assignedClasses:List<String>.from(m['classes']??[]),assignedSubjects:List<String>.from(m['subjects']??[]),isClassTeacher:m['isClassTeacher']??false); }).toList(); }
  } catch(e){}
}

class Student {
  String name; String admissionNo; String studentClass; String gender; String parentPhone; String teacherNote; String teacherRemark; String? photoPath;
  String classTeacherComment; String principalComment;
  Student({required this.name, required this.admissionNo, required this.studentClass, this.gender='Male', this.parentPhone='', this.teacherNote='', this.teacherRemark='', this.photoPath, this.classTeacherComment='', this.principalComment=''});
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

  return pw.Page(pageFormat:PdfPageFormat.a4, margin:const pw.EdgeInsets.all(20), build:(context){
    return pw.Column(crossAxisAlignment:pw.CrossAxisAlignment.start, children:[
      pw.Center(child: pdfLogoWidget(logo, 55)),
      pw.SizedBox(height: 6),
      pw.Center(child:pw.Text(schoolNameCaps, style:pw.TextStyle(fontSize:15,fontWeight:pw.FontWeight.bold,color:PdfColors.green900))),
      pw.Center(child:pw.Text(schoolAddress, style:const pw.TextStyle(fontSize:10,color:PdfColors.grey700))),
      pw.Divider(thickness:2,color:PdfColors.green900),
      pw.Center(child:pw.Text("$currentTerm REPORT SHEET - $currentSession", style:pw.TextStyle(fontSize:13,fontWeight:pw.FontWeight.bold))),
      pw.SizedBox(height:10),
      pw.Text("Name: ${s.name}"), pw.Text("Admission No: ${s.admissionNo}"), pw.Text("Class: ${s.studentClass}"), pw.Text("Gender: ${s.gender}"), pw.Text("No. in Class: $totalStudents"),
      pw.SizedBox(height:8), 
      pw.Text("Total: ${hasScores ? total.toString() : '-'}"), 
      pw.Text("Average: ${hasScores ? avg.toStringAsFixed(1) : '-'}"), 
      pw.Text("Position: ${hasScores ? '${positionSuffix(pos)} / $totalStudents' : '-'}"),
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
Future<void> shareAllReportsToParents(String cls, BuildContext context) async {
  final students=schoolStudents.where((s)=>s.studentClass==cls).toList();
  for(var s in students){ if(s.parentPhone.isEmpty) continue; ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text("Now sending: ${s.name}"))); await shareReportToParentWhatsApp(s); await Future.delayed(const Duration(seconds:1)); }
}

Widget scoreText(List? existing){
  if(existing==null) return const Text("-", style:TextStyle(fontWeight:FontWeight.bold,color:Colors.red,fontSize:12));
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
  await p.setString('openRouterApiKeyConfig', openRouterApiKeyConfig);
  await p.setStringList('schoolStudents', schoolStudents.map((s)=>jsonEncode({'name':s.name,'adm':s.admissionNo,'cls':s.studentClass,'gender':s.gender,'phone':s.parentPhone,'note':s.teacherNote,'remark':s.teacherRemark,'photo':s.photoPath,'ctComment':s.classTeacherComment,'prComment':s.principalComment})).toList());
  await p.setString('resultScores', jsonEncode(resultScores));
  try {
    await FirebaseFirestore.instance.collection('school_config').doc('classes_and_subjects').set({
      'classes': schoolClasses,
      'subjects': schoolSubjects,
      'openRouterApiKey': openRouterApiKeyConfig,
    });

    for (var s in schoolStudents) {
      await FirebaseFirestore.instance.collection('school_students').doc(s.admissionNo.replaceAll('/', '_')).set({
        'name': s.name, 'admissionNo': s.admissionNo, 'studentClass': s.studentClass,
        'gender': s.gender, 'parentPhone': s.parentPhone, 'photoPath': s.photoPath,
        'classTeacherComment': s.classTeacherComment, 'principalComment': s.principalComment
      });
    }
    await FirebaseFirestore.instance.collection('school_results').doc('term_scores').set(Map<String, dynamic>.from(resultScores));
  } catch(e){}
}

Future<void> loadSchoolDataOffline() async {
  final p=await SharedPreferences.getInstance();
  final c=p.getStringList('schoolClasses'); if(c!=null&&c.isNotEmpty) schoolClasses=c;
  final s=p.getStringList('schoolSubjects'); if(s!=null&&s.isNotEmpty) schoolSubjects=s;
  currentTerm=p.getString('schoolTerm')??currentTerm; currentSession=p.getString('schoolSession')??currentSession;
  idCardValidTill=p.getString('idCardValidTill')??'June 2028';
  schoolEmergencyNumber=p.getString('schoolEmergencyNumber')??'0800 000 0000';
  openRouterApiKeyConfig=p.getString('openRouterApiKeyConfig')??'YOUR_OPENROUTER_API_KEY';
  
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
    final configSnap = await FirebaseFirestore.instance.collection('school_config').doc('classes_and_subjects').get();
    if (configSnap.exists && configSnap.data() != null) {
      final data = configSnap.data()!;
      if (data['classes'] != null) schoolClasses = List<String>.from(data['classes']);
      if (data['subjects'] != null) schoolSubjects = List<String>.from(data['subjects']);
      if (data['openRouterApiKey'] != null) openRouterApiKeyConfig = data['openRouterApiKey'];
    }

    final snapStu = await FirebaseFirestore.instance.collection('school_students').get();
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
    final snapRes = await FirebaseFirestore.instance.collection('school_results').doc('term_scores').get();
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
      await FirebaseFirestore.instance.collection('school_attendance').doc(docId).set({...item,'timestamp':FieldValue.serverTimestamp()}); 
      pendingSyncAttendance.remove(item); 
      synced++; 
    } 
    await saveAttendanceOffline(); 
  }catch(e){} 
  return synced;
}

// ==========================================
// LESSON PLAN SERVICE (OCR + OPENROUTER + HIVE)
// ==========================================
class LessonPlanService {
  final _db = FirebaseFirestore.instance;

  Future<String> extractTextFromImage(String imagePath) async {
    final inputImage = InputImage.fromFilePath(imagePath);
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    final result = await recognizer.processImage(inputImage);
    await recognizer.close();
    return result.text;
  }

  Future<void> saveTextbookPage({
    required String docId,
    required String topic,
    required String pageNumbers,
    required String extractedText,
    required List<String> imageUrls,
    required String uploadedBy,
  }) async {
    await _db.collection('textbook_library').doc(docId).set({
      'topic': topic,
      'pageNumbers': pageNumbers,
      'extractedText': extractedText,
      'imageUrls': imageUrls,
      'uploadedBy': uploadedBy,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Future?> generateLessonPlan({
    required String textbookDocId,
    required String textbookName,
    required String schemeTopic,
    required String teacherUsername,
    required String teacherName,
    required String className,
    required String subject,
    required String week,
  }) async {
    final doc = await _db.collection('textbook_library').doc(textbookDocId).get();
    if (!doc.exists || (doc.data()?['extractedText'] as String? ?? '').isEmpty) {
      throw Exception('Please upload textbook page first. I cannot write without your textbook.');
    }

    final textbookText = doc.data()!['extractedText'] as String;
    final pageNumbers = doc.data()!['pageNumbers'] as String;

    const url = 'https://openrouter.ai/api/v1/chat/completions';

    final prompt = '''
You are an FSTC Jalingo curriculum assistant.
Generate a concise lesson plan strictly using ONLY the provided TEXTBOOK CONTENT and SCHEME TOPIC.
- Do NOT add outside facts from the internet.
- Use simple, clear Nigerian secondary school English.
- Objectives max 3 short bullets. Presentation max 3 steps.

TEXTBOOK: $textbookName, Pages: $pageNumbers
SCHEME TOPIC: $schemeTopic
TEXTBOOK CONTENT:
$textbookText

Return ONLY valid JSON with keys: topic, objectives, materials, introduction, presentation, evaluation, assignment, source.
Source must be: "$textbookName, Pages: $pageNumbers"
''';

    final response = await http.post(
      Uri.parse(url),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $openRouterApiKeyConfig',
        'HTTP-Referer': 'https://fstcjalingo.edu.ng', 
        'X-Title': 'FSTC Jalingo Portal',
      },
      body: jsonEncode({
        'model': 'openrouter/free', // Automatically routes to an active free model on OpenRouter
        'messages': [
          {'role': 'user', 'content': prompt}
        ],
        'response_format': {'type': 'json_object'}
      }),
    );

    if (response.statusCode != 200) {
      throw Exception('OpenRouter API error: ${response.body}');
    }

    final data = jsonDecode(response.body);
    final text = data['choices'][0]['message']['content'] ?? '{}';

    final planDocId = '${teacherUsername}_${className}_${subject}_$week'.replaceAll(' ', '_');

    await _db.collection('lesson_plans').doc(planDocId).set({
      'teacherUsername': teacherUsername,
      'teacherName': teacherName,
      'class': className,
      'subject': subject,
      'week': week,
      'topic': schemeTopic,
      'rawJson': text,
      'sourceCitation': '$textbookName, Pages: $pageNumbers',
      'isCopiedByHand': false,
      'status': 'Pending',
      'createdAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    var box = Hive.box('offline_lesson_plans');
    await box.put(planDocId, text);

    return {'docId': planDocId, 'raw': text};
  }

  Future<void> markAsCopiedByHand(String docId) async {
    await _db.collection('lesson_plans').doc(docId).update({
      'isCopiedByHand': true,
      'status': 'Ready',
    });
  }
}

class SchoolApp extends StatelessWidget { const SchoolApp({super.key}); @override Widget build(BuildContext context){ return MaterialApp(title:'FSTC Jalingo', debugShowCheckedModeBanner:false, theme:ThemeData(primarySwatch:Colors.green, useMaterial3:false), home:const LoginScreen()); } }

class LoginScreen extends StatefulWidget { const LoginScreen({super.key}); @override State<LoginScreen> createState()=>_LoginScreenState(); }
class _LoginScreenState extends State<LoginScreen>{
  final uC=TextEditingController(); final pC=TextEditingController(); bool loading=false; bool _obscurePassword=true; String? err;
  @override Widget build(BuildContext context){ 
    return Scaffold(
      backgroundColor: const Color(0xFF0F5B2E), 
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24), 
          child: Column(
            children:[
              const SizedBox(height:30),
              ClipOval(
                child: Image.asset(
                  appLogo, 
                  width:110, 
                  height:110, 
                  fit:BoxFit.cover, 
                  errorBuilder:(c,e,s)=>Container(
                    width:110,
                    height:110,
                    decoration:const BoxDecoration(shape:BoxShape.circle,color:Colors.white),
                    child:const Center(
                      child:Text("FSTC",style:TextStyle(fontSize:22,fontWeight:FontWeight.bold,color:Color(0xFF0F5B2E)))
                    )
                  )
                )
              ),
              const SizedBox(height:16),
              const Text("FEDERAL SCIENCE AND\nTECHNICAL COLLEGE", textAlign:TextAlign.center, style:TextStyle(color:Colors.white,fontSize:20,fontWeight:FontWeight.bold)),
              const Text("JALINGO", style:TextStyle(color:Color(0xFFFFC107),fontSize:18,fontWeight:FontWeight.bold)),
              const SizedBox(height:6),
              const Text("Attendance • Results • ID Cards • Lesson Plans", style:TextStyle(color:Colors.white70,fontSize:12)),
              const SizedBox(height:24),
              Container(
                padding:const EdgeInsets.all(20), 
                decoration:BoxDecoration(color:Colors.white, borderRadius:BorderRadius.circular(16)), 
                child:Column(
                  children:[
                    const Text("Login", style:TextStyle(fontSize:20,fontWeight:FontWeight.bold)),
                    const SizedBox(height:16),
                    TextField(controller:uC, textCapitalization:TextCapitalization.characters, decoration:InputDecoration(labelText:"Username", prefixIcon:const Icon(Icons.person), border:OutlineInputBorder(borderRadius:BorderRadius.circular(10)))),
                    const SizedBox(height:12),
                    TextField(
                      controller:pC, 
                      obscureText:_obscurePassword, 
                      decoration:InputDecoration(
                        labelText:"Password", 
                        prefixIcon:const Icon(Icons.lock), 
                        suffixIcon:IconButton(
                          icon:Icon(_obscurePassword ? Icons.visibility_off : Icons.visibility, color:Colors.grey),
                          onPressed:()=>setState(()=>_obscurePassword=!_obscurePassword),
                        ),
                        border:OutlineInputBorder(borderRadius:BorderRadius.circular(10))
                      )
                    ),
                    if(err!=null) Padding(padding:const EdgeInsets.only(top:10), child:Text(err!, style:const TextStyle(color:Colors.red,fontWeight:FontWeight.bold))),
                    const SizedBox(height:16),
                    SizedBox(
                      width:double.infinity, 
                      child:ElevatedButton(
                        style:ElevatedButton.styleFrom(backgroundColor:const Color(0xFF0F5B2E), padding:const EdgeInsets.symmetric(vertical:14)), 
                        onPressed:loading?null:() async {
                          setState(()=>loading=true); 
                          final u=uC.text.trim(); 
                          final p=pC.text.trim();
                          
                          if(u.contains('PRINCIPAL')) {
                            if(await checkAdminLogin(u, p)) {
                              isPrincipalLoggedIn = true;
                              isAdminLoggedIn = false;
                              isVpLoggedIn = false;
                              currentTeacher = null;
                              setState(()=>loading=false);
                              if(!mounted) return;
                              Navigator.pushReplacement(context, MaterialPageRoute(builder:(_)=>const HomeDashboard()));
                              return;
                            }
                          }

                          if(u.contains('VP')) {
                            if(await checkAdminLogin(u, p)) {
                              isVpLoggedIn = true;
                              isAdminLoggedIn = false;
                              isPrincipalLoggedIn = false;
                              currentTeacher = null;
                              setState(()=>loading=false);
                              if(!mounted) return;
                              Navigator.pushReplacement(context, MaterialPageRoute(builder:(_)=>const HomeDashboard()));
                              return;
                            }
                          }

                          if(await checkAdminLogin(u,p)){ 
                            isAdminLoggedIn=true; 
                            isPrincipalLoggedIn=false;
                            isVpLoggedIn=false;
                            currentTeacher=null; 
                            setState(()=>loading=false); 
                            if(!mounted) return; 
                            Navigator.pushReplacement(context, MaterialPageRoute(builder:(_)=>const HomeDashboard())); 
                            return; 
                          }
                          
                          try{ 
                            final found=schoolTeachers.firstWhere((t)=>t.username==u.toUpperCase() && t.password==p); 
                            currentTeacher=found; 
                            isAdminLoggedIn=false; 
                            isPrincipalLoggedIn=false;
                            isVpLoggedIn=false;
                            setState(()=>loading=false); 
                            if(!mounted) return; 
                            Navigator.pushReplacement(context, MaterialPageRoute(builder:(_)=>const HomeDashboard())); 
                            return; 
                          }catch(e){}
                          
                          setState((){ loading=false; err="Wrong username or password."; });
                        }, 
                        child:loading?const SizedBox(width:20,height:20,child:CircularProgressIndicator(color:Colors.white,strokeWidth:2)):const Text("LOGIN", style:TextStyle(fontSize:16,fontWeight:FontWeight.bold))
                      )
                    ),
                    const SizedBox(height:12),
                    const Text("Contact Admin for login details", style:TextStyle(fontSize:12,color:Colors.black54, fontStyle:FontStyle.italic)),
                  ],
                )
              ),
            ],
          ),
        ),
      ),
    ); 
  }
}

class HomeDashboard extends StatefulWidget { const HomeDashboard({super.key}); @override State<HomeDashboard> createState()=>_HomeDashboardState(); }
class _HomeDashboardState extends State<HomeDashboard>{
  int _idx=0;
  String get roleText => isAdminLoggedIn ? 'Admin' : (isPrincipalLoggedIn ? 'Principal' : (isVpLoggedIn ? 'Vice Principal' : 'Teacher'));
  @override Widget build(BuildContext context){
    final pages = isAdminLoggedIn
        ? [const DashboardHome(), const StudentsScreen(), const AttendanceScreen(), const ResultsScreen(), const IdCardsScreen(), const AdminScreen()]
        : (isPrincipalLoggedIn
            ? [const DashboardHome(), const StudentsScreen(), const AttendanceScreen(), const ResultsScreen(), const IdCardsScreen(), const VpCurriculumScreen()]
            : (isVpLoggedIn
                ? [const DashboardHome(), const StudentsScreen(), const AttendanceScreen(), const ResultsScreen(), const VpCurriculumScreen()]
                : [const DashboardHome(), const StudentsScreen(), const AttendanceScreen(), const ResultsScreen(), const TeacherLessonPlanScreen()]));

    return Scaffold(
      appBar: AppBar(title: Text("FSTC Jalingo - $roleText"), backgroundColor: const Color(0xFF0F5B2E), actions:[ IconButton(icon:const Icon(Icons.logout), onPressed:(){ isAdminLoggedIn=false; isPrincipalLoggedIn=false; isVpLoggedIn=false; currentTeacher=null; currentAdminName=null; Navigator.pushReplacement(context, MaterialPageRoute(builder:(_)=>const LoginScreen())); }) ]),
      body: pages[_idx],
      bottomNavigationBar: BottomNavigationBar(
        currentIndex:_idx, 
        type:BottomNavigationBarType.fixed, 
        selectedItemColor:const Color(0xFF0F5B2E), 
        selectedFontSize: 11,
        unselectedFontSize: 11,
        onTap:(i)=>setState(()=>_idx=i), 
        items:[
          const BottomNavigationBarItem(icon:Icon(Icons.dashboard), label:"Home"),
          const BottomNavigationBarItem(icon:Icon(Icons.people), label:"Students"),
          const BottomNavigationBarItem(icon:Icon(Icons.check_circle), label:"Attendance"),
          const BottomNavigationBarItem(icon:Icon(Icons.bar_chart), label:"Results"),
          if (isAdminLoggedIn || isPrincipalLoggedIn)
            const BottomNavigationBarItem(icon:Icon(Icons.badge), label:"ID Cards"),
          if (isVpLoggedIn || isPrincipalLoggedIn)
            const BottomNavigationBarItem(icon:Icon(Icons.menu_book), label:"Curriculum"),
          if (!isAdminLoggedIn && !isPrincipalLoggedIn && !isVpLoggedIn)
            const BottomNavigationBarItem(icon:Icon(Icons.menu_book), label:"Lesson Notes"),
          if (isAdminLoggedIn)
            const BottomNavigationBarItem(icon:Icon(Icons.settings), label:"Settings"),
        ],
      ),
    );
  }
}

class DashboardHome extends StatefulWidget { const DashboardHome({super.key}); @override State<DashboardHome> createState()=>_DashboardHomeState(); }
class _DashboardHomeState extends State<DashboardHome>{
  @override Widget build(BuildContext context){
    final bool isPrivileged = isAdminLoggedIn || isPrincipalLoggedIn || isVpLoggedIn;
    final totalStudents = isPrivileged 
        ? schoolStudents.length 
        : schoolStudents.where((s) => (currentTeacher?.assignedClasses ?? []).contains(s.studentClass)).length;
    final totalTeachers = schoolTeachers.length;
    final todayPresent = schoolStudents.where((s){ final k="${todayKey()}_${s.studentClass}"; return (attendanceMap[k]??[]).contains(s.admissionNo); }).length;
    
    String rawName = isPrivileged ? (currentAdminName ?? (isPrincipalLoggedIn ? 'Principal' : (isVpLoggedIn ? 'Vice Principal' : 'Admin'))) : (currentTeacher?.name ?? 'Teacher');
    String formattedWelcomeName = isPrivileged 
        ? rawName 
        : (rawName.startsWith('Mr.') || rawName.startsWith('Mrs.') || rawName.startsWith('Miss') ? rawName : 'Mr. $rawName');

    return ListView(padding:const EdgeInsets.all(16), children:[
      Container(padding:const EdgeInsets.all(18), decoration:BoxDecoration(color:const Color(0xFF0F5B2E), borderRadius:BorderRadius.circular(16)), child:Column(crossAxisAlignment:CrossAxisAlignment.start, children:[
        Text("Welcome, $formattedWelcomeName", style:const TextStyle(color:Colors.white,fontSize:20,fontWeight:FontWeight.bold)),
        Text(isAdminLoggedIn ? "Admin Dashboard" : (isPrincipalLoggedIn ? "Principal Dashboard" : (isVpLoggedIn ? "VP Curriculum Oversight" : "Teacher Dashboard")), style:const TextStyle(color:Colors.white70)),
        const SizedBox(height:10),
        Row(children:[ 
          Expanded(child:_statBox("$totalStudents", isPrivileged ? "Students" : "My Students")), 
          if(isPrivileged) ...[
            const SizedBox(width:8), 
            Expanded(child:_statBox("$totalTeachers","Teachers")), 
          ],
          const SizedBox(width:8), 
          Expanded(child:_statBox("$todayPresent", isPrivileged ? "Present Today" : "Present Today (My Class)")), 
        ]),
      ])),
      const SizedBox(height:16),
      Row(children:[ 
        Expanded(child:ListTile(tileColor:Colors.white, shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(12)), leading:const Icon(Icons.calendar_today,color:Color(0xFF0F5B2E)), title:Text(currentTerm, style:const TextStyle(fontWeight:FontWeight.bold)), subtitle:Text(currentSession))), 
        const SizedBox(width:8), 
        Expanded(child:ListTile(tileColor:Colors.white, shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(12)), leading:const Icon(Icons.class_,color:colorsBlueSafe), title:Text(isPrivileged ? "All Classes" : (currentTeacher?.assignedClasses.join(", ") ?? ""), style:const TextStyle(fontWeight:FontWeight.bold)), subtitle:Text(isPrivileged ? "${schoolClasses.length} Classes" : "${(currentTeacher?.assignedSubjects ?? []).length} Subjects Assigned"))) 
      ]),
      const SizedBox(height:16),
      if(isPrivileged) ...[
        const Text("Quick Actions", style:TextStyle(fontSize:16,fontWeight:FontWeight.bold)),
        const SizedBox(height:8),
        Wrap(spacing:8, runSpacing:8, children:[
          _action(context, "Attendance", Icons.check_circle, ()=>Navigator.push(context, MaterialPageRoute(builder:(_)=>const AttendanceScreen()))),
          _action(context, "Results", Icons.bar_chart, ()=>Navigator.push(context, MaterialPageRoute(builder:(_)=>const ResultsScreen()))),
          if(!isVpLoggedIn)
            _action(context, "ID Cards", Icons.badge, ()=>Navigator.push(context, MaterialPageRoute(builder:(_)=>const IdCardsScreen()))),
          _action(context, "Curriculum", Icons.menu_book, ()=>Navigator.push(context, MaterialPageRoute(builder:(_)=>const VpCurriculumScreen()))),
          if(isAdminLoggedIn)
            _action(context, "Add Student", Icons.person_add, ()=>Navigator.push(context, MaterialPageRoute(builder:(_)=>const StudentsScreen()))),
          _action(context, "Sync", Icons.cloud_upload, () async { 
            final n=await syncAttendanceToFirebase(); 
            await saveSchoolDataOffline();
            if(mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(n==0?"Synced & Updated":"Synced $n records"))); 
          }),
        ]),
        const SizedBox(height:16),
        if(pendingSyncAttendance.isNotEmpty) Container(padding:const EdgeInsets.all(12), decoration:BoxDecoration(color:Colors.amber[100], borderRadius:BorderRadius.circular(10)), child:Text("${pendingSyncAttendance.length} attendance records waiting to sync (offline). Tap Sync above.", style:const TextStyle(fontWeight:FontWeight.bold))),
      ] else ...[
        const Text("My Classes & Subjects", style:TextStyle(fontSize:16,fontWeight:FontWeight.bold)),
        const SizedBox(height:8),
        for(var c in (currentTeacher?.assignedClasses ?? [])) ListTile(tileColor:Colors.white, shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(10)), leading:const Icon(Icons.class_), title:Text(c), subtitle:Text("Subjects: ${(currentTeacher?.assignedSubjects ?? []).join(', ')}")),
        const SizedBox(height:12),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0F5B2E), padding: const EdgeInsets.all(12)),
          icon: const Icon(Icons.menu_book, color: Colors.white),
          label: const Text("Open AI Lesson Plan & Copy By Hand Mode", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const TeacherLessonPlanScreen())),
        ),
      ],
      const SizedBox(height:16),
      const Text("Recent Students", style:TextStyle(fontSize:16,fontWeight:FontWeight.bold)),
      const SizedBox(height:8),
      for(var s in schoolStudents.take(5)) ListTile(
        tileColor:Colors.white, 
        shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(10)), 
        leading:CircleAvatar(backgroundImage: s.photoPath != null && File(s.photoPath!).existsSync() ? FileImage(File(s.photoPath!)) : null, child: s.photoPath == null || !File(s.photoPath!).existsSync() ? Text(getDisplayInitial(s.name)) : null), 
        title:Text(s.name, style:const TextStyle(fontWeight:FontWeight.bold)), 
        subtitle:Text("${s.admissionNo} • ${s.studentClass}"), 
        trailing:Text(resultScores.containsKey(s.admissionNo) ? "${totalForStudent(s.admissionNo)} pts" : "No result yet")
      ),
    ]);
  }
  Widget _statBox(String v, String l)=>Container(padding:const EdgeInsets.all(10), decoration:BoxDecoration(color:Colors.white.withOpacity(0.15), borderRadius:BorderRadius.circular(10)), child:Column(children:[Text(v, style:const TextStyle(color:Colors.white,fontSize:18,fontWeight:FontWeight.bold)), Text(l, style:const TextStyle(color:Colors.white70,fontSize:11))]));
  Widget _action(BuildContext ctx, String label, IconData icon, VoidCallback onTap)=>GestureDetector(onTap:onTap, child:Container(width:110, padding:const EdgeInsets.all(12), decoration:BoxDecoration(color:Colors.white, borderRadius:BorderRadius.circular(12), border:Border.all(color:Colors.grey.shade200)), child:Column(children:[Icon(icon,color:const Color(0xFF0F5B2E)), const SizedBox(height:6), Text(label, textAlign:TextAlign.center, style:const TextStyle(fontSize:11,fontWeight:FontWeight.bold))])) );
}
const Color colorsBlueSafe = Colors.blue;

// ==========================================
// TEACHER LESSON PLAN SCREEN & COPY BY HAND
// ==========================================
class TeacherLessonPlanScreen extends StatefulWidget {
  const TeacherLessonPlanScreen({super.key});

  @override
  State<TeacherLessonPlanScreen> createState() => _TeacherLessonPlanScreenState();
}

class _TeacherLessonPlanScreenState extends State<TeacherLessonPlanScreen> {
  String selectedClass = schoolClasses.first;
  String selectedSubject = schoolSubjects.first;
  String selectedWeek = 'Week 1';
  final topicC = TextEditingController();
  final textbookNameC = TextEditingController(text: 'New General Textbook');
  final pageNumbersC = TextEditingController(text: 'Pages 45-50');
  String? snappedImagePath;
  bool isGenerating = false;

  @override
  void initState() {
    super.initState();
    if(currentTeacher != null) {
      if(currentTeacher!.assignedClasses.isNotEmpty) selectedClass = currentTeacher!.assignedClasses.first;
      if(currentTeacher!.assignedSubjects.isNotEmpty) selectedSubject = currentTeacher!.assignedSubjects.first;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: const Text("AI Lesson Plan & Copy By Hand"),
        backgroundColor: const Color(0xFF0F5B2E),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: Colors.green[50], borderRadius: BorderRadius.circular(10)),
            child: const Text(
              "Snap your textbook pages once per topic. The AI generates short, structured lesson plans strictly from your textbook and scheme of work for offline copying.",
              style: TextStyle(fontSize: 12, color: Color(0xFF0F5B2E), fontWeight: FontWeight.bold),
            ),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            value: schoolClasses.contains(selectedClass) ? selectedClass : schoolClasses.first,
            items: schoolClasses.map((e) => DropdownMenuItem(value: e, child: Text("Class: $e"))).toList(),
            onChanged: (v) => setState(() => selectedClass = v!),
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            value: schoolSubjects.contains(selectedSubject) ? selectedSubject : schoolSubjects.first,
            items: schoolSubjects.map((e) => DropdownMenuItem(value: e, child: Text("Subject: $e"))).toList(),
            onChanged: (v) => setState(() => selectedSubject = v!),
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            value: selectedWeek,
            items: ['Week 1', 'Week 2', 'Week 3', 'Week 4', 'Week 5', 'Week 6', 'Week 7', 'Week 8', 'Week 9', 'Week 10', 'Week 11', 'Week 12']
                .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                .toList(),
            onChanged: (v) => setState(() => selectedWeek = v!),
          ),
          const SizedBox(height: 10),
          TextField(controller: topicC, decoration: const InputDecoration(labelText: "Topic e.g Photosynthesis", border: OutlineInputBorder())),
          const SizedBox(height: 10),
          TextField(controller: textbookNameC, decoration: const InputDecoration(labelText: "Textbook Name e.g New General Biology SS2", border: OutlineInputBorder())),
          const SizedBox(height: 10),
          TextField(controller: pageNumbersC, decoration: const InputDecoration(labelText: "Page Numbers e.g Pages 45-49", border: OutlineInputBorder())),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.camera_alt, color: Color(0xFF0F5B2E)),
                  label: Text(snappedImagePath == null ? "Snap Textbook Page" : "Page Snapped ✓"),
                  onPressed: () async {
                    final picker = ImagePicker();
                    final img = await picker.pickImage(source: ImageSource.camera, imageQuality: 65, maxWidth: 1080);
                    if(img != null){
                      setState(() => snappedImagePath = img.path);
                    }
                  },
                ),
              ),
            ],
          ),
          if(snappedImagePath != null)
            Padding(
              padding: const EdgeInsets.only(top: 8.0),
              child: SizedBox(height: 100, child: Image.file(File(snappedImagePath!), fit: BoxFit.cover)),
            ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0F5B2E), padding: const EdgeInsets.symmetric(vertical: 14)),
              onPressed: isGenerating ? null : () async {
                if(topicC.text.trim().isEmpty){
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Please enter a topic")));
                  return;
                }
                if(snappedImagePath == null){
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Please snap textbook page first. No Textbook = No Lesson Plan")));
                  return;
                }
                setState(() => isGenerating = true);
                try {
                  final service = LessonPlanService();
                  String extractedText = await service.extractTextFromImage(snappedImagePath!);
                  String textbookDocKey = "${selectedClass}_${selectedSubject}_$selectedWeek".replaceAll(' ', '_');
                  
                  await service.saveTextbookPage(
                    docId: textbookDocKey,
                    topic: topicC.text.trim(),
                    pageNumbers: pageNumbersC.text.trim(),
                    extractedText: extractedText,
                    imageUrls: [snappedImagePath!],
                    uploadedBy: currentTeacher?.name ?? 'Teacher',
                  );

                  final result = await service.generateLessonPlan(
                    textbookDocId: textbookDocKey,
                    textbookName: textbookNameC.text.trim(),
                    schemeTopic: topicC.text.trim(),
                    teacherUsername: currentTeacher?.username ?? 'HABIBU',
                    teacherName: currentTeacher?.name ?? 'Mr. Habibu',
                    className: selectedClass,
                    subject: selectedSubject,
                    week: selectedWeek,
                  );

                  setState(() => isGenerating = false);
                  if(result != null && mounted){
                    Map<String, dynamic> parsedJson = {};
                    try {
                      parsedJson = jsonDecode(result['raw'] ?? '{}');
                    } catch(e) {
                      parsedJson = {'objectives': result['raw'], 'introduction': 'See content', 'presentation': 'See content', 'evaluation': 'See content', 'assignment': 'See content', 'topic': topicC.text.trim()};
                    }
                    Navigator.push(context, MaterialPageRoute(builder: (_) => CopyByHandScreen(plan: parsedJson, planDocId: result['docId'])));
                  }
                } catch (e) {
                  setState(() => isGenerating = false);
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Error: ${e.toString()}")));
                }
              },
              child: isGenerating 
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                : const Text("GENERATE LESSON PLAN", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            ),
          ),
          const Divider(height: 30),
          const Text("My Generated Lesson Plans (Offline Ready)", style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          StreamBuilder<QuerySnapshot>(
            stream: FirebaseFirestore.instance.collection('lesson_plans').where('teacherUsername', isEqualTo: currentTeacher?.username ?? 'HABIBU').snapshots(),
            builder: (context, snapshot) {
              if(!snapshot.hasData || snapshot.data!.docs.isEmpty){
                return const Text("No lesson plans generated yet for this term.", style: TextStyle(color: Colors.grey));
              }
              var docs = snapshot.data!.docs;
              return Column(
                children: docs.map((d) {
                  var data = d.data() as Map<String, dynamic>;
                  bool isReady = data['status'] == 'Ready';
                  return Card(
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: isReady ? Colors.green : Colors.orange,
                        child: Icon(isReady ? Icons.check : Icons.hourglass_top, color: Colors.white),
                      ),
                      title: Text("${data['subject']} (${data['class']}) - ${data['week']}", style: const TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: Text("Topic: ${data['topic']}\nStatus: ${data['status']}"),
                      isThreeLine: true,
                      trailing: ElevatedButton(
                        style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0F5B2E)),
                        onPressed: () {
                          Map<String, dynamic> parsedJson = {};
                          try {
                            parsedJson = jsonDecode(data['rawJson'] ?? '{}');
                          } catch(e) {
                            parsedJson = {'objectives': data['rawJson'], 'introduction': '-', 'presentation': '-', 'evaluation': '-', 'assignment': '-', 'topic': data['topic']};
                          }
                          Navigator.push(context, MaterialPageRoute(builder: (_) => CopyByHandScreen(plan: parsedJson, planDocId: d.id)));
                        },
                        child: const Text("Copy Mode", style: TextStyle(color: Colors.white)),
                      ),
                    ),
                  );
                }).toList(),
              );
            },
          ),
        ],
      ),
    );
  }
}

class CopyByHandScreen extends StatelessWidget {
  final Map<String, dynamic> plan;
  final String planDocId;
  const CopyByHandScreen({super.key, required this.plan, required this.planDocId});

  @override
  Widget build(BuildContext context) {
    final steps = [
      {'title': 'Objectives', 'content': plan['objectives'] ?? 'N/A'},
      {'title': 'Introduction', 'content': plan['introduction'] ?? 'N/A'},
      {'title': 'Presentation / Content', 'content': plan['presentation'] ?? 'N/A'},
      {'title': 'Evaluation', 'content': plan['evaluation'] ?? 'N/A'},
      {'title': 'Assignment', 'content': plan['assignment'] ?? 'N/A'},
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text('Copy By Hand — ${plan['topic'] ?? 'Lesson Note'}'),
        backgroundColor: const Color(0xFF0F5B2E),
      ),
      body: PageView.builder(
        itemCount: steps.length + 1,
        itemBuilder: (context, index) {
          if (index == steps.length) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.green,
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                  ),
                  onPressed: () async {
                    await LessonPlanService().markAsCopiedByHand(planDocId);
                    if(context.mounted){
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Saved! VP can see you have copied by hand.')),
                      );
                      Navigator.pop(context);
                    }
                  },
                  child: const Text(
                    '✅ I Have Copied By Hand',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white),
                  ),
                ),
              ),
            );
          }
          return Padding(
            padding: const EdgeInsets.all(20),
            child: Card(
              elevation: 4,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Step ${index + 1} of ${steps.length} — ${steps[index]['title']}',
                      style: const TextStyle(fontSize: 16, color: Color(0xFF0F5B2E), fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 25),
                    Expanded(
                      child: SingleChildScrollView(
                        child: Text(
                          '${steps[index]['content']}',
                          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600, height: 1.6),
                        ),
                      ),
                    ),
                    const Divider(),
                    const Center(
                      child: Text('Swipe left ➔ to continue to next step', style: TextStyle(color: Colors.grey, fontSize: 12)),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

// ==========================================
// VP / PRINCIPAL CURRICULUM OVERSIGHT SCREEN
// ==========================================
class VpCurriculumScreen extends StatefulWidget {
  const VpCurriculumScreen({super.key});

  @override
  State<VpCurriculumScreen> createState() => _VpCurriculumScreenState();
}

class _VpCurriculumScreenState extends State<VpCurriculumScreen> {
  String selectedFilter = 'All';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("VP Curriculum & Lesson Plan Oversight"),
        backgroundColor: const Color(0xFF0F5B2E),
      ),
      body: Column(
        children: [
          StreamBuilder<QuerySnapshot>(
            stream: FirebaseFirestore.instance.collection('lesson_plans').snapshots(),
            builder: (context, snapshot) {
              int totalPlans = snapshot.hasData ? snapshot.data!.docs.length : 0;
              int readyPlans = snapshot.hasData 
                  ? snapshot.data!.docs.where((d) => (d.data() as Map)['status'] == 'Ready').length 
                  : 0;
              int pendingPlans = totalPlans - readyPlans;

              return Container(
                padding: const EdgeInsets.all(16),
                color: Colors.green[50],
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _kpiBox("Total Plans", "$totalPlans", Colors.blue),
                    _kpiBox("Ready / Copied", "$readyPlans", Colors.green),
                    _kpiBox("Pending", "$pendingPlans", Colors.orange),
                  ],
                ),
              );
            },
          ),
          
          Padding(
            padding: const EdgeInsets.all(8.0),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                ChoiceChip(
                  label: const Text("All Teachers"),
                  selected: selectedFilter == 'All',
                  onSelected: (val) => setState(() => selectedFilter = 'All'),
                ),
                const SizedBox(width: 10),
                ChoiceChip(
                  label: const Text("Ready Only"),
                  selected: selectedFilter == 'Ready',
                  onSelected: (val) => setState(() => selectedFilter = 'Ready'),
                ),
              ],
            ),
          ),

          const Divider(height: 1),

          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance.collection('lesson_plans').orderBy('createdAt', descending: true).snapshots(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                  return const Center(child: Text("No lesson plans generated yet."));
                }

                var docs = snapshot.data!.docs;
                if (selectedFilter == 'Ready') {
                  docs = docs.where((d) => (d.data() as Map)['status'] == 'Ready').toList();
                }

                return ListView.builder(
                  itemCount: docs.length,
                  itemBuilder: (context, index) {
                    var data = docs[index].data() as Map<String, dynamic>;
                    String docId = docs[index].id;
                    String teacherName = data['teacherName'] ?? 'Unknown Teacher';
                    String subjectClass = "${data['subject']} (${data['class']}) - ${data['week']}";
                    String status = data['status'] ?? 'Pending';
                    bool isReady = status == 'Ready';

                    return Card(
                      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: isReady ? Colors.green : Colors.orange,
                          child: Icon(isReady ? Icons.check : Icons.hourglass_empty, color: Colors.white),
                        ),
                        title: Text(teacherName, style: const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text("$subjectClass\nStatus: $status"),
                        isThreeLine: true,
                        trailing: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF0F5B2E),
                          ),
                          onPressed: () => _openVerificationModal(context, docId, data),
                          child: const Text("Inspect", style: TextStyle(color: Colors.white)),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _kpiBox(String label, String value, Color color) {
    return Column(
      children: [
        Text(value, style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: color)),
        const SizedBox(height: 4),
        Text(label, style: const TextStyle(fontSize: 12, color: Colors.grey)),
      ],
    );
  }

  void _openVerificationModal(BuildContext context, String docId, Map<String, dynamic> data) async {
    String textbookKey = "${data['class']}_${data['subject']}_${data['week']}".replaceAll(' ', '_');
    var textbookDoc = await FirebaseFirestore.instance.collection('textbook_library').doc(textbookKey).get();
    List<String> imageUrls = [];
    if (textbookDoc.exists) {
      imageUrls = List<String>.from(textbookDoc.data()?['imageUrls'] ?? []);
    }

    if(!context.mounted) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.85,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        expand: false,
        builder: (_, scrollController) => ListView(
          controller: scrollController,
          padding: const EdgeInsets.all(20),
          children: [
            Text("Lesson Plan Verification", style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.green[900])),
            const Divider(),
            Text("Teacher: ${data['teacherName']}", style: const TextStyle(fontWeight: FontWeight.bold)),
            Text("Topic: ${data['topic']}"),
            Text("Source Citation: ${data['sourceCitation']}"),
            const SizedBox(height: 15),
            const Text("Generated Plan Content:", style: TextStyle(fontWeight: FontWeight.bold)),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: Colors.grey[100], borderRadius: BorderRadius.circular(8)),
              child: Text(data['rawJson'] ?? 'No data', style: const TextStyle(fontSize: 13)),
            ),
            const SizedBox(height: 20),
            const Text("Original Snapped Textbook Pages:", style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            imageUrls.isEmpty
                ? const Text("No textbook image uploaded for verification.", style: TextStyle(color: Colors.red))
                : SizedBox(
                    height: 200,
                    child: ListView.builder(
                      scrollDirection: Axis.horizontal,
                      itemCount: imageUrls.length,
                      itemBuilder: (context, i) => Padding(
                        padding: const EdgeInsets.only(right: 8.0),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image.network(imageUrls[i], height: 200, width: 150, fit: BoxFit.cover),
                        ),
                      ),
                    ),
                  ),
            const SizedBox(height: 25),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
                    icon: const Icon(Icons.close),
                    label: const Text("Request Rewrite"),
                    onPressed: () async {
                      await FirebaseFirestore.instance.collection('lesson_plans').doc(docId).update({
                        'status': 'Rejected - Rewrite Required',
                      });
                      if(ctx.mounted) Navigator.pop(ctx);
                      if(context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Feedback sent to teacher.")));
                      }
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0F5B2E)),
                    icon: const Icon(Icons.check, color: Colors.white),
                    label: const Text("Acknowledge", style: TextStyle(color: Colors.white)),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ),
              ],
            )
          ],
        ),
      ),
    );
  }
}

class StudentsScreen extends StatefulWidget { const StudentsScreen({super.key}); @override State<StudentsScreen> createState()=>_StudentsScreenState(); }
class _StudentsScreenState extends State<StudentsScreen>{
  String filterClass='All'; String search='';
  @override Widget build(BuildContext context){
    final classes = allowedClassesForCurrentUser();
    var list = schoolStudents.where((s)=> filterClass=='All' || s.studentClass==filterClass).where((s)=> s.name.toLowerCase().contains(search.toLowerCase()) || s.admissionNo.toLowerCase().contains(search.toLowerCase())).toList();
    return SafeArea(
      child: Scaffold(
        backgroundColor: Colors.white,
        body: Column(
          children:[
            Padding(padding:const EdgeInsets.all(12), child:TextField(onChanged:(v)=>setState(()=>search=v), decoration:InputDecoration(hintText:"Search name / admission no...", prefixIcon:const Icon(Icons.search), border:OutlineInputBorder(borderRadius:BorderRadius.circular(10))))),
            SingleChildScrollView(scrollDirection:Axis.horizontal, padding:const EdgeInsets.symmetric(horizontal:12), child:Row(children:[ ChoiceChip(label:const Text("All"), selected:filterClass=='All', onSelected:(_)=>setState(()=>filterClass='All')), for(var c in classes) Padding(padding:const EdgeInsets.only(left:6), child:ChoiceChip(label:Text(c), selected:filterClass==c, onSelected:(_)=>setState(()=>filterClass=c))) ])),
            Expanded(child:ListView.builder(itemCount:list.length, itemBuilder:(ctx,i){ final s=list[i]; return Card(margin:const EdgeInsets.symmetric(horizontal:12,vertical:4), child:ListTile(
              leading: CircleAvatar(backgroundImage: s.photoPath != null && File(s.photoPath!).existsSync() ? FileImage(File(s.photoPath!)) : null, child: s.photoPath == null || !File(s.photoPath!).existsSync() ? Text(getDisplayInitial(s.name)) : null),
              title:Text(s.name, style:const TextStyle(fontWeight:FontWeight.bold)),
              subtitle:Text("${s.admissionNo} • ${s.studentClass} • ${s.gender}\nParent: ${s.parentPhone.isEmpty?'No phone':s.parentPhone}"),
              isThreeLine:true,
              trailing:PopupMenuButton<String>(onSelected:(v) async {
                if(v=='report'){ await printOneStudentReport(s); }
                if(v=='share'){ await shareOneStudentPdf(s); }
                if(v=='id'){ await printOneIdCard(s); }
                if(v=='whatsapp'){ await openWhatsAppForStudent(s, context); }
                if(v=='edit' && isAdminLoggedIn){ _editStudent(s); }
                if(v=='delete' && isAdminLoggedIn){ 
                  setState(()=>schoolStudents.remove(s)); 
                  try {
                    await FirebaseFirestore.instance.collection('school_students').doc(s.admissionNo.replaceAll('/', '_')).delete();
                  } catch (e) {}
                  await saveSchoolDataOffline(); 
                }
              }, itemBuilder:(_)=>[
                if (isAdminLoggedIn || isPrincipalLoggedIn || isVpLoggedIn) ...[
                  const PopupMenuItem(value:'report', child:Text("Print Report")),
                  const PopupMenuItem(value:'share', child:Text("Share Report PDF")),
                  const PopupMenuItem(value:'id', child:Text("Print ID Card")),
                  const PopupMenuItem(value:'whatsapp', child:Text("Send to Parent WhatsApp")),
                  if(isAdminLoggedIn) ...[
                    const PopupMenuItem(value:'edit', child:Text("Edit Student")),
                    const PopupMenuItem(value:'delete', child:Text("Delete Student")),
                  ]
                ] else ...[
                  const PopupMenuItem(value:'whatsapp', child:Text("Send to Parent WhatsApp")),
                ]
              ]),
            )); })),
          ],
        ), 
        floatingActionButton: isAdminLoggedIn ? FloatingActionButton.extended(backgroundColor: const Color(0xFF0F5B2E), onPressed:_addStudent, icon:const Icon(Icons.add, color: Colors.white), label:const Text("Add Student", style: TextStyle(color: Colors.white))) : null
      ),
    );
  }
  void _addStudent() async {
    final nameC=TextEditingController(); final admC=TextEditingController(); final phoneC=TextEditingController(); String cls=schoolClasses.first; String gender='Male'; String? pickedPhoto;
    await showDialog<bool>(context:context, builder:(ctx)=>StatefulBuilder(builder: (context, setDialogState) {
      return AlertDialog(title:const Text("Add New Student"), content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min, children:[
        GestureDetector(
          onTap: () async {
            final picker = ImagePicker();
            final image = await picker.pickImage(source: ImageSource.gallery, imageQuality: 80);
            if(image != null) { setDialogState(()=> pickedPhoto = image.path); }
          },
          child: CircleAvatar(radius: 35, backgroundImage: pickedPhoto != null ? FileImage(File(pickedPhoto!)) : null, child: pickedPhoto == null ? const Icon(Icons.camera_alt, size: 28) : null),
        ),
        const SizedBox(height: 8),
        const Text("Tap to add passport photo", style: TextStyle(fontSize: 11, color: Colors.grey)),
        TextField(controller:nameC, decoration:const InputDecoration(labelText:"Full Name")),
        TextField(controller:admC, decoration:const InputDecoration(labelText:"Admission No e.g FSTC/JAL/027")),
        TextField(controller:phoneC, keyboardType:TextInputType.phone, decoration:const InputDecoration(labelText:"Parent Phone")),
        DropdownButtonFormField<String>(value:cls, items:schoolClasses.map((e)=>DropdownMenuItem(value:e, child:Text(e))).toList(), onChanged:(v)=>cls=v!),
        DropdownButtonFormField<String>(value:gender, items:['Male','Female'].map((e)=>DropdownMenuItem(value:e, child:Text(e))).toList(), onChanged:(v)=>gender=v!),
      ])), actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false), child:const Text("Cancel")), ElevatedButton(onPressed:()=>Navigator.pop(ctx,true), child:const Text("Save"))]);
    })).then((ok) async {
      if(ok==true && nameC.text.isNotEmpty){
        String finalAdm = admC.text.trim().isEmpty ? "FSTC/JAL/${100+schoolStudents.length}" : admC.text.trim();
        if(schoolStudents.any((s) => s.admissionNo == finalAdm)) {
          if(context.mounted){
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text("Error: Admission number already exists!")));
          }
          return;
        }
        setState(()=>schoolStudents.add(Student(name:nameC.text.trim(), admissionNo:finalAdm, studentClass:cls, gender:gender, parentPhone:phoneC.text.trim(), photoPath: pickedPhoto)));
        await saveSchoolDataOffline();
      }
    });
  }
  void _editStudent(Student s) async {
    final nameC=TextEditingController(text:s.name); final phoneC=TextEditingController(text:s.parentPhone); String cls=s.studentClass; String? pickedPhoto = s.photoPath;
    await showDialog<bool>(context:context, builder:(ctx)=>StatefulBuilder(builder: (context, setDialogState) {
      return AlertDialog(title:Text("Edit - ${s.name}"), content:Column(mainAxisSize:MainAxisSize.min, children:[
        GestureDetector(
          onTap: () async {
            final picker = ImagePicker();
            final image = await picker.pickImage(source: ImageSource.gallery, imageQuality: 80);
            if(image != null) { setDialogState(()=> pickedPhoto = image.path); }
          },
          child: CircleAvatar(radius: 30, backgroundImage: pickedPhoto != null && File(pickedPhoto!).existsSync() ? FileImage(File(pickedPhoto!)) : null, child: pickedPhoto == null ? const Icon(Icons.camera_alt) : null),
        ),
        TextField(controller:nameC, decoration:const InputDecoration(labelText:"Full Name")),
        TextField(controller:phoneC, keyboardType:TextInputType.phone, decoration:const InputDecoration(labelText:"Parent Phone")),
        DropdownButtonFormField<String>(value:cls, items:schoolClasses.map((e)=>DropdownMenuItem(value:e, child:Text(e))).toList(), onChanged:(v)=>cls=v!),
      ]), actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false), child:const Text("Cancel")), ElevatedButton(onPressed:()=>Navigator.pop(ctx,true), child:const Text("Save"))]);
    })).then((ok) async {
      if(ok==true){
        setState((){ s.name=nameC.text.trim(); s.parentPhone=phoneC.text.trim(); s.studentClass=cls; s.photoPath=pickedPhoto; });
        await saveSchoolDataOffline();
      }
    });
  }
}

class AttendanceScreen extends StatefulWidget { const AttendanceScreen({super.key}); @override State<AttendanceScreen> createState()=>_AttendanceScreenState(); }
class _AttendanceScreenState extends State<AttendanceScreen>{
  String selectedClass=''; String dateKey=''; bool showScanner=false;
  @override void initState(){ super.initState(); dateKey=todayKey(); final classes=allowedClassesForCurrentUser(); if(classes.isNotEmpty) selectedClass=classes.first; }
  @override Widget build(BuildContext context){
    final classes=allowedClassesForCurrentUser();
    final students=schoolStudents.where((s)=>s.studentClass==selectedClass).toList();
    final key="${dateKey}_$selectedClass"; final present=attendanceMap[key]??[];
    if(showScanner) return _buildScanner();
    return SafeArea(
      child: Scaffold(
        backgroundColor: Colors.white,
        body: Column(
          children:[
            Padding(padding:const EdgeInsets.all(12), child:Row(children:[ Expanded(child:DropdownButtonFormField<String>(value:selectedClass, items:classes.map((e)=>DropdownMenuItem(value:e, child:Text(e))).toList(), onChanged:(v)=>setState(()=>selectedClass=v!))), const SizedBox(width:8), Expanded(child:ElevatedButton.icon(style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0F5B2E)), icon:const Icon(Icons.qr_code_scanner, color: Colors.white), label:const Text("SCAN ID", style: TextStyle(color: Colors.white)), onPressed:()=>setState(()=>showScanner=true))) ])),
            Padding(padding:const EdgeInsets.symmetric(horizontal:12), child:Row(children:[
              InkWell(
                onTap: () async {
                  final picked = await showDatePicker(context: context, initialDate: DateTime.now(), firstDate: DateTime(2025), lastDate: DateTime(2030));
                  if(picked != null){
                    setState(()=> dateKey = "${picked.year}-${picked.month.toString().padLeft(2,'0')}-${picked.day.toString().padLeft(2,'0')}");
                  }
                },
                child: Row(children:[
                  const Icon(Icons.calendar_month, size: 16, color: Color(0xFF0F5B2E)),
                  const SizedBox(width: 4),
                  Text("Date: $dateKey", style:const TextStyle(fontSize: 14, fontWeight:FontWeight.bold, color: Color(0xFF0F5B2E))),
                ]),
              ),
              const Spacer(),
              Text("Present: ${present.length}/${students.length}", style:const TextStyle(fontWeight:FontWeight.bold)),
              if(isAdminLoggedIn || isPrincipalLoggedIn || isVpLoggedIn) TextButton(onPressed:() async { final f=await exportAttendanceToExcel(dateKey, selectedClass); await Share.shareXFiles([XFile(f.path)]); }, child:const Text("Export Excel")),
            ])),
            Expanded(child: ListView.builder(
              itemCount: students.length,
              itemBuilder: (ctx, i) {
                final s = students[i];
                final isP = present.contains(s.admissionNo);
                return Card(
                  margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
                  color: isP ? Colors.green[50] : null,
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: isP ? const Color(0xFF0F5B2E) : Colors.grey,
                      child: Text(getDisplayInitial(s.name), style: const TextStyle(color: Colors.white)),
                    ),
                    title: Text(s.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text(s.admissionNo),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          isP ? "Present" : "Absent",
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: isP ? const Color(0xFF0F5B2E) : Colors.grey[600],
                          ),
                        ),
                        const SizedBox(width: 2),
                        Switch(
                          activeColor: const Color(0xFF0F5B2E),
                          value: isP,
                          onChanged: (v) async {
                            setState(() {
                              if (v) {
                                var list = attendanceMap[key];
                                if (list == null) {
                                  attendanceMap[key] = [s.admissionNo];
                                } else {
                                  list.add(s.admissionNo);
                                }
                              } else {
                                (attendanceMap[key] as List?)?.remove(s.admissionNo);
                              }
                            });
                            await saveAttendanceOffline();
                            if (v) {
                              pendingSyncAttendance.add({'date': dateKey, 'class': selectedClass, 'adm': s.admissionNo, 'status': 'Present'});
                            }
                            await saveAttendanceOffline();
                            try { await syncAttendanceToFirebase(); } catch(e){}
                          },
                        ),
                      ],
                    ),
                  ),
                );
              },
            )),
            Padding(padding:const EdgeInsets.all(12), child:SizedBox(width:double.infinity, child:ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0F5B2E)), onPressed:() async { final n=await syncAttendanceToFirebase(); if(context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(n==0?"Saved & Synced":"Synced $n"))); }, child:const Text("SAVE & SYNC", style: TextStyle(color: Colors.white))))),
          ],
        ),
      ),
    );
  }
  Widget _buildScanner(){ return Scaffold(appBar:AppBar(title:const Text("Scan Student ID"), leading:IconButton(icon:const Icon(Icons.close), onPressed:()=>setState(()=>showScanner=false))), body:MobileScanner(onDetect:(cap){ final code=cap.barcodes.firstOrNull?.rawValue; if(code==null) return; final key="${dateKey}_$selectedClass"; final student=schoolStudents.firstWhere((s)=>s.admissionNo==code, orElse:()=>Student(name:'', admissionNo:'', studentClass:'')); if(student.admissionNo.isEmpty){ ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text("Not found: $code"))); return; } if(student.studentClass!=selectedClass){ ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text("${student.name} is in ${student.studentClass}, not $selectedClass"))); return; } setState((){ showScanner=false; (attendanceMap.putIfAbsent(key, () => []) as List).add(student.admissionNo); }); saveAttendanceOffline(); try { syncAttendanceToFirebase(); } catch(e){} ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text("${student.name} marked Present"))); })); }
}

class ResultsScreen extends StatefulWidget { const ResultsScreen({super.key}); @override State<ResultsScreen> createState()=>_ResultsScreenState(); }
class _ResultsScreenState extends State<ResultsScreen>{
  String selectedClass=''; String selectedSubject=''; String search='';
  @override void initState(){ 
    super.initState(); 
    final c=allowedClassesForCurrentUser(); 
    if(c.isNotEmpty) selectedClass=c.first; 
    final s=allowedSubjectsForCurrentUser(); 
    if(s.isNotEmpty) selectedSubject=s.first; 
  }
  @override Widget build(BuildContext context){
    final classes=allowedClassesForCurrentUser(); 
    final subjects=allowedSubjectsForCurrentUser();
    if(selectedSubject.isEmpty && subjects.isNotEmpty) {
      selectedSubject = subjects.first;
    }
    if(!subjects.contains(selectedSubject) && subjects.isNotEmpty) {
      selectedSubject = subjects.first;
    }

    final students=schoolStudents.where((s)=>s.studentClass==selectedClass).where((s)=>s.name.toLowerCase().contains(search.toLowerCase())).toList();
    students.sort((a,b)=>totalForStudent(b.admissionNo).compareTo(totalForStudent(a.admissionNo)));
    return SafeArea(
      child: Scaffold(
        backgroundColor: Colors.white,
        body: Column(
          children:[
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      value: classes.contains(selectedClass) ? selectedClass : (classes.isNotEmpty ? classes.first : null),
                      items: classes.map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
                      onChanged: (v) => setState(() => selectedClass = v!),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      value: subjects.contains(selectedSubject) ? selectedSubject : (subjects.isNotEmpty ? subjects.first : null),
                      items: subjects.map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
                      onChanged: (v) => setState(() => selectedSubject = v!),
                    ),
                  ),
                ],
              ),
            ),
            Padding(padding:const EdgeInsets.symmetric(horizontal:12), child:Row(children:[ 
              Expanded(child:TextField(onChanged:(v)=>setState(()=>search=v), decoration:InputDecoration(hintText:"Search student...", prefixIcon:const Icon(Icons.search), border:OutlineInputBorder(borderRadius:BorderRadius.circular(10))))), 
              if (isAdminLoggedIn || isPrincipalLoggedIn || isVpLoggedIn) ...[
                const SizedBox(width:8), 
                ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0F5B2E)), onPressed:() async { await printAllStudentsInClass(selectedClass); }, child:const Text("Print All", style: TextStyle(color: Colors.white))), 
                const SizedBox(width:6), 
                ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: colorsBlueSafe), onPressed:() async { final f=await exportResultsToExcel(selectedClass); await Share.shareXFiles([XFile(f.path)]); }, child:const Text("Excel", style: TextStyle(color: Colors.white)))
              ]
            ])),
            Expanded(child:ListView.builder(itemCount:students.length, itemBuilder:(ctx,i){ 
              final s=students[i]; 
              final existing=(resultScores[s.admissionNo]??{})[selectedSubject]; 
              final hasScores = (resultScores[s.admissionNo] ?? {}).isNotEmpty;
              return Card(margin:const EdgeInsets.symmetric(horizontal:12,vertical:4), child:ExpansionTile(
                leading:CircleAvatar(
                  backgroundColor: const Color(0xFF0F5B2E),
                  backgroundImage: s.photoPath != null && File(s.photoPath!).existsSync() ? FileImage(File(s.photoPath!)) : null,
                  child: s.photoPath == null || !File(s.photoPath!).existsSync() ? Text(getDisplayInitial(s.name), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)) : null,
                ),
                title:Text(s.name, style:const TextStyle(fontWeight:FontWeight.bold)), subtitle:Column(crossAxisAlignment:CrossAxisAlignment.start, children:[ Text(s.admissionNo), scoreText(existing), Text("Total: ${hasScores ? totalForStudent(s.admissionNo) : '-'} • Avg: ${hasScores ? avgForStudent(s.admissionNo).toStringAsFixed(1) : '-'} • Pos: ${hasScores ? positionSuffix(positionForStudent(s)) : '-'}", style:const TextStyle(fontSize:11)) ]), children:[
              Padding(padding:const EdgeInsets.all(12), child:Column(children:[
                if(isAdminLoggedIn || currentTeacher != null)
                  _scoreRow(s, selectedSubject),
                const SizedBox(height:8),
                Row(children:[
                  Expanded(child:OutlinedButton.icon(icon:const Icon(Icons.comment), label:const Text("Class Teacher Comment"), onPressed:() async {
                    if(!(isAdminLoggedIn || (currentTeacher?.isClassTeacher ?? false))){ ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text("Only Class Teacher or Admin can add this"))); return; }
                    final c=TextEditingController(text:s.classTeacherComment); final ok=await showDialog<bool>(context:context, builder:(ctx)=>AlertDialog(title:const Text("Class Teacher Comment"), content:TextField(controller:c, maxLines:3, decoration:const InputDecoration(hintText:"e.g Good behaviour, needs to improve in Maths")), actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false), child:const Text("Cancel")), ElevatedButton(onPressed:()=>Navigator.pop(ctx,true), child:const Text("Save"))]));
                    if(ok==true){ setState(()=>s.classTeacherComment=c.text.trim()); await saveSchoolDataOffline(); }
                  })),
                  const SizedBox(width:8),
                  Expanded(child:OutlinedButton.icon(icon:const Icon(Icons.rate_review), label:const Text("Principal Comment"), onPressed:() async {
                    if(!isPrincipalLoggedIn){ ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text("Only Principal can add this"))); return; }
                    final c=TextEditingController(text:s.principalComment); final ok=await showDialog<bool>(context:context, builder:(ctx)=>AlertDialog(title:const Text("Principal Comment"), content:TextField(controller:c, maxLines:3, decoration:const InputDecoration(hintText:"e.g Keep it up / Work harder next term")), actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false), child:const Text("Cancel")), ElevatedButton(onPressed:()=>Navigator.pop(ctx,true), child:const Text("Save"))]));
                    if(ok==true){ setState(()=>s.principalComment=c.text.trim()); await saveSchoolDataOffline(); }
                  })),
                ]),
                const SizedBox(height:6),
                if(s.classTeacherComment.isNotEmpty) Align(alignment:Alignment.centerLeft, child:Text("CT: ${s.classTeacherComment}", style:const TextStyle(fontSize:12, fontStyle:FontStyle.italic))),
                if(s.principalComment.isNotEmpty) Align(alignment:Alignment.centerLeft, child:Text("Principal: ${s.principalComment}", style:const TextStyle(fontSize:12, fontStyle:FontStyle.italic, color:Colors.green))),
                if (isAdminLoggedIn || isPrincipalLoggedIn || isVpLoggedIn) ...[
                  Row(children:[ TextButton.icon(icon:const Icon(Icons.print), label:const Text("Print Report"), onPressed:()=>printOneStudentReport(s)), TextButton.icon(icon:const Icon(Icons.share), label:const Text("Share PDF"), onPressed:()=>shareOneStudentPdf(s)), TextButton.icon(icon:const Icon(Icons.chat, color: Colors.green), label:const Text("WhatsApp"), onPressed:()=>openWhatsAppForStudent(s, context)) ]),
                ]
              ])),
            ])); })),
          ],
        ),
      ),
    );
  }
  Widget _scoreRow(Student s, String subj){
    final existing=(resultScores[s.admissionNo]??{})[subj];
    final caC=TextEditingController(text: existing!=null ? "${existing[0]}" : ""); final exC=TextEditingController(text: existing!=null ? "${existing[1]}" : "");
    return Row(children:[
      Expanded(child:TextField(controller:caC, keyboardType:TextInputType.number, decoration:const InputDecoration(labelText:"CA /40", border:OutlineInputBorder()))),
      const SizedBox(width:8),
      Expanded(child:TextField(controller:exC, keyboardType:TextInputType.number, decoration:const InputDecoration(labelText:"Exam /60", border:OutlineInputBorder()))),
      const SizedBox(width:8),
      ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0F5B2E)), onPressed:() async {
        final ca=int.tryParse(caC.text)??0;
        final ex=int.tryParse(exC.text)??0;
        if(ca>40 || ex>60){
          if(context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text("CA max 40, Exam max 60")));
          return;
        }
        setState((){
          resultScores.putIfAbsent(s.admissionNo, () => {})[subj] = [ca, ex];
        });
        await saveSchoolDataOffline();
        if(context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text("Saved ${s.name} - $subj: ${ca+ex}")));
      }, child:const Text("Save", style: TextStyle(color: Colors.white))),
    ]);
  }
}

class IdCardsScreen extends StatefulWidget { const IdCardsScreen({super.key}); @override State<IdCardsScreen> createState()=>_IdCardsScreenState(); }
class _IdCardsScreenState extends State<IdCardsScreen>{
  String filterClass='All';
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    setState(() {});
  }
  @override Widget build(BuildContext context){
    final classes=allowedClassesForCurrentUser();
    final list=schoolStudents.where((s)=> filterClass=='All' || s.studentClass==filterClass).toList();
    return SafeArea(
      child: Scaffold(
        backgroundColor: Colors.white,
        body: Column(
          children:[
            Padding(padding:const EdgeInsets.all(12), child:Row(children:[ Expanded(child:DropdownButtonFormField<String>(value:filterClass, items:[const DropdownMenuItem(value: 'All', child: Text('All')), ...classes.map((e)=>DropdownMenuItem(value:e, child:Text(e)))].toList(), onChanged:(v)=>setState(()=>filterClass=v!))), const SizedBox(width:8), ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0F5B2E)), onPressed:() async { await printAllIdCardsInClass(filterClass); }, child:const Text("Print All", style: TextStyle(color: Colors.white))), const SizedBox(width:6), ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: colorsBlueSafe), onPressed:() async { await shareAllIdCardsPdf(filterClass); }, child:const Text("Share PDF", style: TextStyle(color: Colors.white))) ])),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: Colors.blue[50], borderRadius: BorderRadius.circular(10)),
                child: Row(
                  children: [
                    const Icon(Icons.info, color: Colors.blue, size: 18),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        "Style: ${schoolIdCardStyle.name.toUpperCase()} • Valid Till: $idCardValidTill",
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: Colors.grey[700],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(child:ListView.builder(itemCount:list.length, itemBuilder:(ctx,i){ final s=list[i]; return Card(margin:const EdgeInsets.symmetric(horizontal:12,vertical:4), child:ListTile(leading:CircleAvatar(backgroundImage: s.photoPath != null && File(s.photoPath!).existsSync() ? FileImage(File(s.photoPath!)) : null, child: s.photoPath == null || !File(s.photoPath!).existsSync() ? Text(getDisplayInitial(s.name)) : null), title:Text(s.name, style:const TextStyle(fontWeight:FontWeight.bold)), subtitle:Text("${s.admissionNo} • ${s.studentClass} • Valid Till $idCardValidTill"), trailing:Row(mainAxisSize:MainAxisSize.min, children:[ IconButton(icon:const Icon(Icons.print, color:Color(0xFF0F5B2E)), onPressed:()=>printOneIdCard(s)), IconButton(icon:const Icon(Icons.share, color:colorsBlueSafe), onPressed:()=>shareOneIdCardPdf(s)) ]))); })),
          ],
        ),
      ),
    );
  }
}

class AdminScreen extends StatefulWidget { const AdminScreen({super.key}); @override State<AdminScreen> createState()=>_AdminScreenState(); }
class _AdminScreenState extends State<AdminScreen>{
  @override Widget build(BuildContext context){ 
    return SafeArea(
      child: Scaffold(
        appBar:AppBar(title:const Text("Admin Settings"), backgroundColor: const Color(0xFF0F5B2E)), 
        body:ListView(children:[
          const Padding(padding:EdgeInsets.all(16), child:Text("Term & Session", style:TextStyle(fontSize:18, fontWeight:FontWeight.bold))),
          ListTile(leading:const Icon(Icons.calendar_today, color:Color(0xFF0F5B2E)), title:Text("Term: $currentTerm", style:const TextStyle(fontWeight:FontWeight.bold)), subtitle:Text("Session: $currentSession"), trailing:const Icon(Icons.edit, color:colorsBlueSafe), onTap:() async {
            String term = currentTerm; final sessC = TextEditingController(text: currentSession);
            final ok = await showDialog<bool>(context:context, builder:(ctx)=>AlertDialog(title:const Text("Change Term & Session"), content:Column(mainAxisSize:MainAxisSize.min, children:[DropdownButtonFormField<String>(value:term, items:['1st Term','2nd Term','3rd Term'].map((e)=>DropdownMenuItem(value:e, child:Text(e))).toList(), onChanged:(v)=>term=v!), const SizedBox(height:12), TextField(controller:sessC, decoration:const InputDecoration(labelText:"Session e.g 2025/2026"))]), actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false), child:const Text("Cancel")), ElevatedButton(onPressed:()=>Navigator.pop(ctx,true), child:const Text("Save"))]));
            if(ok==true){ setState((){ currentTerm=term; currentSession=sessC.text.trim(); }); await saveSchoolDataOffline(); }
          }),
          const Divider(),
          const Padding(padding:EdgeInsets.all(16), child:Text("Classes", style:TextStyle(fontSize:18, fontWeight:FontWeight.bold))),
          for(var cl in List.from(schoolClasses)) ListTile(leading:const Icon(Icons.class_, color:colorsBlueSafe), title:Text(cl, style:const TextStyle(fontWeight:FontWeight.bold)), trailing:IconButton(icon:const Icon(Icons.delete, color:Colors.red), onPressed:() async { setState(()=> schoolClasses.remove(cl)); await saveSchoolDataOffline(); })),
          Padding(padding:const EdgeInsets.symmetric(horizontal:16), child:SizedBox(width:double.infinity, child:OutlinedButton.icon(icon:const Icon(Icons.add), label:const Text("ADD NEW CLASS"), onPressed:() async {
            final c = TextEditingController(); final ok = await showDialog<bool>(context:context, builder:(ctx)=>AlertDialog(title:const Text("Add New Class"), content:TextField(controller:c, textCapitalization:TextCapitalization.characters, decoration:const InputDecoration(labelText:"e.g SS3B / JSS1A")), actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false), child:const Text("Cancel")), ElevatedButton(onPressed:()=>Navigator.pop(ctx,true), child:const Text("Save"))]));
            if(ok==true && c.text.trim().isNotEmpty){ final v=c.text.trim().toUpperCase(); if(!schoolClasses.contains(v)){ setState(()=> schoolClasses.add(v)); await saveSchoolDataOffline(); } }
          }))),
          const SizedBox(height:16),
          const Padding(padding:EdgeInsets.all(16), child:Text("Subjects", style:TextStyle(fontSize:18, fontWeight:FontWeight.bold))),
          for(var sb in List.from(schoolSubjects)) ListTile(leading:const Icon(Icons.book, color:colorsBlueSafe), title:Text(sb, style:const TextStyle(fontWeight:FontWeight.bold)), trailing:IconButton(icon:const Icon(Icons.delete, color:Colors.red), onPressed:() async { setState(()=> schoolSubjects.remove(sb)); await saveSchoolDataOffline(); })),
          Padding(padding:const EdgeInsets.symmetric(horizontal:16), child:SizedBox(width:double.infinity, child:OutlinedButton.icon(icon:const Icon(Icons.add), label:const Text("ADD NEW SUBJECT"), onPressed:() async {
            final c = TextEditingController(); final ok = await showDialog<bool>(context:context, builder:(ctx)=>AlertDialog(title:const Text("Add New Subject"), content:TextField(controller:c, textCapitalization:TextCapitalization.words, decoration:const InputDecoration(labelText:"e.g Further Maths")), actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false), child:const Text("Cancel")), ElevatedButton(onPressed:()=>Navigator.pop(ctx,true), child:const Text("Save"))]));
            if(ok==true && c.text.trim().isNotEmpty){ final v=c.text.trim(); if(!schoolSubjects.contains(v)){ setState(()=> schoolSubjects.add(v)); await saveSchoolDataOffline(); } }
          }))),
          const Divider(),
          const Padding(padding:EdgeInsets.all(16), child:Text("AI & OpenRouter Config", style:TextStyle(fontSize:18, fontWeight:FontWeight.bold))),
          ListTile(
            leading: const Icon(Icons.key, color: Colors.amber),
            title: Text("OpenRouter API Key: ${openRouterApiKeyConfig == 'YOUR_OPENROUTER_API_KEY' ? 'Not Configured' : 'Configured ✓'}", style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: const Text("Required for AI Lesson Plan Generation via OpenRouter"),
            trailing: const Icon(Icons.edit, color: colorsBlueSafe),
            onTap: () async {
              final c = TextEditingController(text: openRouterApiKeyConfig == 'YOUR_OPENROUTER_API_KEY' ? '' : openRouterApiKeyConfig);
              final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text("Enter OpenRouter API Key"),
                  content: TextField(
                    controller: c,
                    decoration: const InputDecoration(labelText: "API Key", hintText: "sk-or-v1-..."),
                  ),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text("Cancel")),
                    ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text("Save")),
                  ],
                ),
              );
              if(ok == true && c.text.trim().isNotEmpty){
                setState(() => openRouterApiKeyConfig = c.text.trim());
                await saveSchoolDataOffline();
                if(context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("OpenRouter API Key updated successfully")));
              }
            },
          ),
          const Divider(),
          const Padding(padding:EdgeInsets.all(16), child:Text("ID Card Settings", style:TextStyle(fontSize:18, fontWeight:FontWeight.bold))),
          SwitchListTile(
            secondary: const Icon(Icons.style, color: Colors.indigo),
            title: const Text("Horizontal ID Card Layout", style: TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text("Current: ${schoolIdCardStyle.name.toUpperCase()}"),
            value: schoolIdCardStyle == IdCardStyle.horizontal,
            onChanged: (val) async {
              setState(() {
                schoolIdCardStyle = val ? IdCardStyle.horizontal : IdCardStyle.vertical;
              });
              await saveSchoolDataOffline();
              if(context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("ID Card Style set to ${schoolIdCardStyle.name.toUpperCase()}")));
            },
          ),
          ListTile(leading:const Icon(Icons.badge, color:Colors.teal), title:Text("Valid Till: $idCardValidTill", style:const TextStyle(fontWeight:FontWeight.bold)), subtitle:const Text("Tap to change - Applies to all ID Cards"), trailing:const Icon(Icons.edit, color:colorsBlueSafe), onTap:() async {
            final c = TextEditingController(text:idCardValidTill); final ok = await showDialog<bool>(context:context, builder:(ctx)=>AlertDialog(title:const Text("Set ID Card Valid Till"), content:TextField(controller:c, decoration:const InputDecoration(labelText:"e.g June 2028 / July 2029")), actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false), child:const Text("Cancel")), ElevatedButton(onPressed:()=>Navigator.pop(ctx,true), child:const Text("Save"))]));
            if(ok==true && c.text.isNotEmpty){ setState(()=> idCardValidTill=c.text.trim()); await saveSchoolDataOffline(); }
          }),
          ListTile(
            leading: const Icon(Icons.emergency, color: Colors.red),
            title: Text("Emergency Number: $schoolEmergencyNumber", style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: const Text("This number prints on BACK of every ID Card"),
            trailing: const Icon(Icons.edit, color: colorsBlueSafe),
            onTap: () async {
              final c = TextEditingController(text: schoolEmergencyNumber);
              final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text("Emergency Number for ID Card"),
                  content: TextField(
                    controller: c,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(labelText: "e.g 0803 456 7890", hintText: "0800 000 0000"),
                  ),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text("Cancel")),
                    ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text("Save")),
                  ],
                ),
              );
              if (ok == true && c.text.isNotEmpty) {
                setState(() => schoolEmergencyNumber = c.text.trim());
                await saveSchoolDataOffline();
                if(context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Emergency updated to $schoolEmergencyNumber - Reprint ID Cards to see it")));
              }
            },
          ),
          const Divider(),
          const Padding(padding:EdgeInsets.all(16), child:Text("Teachers", style:TextStyle(fontSize:18, fontWeight:FontWeight.bold))),
          for(var t in List.from(schoolTeachers)) ListTile(
            leading: CircleAvatar(child: Text(getDisplayInitial(t.name))),
            title: Text(t.name, style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text("${t.username} • ${t.assignedClasses.join(', ')} • ${t.assignedSubjects.join(', ')}${t.isClassTeacher ? ' • Class Teacher' : ''}"),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(icon: const Icon(Icons.edit, color: colorsBlueSafe), onPressed: () => _editTeacher(t)),
                IconButton(
                  icon: const Icon(Icons.delete, color: Colors.red), 
                  onPressed: () async {
                    final username = t.username;
                    setState(() => schoolTeachers.remove(t));
                    await saveTeachersOffline();
                    try {
                      await FirebaseFirestore.instance.collection('school_teachers').doc(username).delete();
                    } catch (e) {}
                  },
                ),
              ],
            ),
          ),
          Padding(padding:const EdgeInsets.all(16), child:Column(children:[
            SizedBox(width:double.infinity, child:ElevatedButton.icon(style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0F5B2E)), icon:const Icon(Icons.add, color: Colors.white), label:const Text("ADD NEW TEACHER", style: TextStyle(color: Colors.white)), onPressed:()=>_addTeacher())),
            const SizedBox(height:10),
            SizedBox(width:double.infinity, child:OutlinedButton.icon(icon:const Icon(Icons.lock), label:const Text("CHANGE MY PASSWORD"), onPressed:()=>_changePass())),
            const SizedBox(height:10),
            SizedBox(width:double.infinity, child:OutlinedButton.icon(icon:const Icon(Icons.admin_panel_settings), label:const Text("ADD NEW ADMIN / PRINCIPAL / VP"), onPressed:()=>_addAdmin())),
            const SizedBox(height:20),
            const Text("All changes save immediately. No Save All needed.", style:TextStyle(fontSize:12, color:Colors.black54), textAlign:TextAlign.center),
            const SizedBox(height:16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.grey[200],
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.grey.shade300),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text("About App", style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF0F5B2E))),
                  SizedBox(height: 8),
                  Text("FSTC Jalingo School App v2.0", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                  SizedBox(height: 6),
                  Text("Developed by:\nHabibu Armayau Isah\nDL4ALL Project Manager | NYSC"),
                  SizedBox(height: 6),
                  Text("Support / WhatsApp: 08065395103"),
                  SizedBox(height: 6),
                  Text("© 2026 FSTC Jalingo", style: TextStyle(color: Colors.grey, fontSize: 11)),
                ],
              ),
            ),
          ])),
        ]),
      ),
    ); 
  }
  void _addTeacher() async {
    final nameC = TextEditingController();
    final userC = TextEditingController();
    final passC = TextEditingController();
    List<String> classes = [];
    List<String> subjects = [];
    bool isCT = false;
    await showDialog<bool>(context:context, builder:(ctx)=>StatefulBuilder(builder: (context, setDialogState) {
      return AlertDialog(title:const Text("Add New Teacher"), content:SingleChildScrollView(child:Column(children:[
        TextField(controller:nameC, decoration:const InputDecoration(labelText:"Full Name e.g Mr. Habibu Armaya'u")),
        TextField(controller:userC, decoration:const InputDecoration(labelText:"Username e.g HABIBU")),
        TextField(controller:passC, decoration:const InputDecoration(labelText:"Password")),
        CheckboxListTile(title:const Text("Is Class Teacher?"), value:isCT, onChanged:(v)=>setDialogState(()=>isCT=v!)),
        const Text("Classes:", style:TextStyle(fontWeight:FontWeight.bold)),
        for(var cl in schoolClasses) CheckboxListTile(title:Text(cl), value:classes.contains(cl), onChanged:(v){ setDialogState(()=> v==true ? classes.add(cl) : classes.remove(cl)); }),
        const Text("Subjects:", style:TextStyle(fontWeight:FontWeight.bold)),
        for(var sb in schoolSubjects) CheckboxListTile(title:Text(sb), value:subjects.contains(sb), onChanged:(v){ setDialogState(()=> v==true ? subjects.add(sb) : subjects.remove(sb)); }),
      ])), actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false), child:const Text("Cancel")), ElevatedButton(onPressed:()=>Navigator.pop(ctx,true), child:const Text("Save"))]);
    })).then((ok) async {
      if(ok==true && nameC.text.isNotEmpty){
        setState(()=>schoolTeachers.add(Teacher(name:nameC.text, username:userC.text.toUpperCase(), password:passC.text, assignedClasses:classes, assignedSubjects:subjects, isClassTeacher:isCT)));
        await saveTeachersOffline();
      }
    });
  }
  void _editTeacher(Teacher t) async { 
    final nameC=TextEditingController(text:t.name); 
    final passC=TextEditingController(text:t.password); 
    List<String> classes = List.from(t.assignedClasses);
    List<String> subjects = List.from(t.assignedSubjects);
    bool isCT = t.isClassTeacher;

    final ok=await showDialog<bool>(context:context, builder:(ctx)=>StatefulBuilder(builder: (context, setDialogState) {
      return AlertDialog(
        title:Text("Edit - ${t.name}"), 
        content:SingleChildScrollView(
          child: Column(
            mainAxisSize:MainAxisSize.min, 
            children:[
              TextField(controller:nameC, decoration:const InputDecoration(labelText:"Full Name")), 
              TextField(controller:passC, decoration:const InputDecoration(labelText:"Password")),
              CheckboxListTile(title:const Text("Is Class Teacher?"), value:isCT, onChanged:(v)=>setDialogState(()=>isCT=v!)),
              const SizedBox(height: 8),
              const Text("Assigned Classes:", style:TextStyle(fontWeight:FontWeight.bold)),
              for(var cl in schoolClasses) 
                CheckboxListTile(
                  title:Text(cl), 
                  value:classes.contains(cl), 
                  onChanged:(v){ setDialogState(()=> v==true ? classes.add(cl) : classes.remove(cl)); }
                ),
              const SizedBox(height: 8),
              const Text("Assigned Subjects:", style:TextStyle(fontWeight:FontWeight.bold)),
              for(var sb in schoolSubjects) 
                CheckboxListTile(
                  title:Text(sb), 
                  value:subjects.contains(sb), 
                  onChanged:(v){ setDialogState(()=> v==true ? subjects.add(sb) : subjects.remove(sb)); }
                ),
            ],
          ),
        ), 
        actions:[
          TextButton(onPressed:()=>Navigator.pop(ctx,false), child:const Text("Cancel")), 
          ElevatedButton(onPressed:()=>Navigator.pop(ctx,true), child:const Text("Save"))
        ]
      );
    })); 

    if(ok==true && context.mounted){ 
      setState((){ 
        t.name=nameC.text; 
        t.password=passC.text; 
        t.assignedClasses = classes;
        t.assignedSubjects = subjects;
        t.isClassTeacher = isCT;
      }); 
      await saveTeachersOffline();
    }
  }

  void _changePass() async {
    final oldC = TextEditingController();
    final newC = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Change Admin Password"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: oldC, obscureText: true, decoration: const InputDecoration(labelText: "Old Password")),
            TextField(controller: newC, obscureText: true, decoration: const InputDecoration(labelText: "New Password")),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text("Cancel")),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text("Save")),
        ],
      ),
    );
    if(ok == true && newC.text.trim().isNotEmpty){
      bool success = await changeAdminPassword(oldC.text, newC.text);
      if(mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(success ? "Password changed successfully" : "Failed to change password")),
        );
      }
    }
  }

  void _addAdmin() async {
    final nameC = TextEditingController();
    final userC = TextEditingController();
    final passC = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Add New Admin / Principal / VP"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: nameC, decoration: const InputDecoration(labelText: "Full Name / Title e.g PRINCIPAL JALINGO")),
            TextField(controller: userC, textCapitalization: TextCapitalization.characters, decoration: const InputDecoration(labelText: "Username e.g PRINCIPAL")),
            TextField(controller: passC, decoration: const InputDecoration(labelText: "Password")),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text("Cancel")),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text("Save")),
        ],
      ),
    );
    if(ok == true && userC.text.isNotEmpty && passC.text.isNotEmpty){
      await saveNewAdminToFirebase(userC.text, passC.text, nameC.text);
      if(mounted){
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Admin account created successfully")));
      }
    }
  }
}
