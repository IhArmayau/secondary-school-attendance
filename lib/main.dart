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

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();
  await loadSchoolDataOffline();
  await loadAttendanceOffline();
  await loadTeachersOffline();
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
String idCardValidTill = 'June 2028'; // ADMIN CONTROLS THIS - NOT HARD-CODED

// ===== LOGO FOR PDF =====
pw.MemoryImage? cachedPdfLogo;
Future<pw.MemoryImage?> loadLogoForPdf() async {
  if (cachedPdfLogo != null) return cachedPdfLogo;
  try {
    final data = await rootBundle.load(appLogo);
    cachedPdfLogo = pw.MemoryImage(data.buffer.asUint8List());
    return cachedPdfLogo;
  } catch (e) { return null; }
}
pw.Widget pdfLogoWidget(pw.MemoryImage? logo, double size){
  if (logo == null) return pw.Container(width: size, height: size, decoration: pw.BoxDecoration(shape: pw.BoxShape.circle, border: pw.Border.all(color: PdfColors.green900)), child: pw.Center(child: pw.Text("FSTC", style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: PdfColors.green900))));
  return pw.Container(width: size, height: size, decoration: pw.BoxDecoration(shape: pw.BoxShape.circle, border: pw.Border.all(color: PdfColors.green900)), child: pw.ClipOval(child: pw.Image(logo, width: size, height: size, fit: pw.BoxFit.cover)));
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
  if (isAdminLoggedIn) return schoolClasses;
  if (currentTeacher != null) return currentTeacher!.assignedClasses;
  return schoolClasses;
}
List<String> allowedSubjectsForCurrentUser() {
  if (isAdminLoggedIn) return schoolSubjects;
  if (currentTeacher != null) return currentTeacher!.assignedSubjects;
  return schoolSubjects;
}

const String defaultAdminUser = 'ADMIN';
const String defaultAdminPass = 'admin1234';
String? currentAdminName;
String? currentAdminUsername;
String? currentAdminDocId;
bool isAdminLoggedIn = false;

// ===== PROFESSIONAL PERMISSION RULE =====
bool get isPrincipalLoggedIn => isAdminLoggedIn && (currentAdminName ?? '').toLowerCase().contains('principal');
bool get isAdminViewOnlyForComments => isAdminLoggedIn && !isPrincipalLoggedIn;

Future<bool> checkAdminLogin(String username, String password) async {
  final u = username.trim().toUpperCase();
  final p = password.trim();
  try {
    final snap = await FirebaseFirestore.instance.collection('school_admins').where('username', isEqualTo: u).get();
    if (snap.docs.isNotEmpty) {
      final data = snap.docs.first.data();
      if (data['password'] == p) { currentAdminName = data['name'] ?? u; currentAdminUsername = u; currentAdminDocId = snap.docs.first.id; return true; } else { return false; }
    }
  } catch (e) {}
  if (u == defaultAdminUser && p == defaultAdminPass) { currentAdminName = 'College Admin (Offline)'; currentAdminUsername = u; currentAdminDocId = null; return true; }
  return false;
}
Future<bool> changeAdminPassword(String oldPass, String newPass) async {
  final u = currentAdminUsername ?? defaultAdminUser;
  try {
    if (currentAdminDocId != null) { await FirebaseFirestore.instance.collection('school_admins').doc(currentAdminDocId).update({'password': newPass.trim()}); return true; }
    final snap = await FirebaseFirestore.instance.collection('school_admins').where('username', isEqualTo: u).get();
    if (snap.docs.isNotEmpty) { await FirebaseFirestore.instance.collection('school_admins').doc(snap.docs.first.id).update({'password': newPass.trim()}); currentAdminDocId = snap.docs.first.id; return true; }
    final doc = await FirebaseFirestore.instance.collection('school_admins').add({'username': u, 'password': newPass.trim(), 'name': currentAdminName ?? u, 'createdAt': FieldValue.serverTimestamp()});
    currentAdminDocId = doc.id; return true;
  } catch (e) { return false; }
}
Future<void> saveNewAdminToFirebase(String username, String password, String name) async {
  try { await FirebaseFirestore.instance.collection('school_admins').add({'username': username.trim().toUpperCase(), 'password': password.trim(), 'name': name.trim(), 'createdAt': FieldValue.serverTimestamp()}); } catch (e) {}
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

Map<String, Map<String, List<int>>> resultScores = {};
Map<String, List<String>> attendanceMap = {};
List<Map<String,dynamic>> pendingSyncAttendance = [];

String todayKey(){ final n=DateTime.now(); return "${n.year}-${n.month.toString().padLeft(2,'0')}-${n.day.toString().padLeft(2,'0')}"; }
String todayDisplay(){ final n=DateTime.now(); return "${n.day.toString().padLeft(2,'0')}/${n.month.toString().padLeft(2,'0')}/${n.year}"; }
String gradeFor(int t){ if(t>=70) return 'A'; if(t>=60) return 'B'; if(t>=50) return 'C'; if(t>=40) return 'D'; return 'F'; }
String remarkFor(int t){ if(t>=70) return 'Excellent'; if(t>=60) return 'Very Good'; if(t>=50) return 'Good'; if(t>=40) return 'Fair'; return 'Needs Improvement'; }
String teacherForSubject(String subj){ try{ return schoolTeachers.firstWhere((e)=>e.assignedSubjects.contains(subj)).name; }catch(e){ return "No Teacher Assigned"; } }
String positionSuffix(int pos){ if(pos==1) return "1st"; if(pos==2) return "2nd"; if(pos==3) return "3rd"; return "${pos}th"; }
// ADMIN CONTROLS VALID TILL - NOT HARD-CODED
String expiryForStudent(Student s){ return idCardValidTill; }
int totalForStudent(String adm){ final m=resultScores[adm]??{}; int t=0; m.forEach((k,v){ t+=v[0]+v[1]; }); return t; }
double avgForStudent(String adm){ final m=resultScores[adm]??{}; if(m.isEmpty) return 0; return totalForStudent(adm)/m.length; }
int positionForStudent(Student s){
  final classmates=schoolStudents.where((e)=>e.studentClass==s.studentClass).toList();
  List<Map<String,dynamic>> ranked=[]; for(var c in classmates){ ranked.add({'student':c,'total':totalForStudent(c.admissionNo)}); }
  ranked.sort((a,b)=>(b['total'] as int).compareTo(a['total'] as int));
  return ranked.indexWhere((e)=>(e['student'] as Student).admissionNo==s.admissionNo)+1;
}
int totalInClass(String cls)=>schoolStudents.where((s)=>s.studentClass==cls).length;
String formatPhoneForWhatsApp(String raw){ String p=raw.replaceAll(RegExp(r'[^0-9]'),''); if(p.startsWith('0')) p='234'+p.substring(1); if(p.startsWith('+234')) p=p.substring(1); return p; }
String whatsappMessageForStudent(Student s){
  final total=totalForStudent(s.admissionNo); final avg=avgForStudent(s.admissionNo).toStringAsFixed(1); final pos=positionSuffix(positionForStudent(s)); final count=totalInClass(s.studentClass); final remark=s.teacherRemark.isEmpty? remarkFor(avgForStudent(s.admissionNo).round()) : s.teacherRemark;
  return "Hello, this is FSTC Jalingo.\n\nReport Sheet for ${s.name} (${s.studentClass})\n$currentTerm - $currentSession\n\nTotal: $total | Average: $avg | Position: $pos out of $count\n\nClass Teacher Comment: ${s.classTeacherComment}\nPrincipal Comment: ${s.principalComment}\n\nPlease sign and return. Thank you.\nFSTC Jalingo";
}

// ===== REPORT SHEET - NO PARENT PHONE (PRIVACY) =====
pw.Page buildReportSheetPage(Student s, [pw.MemoryImage? logo]){
  final scores=resultScores[s.admissionNo]??{}; final total=totalForStudent(s.admissionNo); final avg=avgForStudent(s.admissionNo); final pos=positionForStudent(s); final totalStudents=totalInClass(s.studentClass);
  return pw.Page(pageFormat:PdfPageFormat.a4, margin:const pw.EdgeInsets.all(20), build:(context){
    return pw.Column(crossAxisAlignment:pw.CrossAxisAlignment.start, children:[
      pw.Center(child: pdfLogoWidget(logo, 60)),
      pw.SizedBox(height: 6),
      pw.Center(child:pw.Text(schoolNameCaps, style:pw.TextStyle(fontSize:15,fontWeight:pw.FontWeight.bold,color:PdfColors.green900))),
      pw.Center(child:pw.Text(schoolAddress, style:const pw.TextStyle(fontSize:10,color:PdfColors.grey700))),
      pw.Divider(thickness:2,color:PdfColors.green900),
      pw.Center(child:pw.Text("$currentTerm REPORT SHEET - $currentSession", style:pw.TextStyle(fontSize:13,fontWeight:pw.FontWeight.bold))),
      pw.SizedBox(height:10),
      pw.Text("Name: ${s.name}"), pw.Text("Admission No: ${s.admissionNo}"), pw.Text("Class: ${s.studentClass}"), pw.Text("Gender: ${s.gender}"), pw.Text("No. in Class: $totalStudents"),
      pw.SizedBox(height:8), pw.Text("Total: $total"), pw.Text("Average: ${avg.toStringAsFixed(1)}"), pw.Text("Position: ${positionSuffix(pos)} / $totalStudents"),
      pw.SizedBox(height:8),
      pw.Table(border:pw.TableBorder.all(color:PdfColors.grey400), children:[
        pw.TableRow(children:[pw.Text("Subject"),pw.Text("CA"),pw.Text("Exam"),pw.Text("Total"),pw.Text("Grade"),pw.Text("Remark")]),
        for(var subj in schoolSubjects) pw.TableRow(children:[pw.Text(subj),pw.Text(scores.containsKey(subj)?"${scores[subj]![0]}":"-"),pw.Text(scores.containsKey(subj)?"${scores[subj]![1]}":"-"),pw.Text(scores.containsKey(subj)?"${scores[subj]![0]+scores[subj]![1]}":"No Score"),pw.Text(scores.containsKey(subj)?gradeFor(scores[subj]![0]+scores[subj]![1]):"-"),pw.Text(scores.containsKey(subj)?remarkFor(scores[subj]![0]+scores[subj]![1]):"-")]),
      ]),
      pw.SizedBox(height:12),
      pw.Text("Class Teacher's Comment:", style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11)),
      pw.SizedBox(height: 2),
      pw.Text(s.classTeacherComment.isEmpty ? "________________________________________________________________________" : s.classTeacherComment, style: const pw.TextStyle(fontSize: 11)),
      pw.SizedBox(height: 2),
      if(s.classTeacherComment.isEmpty) pw.Text("________________________________________________________________________", style: const pw.TextStyle(fontSize: 11)),
      pw.SizedBox(height: 8),
      pw.Text("Principal's Comment:", style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11)),
      pw.SizedBox(height: 2),
      pw.Text(s.principalComment.isEmpty ? "________________________________________________________________________" : s.principalComment, style: const pw.TextStyle(fontSize: 11)),
      pw.SizedBox(height: 2),
      if(s.principalComment.isEmpty) pw.Text("________________________________________________________________________", style: const pw.TextStyle(fontSize: 11)),
      pw.SizedBox(height: 8),
      pw.Text("Next Term Begins: __________________    Fees Paid: __________________"),
      pw.SizedBox(height:14),
      pw.Row(mainAxisAlignment:pw.MainAxisAlignment.spaceBetween, children:[pw.Text("Class Teacher Sign: __________"), pw.Text("Principal Sign: __________")]),
    ]);
  });
}
Future<File> makeReportPdfFile(Student s) async {
  final logo = await loadLogoForPdf();
  final pdf=pw.Document(); pdf.addPage(buildReportSheetPage(s, logo)); final bytes=await pdf.save(); final dir=await getTemporaryDirectory(); final safeName=s.name.replaceAll(' ','_'); final f=File('${dir.path}/Report_${safeName}_${s.studentClass}.pdf'); await f.writeAsBytes(bytes); return f;
}
Future<void> shareReportToParentWhatsApp(Student s) async {
  if(s.parentPhone.isEmpty) throw Exception("No parent phone"); final file=await makeReportPdfFile(s); final message=whatsappMessageForStudent(s); await Share.shareXFiles([XFile(file.path)], text:message, subject:"Report Sheet - ${s.name}");
}
Future<void> openParentWhatsAppChat(Student s) async {
  if(s.parentPhone.isEmpty) return; final waPhone=formatPhoneForWhatsApp(s.parentPhone); final message=whatsappMessageForStudent(s); final waUrl=Uri.parse("https://wa.me/$waPhone?text=${Uri.encodeComponent(message)}"); if(await canLaunchUrl(waUrl)){ await launchUrl(waUrl, mode:LaunchMode.externalApplication); }
}
Future<void> shareAllReportsToParents(String cls, BuildContext context) async {
  final students=schoolStudents.where((s)=>s.studentClass==cls).toList();
  for(var s in students){ if(s.parentPhone.isEmpty) continue; ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text("Now sending: ${s.name}"))); await shareReportToParentWhatsApp(s); await Future.delayed(const Duration(seconds:1)); }
}
Widget scoreText(List<int>? existing){
  if(existing==null) return const Text("NO SCORE YET", style:TextStyle(fontWeight:FontWeight.bold,color:Colors.red,fontSize:12));
  final total=existing[0]+existing[1]; return Text("$total - ${gradeFor(total)}", style:const TextStyle(fontWeight:FontWeight.bold));
}
Future<void> printOneStudentReport(Student s) async { final logo=await loadLogoForPdf(); final pdf=pw.Document(); pdf.addPage(buildReportSheetPage(s, logo)); await Printing.layoutPdf(onLayout:(format) async=>pdf.save()); }
Future<void> printAllStudentsInClass(String cls) async {
  final logo=await loadLogoForPdf();
  final pdf=pw.Document(); final students=schoolStudents.where((s)=>s.studentClass==cls).toList(); students.sort((a,b)=>totalForStudent(b.admissionNo).compareTo(totalForStudent(a.admissionNo))); for(var s in students){ pdf.addPage(buildReportSheetPage(s, logo)); } await Printing.layoutPdf(onLayout:(format) async=>pdf.save());
}
Future<void> shareOneStudentPdf(Student s) async { final file=await makeReportPdfFile(s); await Share.shareXFiles([XFile(file.path)], text:whatsappMessageForStudent(s)); }

// ===== ID CARD - PVC SIZE, VALID TILL FROM ADMIN =====
pw.Widget buildIdCardFront(Student s, [pw.MemoryImage? logo]){
  return pw.Container(width: 243, height: 153, padding: const pw.EdgeInsets.all(8), decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.green900, width: 1.5), borderRadius: pw.BorderRadius.circular(8), color: PdfColors.white),
    child: pw.Column(children:[
      pw.Row(children:[
        pdfLogoWidget(logo, 28),
        pw.SizedBox(width: 6),
        pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children:[
          pw.Text("FSTC JALINGO", style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: PdfColors.green900)),
          pw.Text("FEDERAL SCIENCE AND TECHNICAL COLLEGE", style: const pw.TextStyle(fontSize: 5.5, color: PdfColors.grey700)),
        ])),
      ]),
      pw.Divider(color: PdfColors.green900, thickness: 1),
      pw.Row(children:[
        pw.Container(width: 38, height: 38, decoration: pw.BoxDecoration(shape: pw.BoxShape.circle, border: pw.Border.all(color: PdfColors.green900)), child: pw.Center(child: pw.Text(getDisplayInitial(s.name), style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold, color: PdfColors.green900)))),
        pw.SizedBox(width: 8),
        pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children:[
          pw.Text(s.name, style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
          pw.Text(s.admissionNo, style: const pw.TextStyle(fontSize: 7)),
          pw.Text("Class: ${s.studentClass}  |  ${s.gender}", style: const pw.TextStyle(fontSize: 7)),
          pw.Text("Valid Till: ${expiryForStudent(s)}", style: pw.TextStyle(fontSize: 7, fontWeight: pw.FontWeight.bold, color: PdfColors.red900)),
        ])),
      ]),
      pw.SizedBox(height: 6),
      pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children:[
        pw.Text("Principal Sign: ________", style: const pw.TextStyle(fontSize: 6)),
        pw.Text("Session: $currentSession", style: const pw.TextStyle(fontSize: 6)),
      ]),
    ]));
}
pw.Widget buildIdCardBack(Student s, [pw.MemoryImage? logo]){
  return pw.Container(width: 243, height: 153, padding: const pw.EdgeInsets.all(8), decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.green900, width: 1.5), borderRadius: pw.BorderRadius.circular(8), color: PdfColors.white),
    child: pw.Row(children:[
      pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children:[
        pw.Text("SCAN FOR ATTENDANCE", style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: PdfColors.green900)),
        pw.SizedBox(height: 4),
        pw.Text("1. Wear always", style: const pw.TextStyle(fontSize: 7)),
        pw.Text("2. If lost, report to Admin", style: const pw.TextStyle(fontSize: 7)),
        pw.Text("3. Not transferable", style: const pw.TextStyle(fontSize: 7)),
        pw.SizedBox(height: 6),
        pw.Text("Emergency: 0803 456 7890", style: const pw.TextStyle(fontSize: 7)),
        pw.Text("FSTC Jalingo", style: const pw.TextStyle(fontSize: 7)),
      ])),
      pw.BarcodeWidget(barcode: pw.Barcode.qrCode(), data: s.admissionNo, width: 70, height: 70),
    ]));
}
pw.Page buildIdCardPdfPage(Student s, [pw.MemoryImage? logo]){ return pw.Page(pageFormat: const PdfPageFormat(85.6 * PdfPageFormat.mm, 53.98 * PdfPageFormat.mm), margin: pw.EdgeInsets.zero, build: (ctx)=> buildIdCardFront(s, logo)); }
pw.Page buildIdCardBackPdfPage(Student s, [pw.MemoryImage? logo]){ return pw.Page(pageFormat: const PdfPageFormat(85.6 * PdfPageFormat.mm, 53.98 * PdfPageFormat.mm), margin: pw.EdgeInsets.zero, build: (ctx)=> buildIdCardBack(s, logo)); }
Future<void> printOneIdCard(Student s) async { final logo=await loadLogoForPdf(); final pdf = pw.Document(); pdf.addPage(buildIdCardPdfPage(s, logo)); pdf.addPage(buildIdCardBackPdfPage(s, logo)); await Printing.layoutPdf(onLayout: (f) async => pdf.save(), name: "ID_${s.name}"); }
Future<void> shareOneIdCardPdf(Student s) async { final logo=await loadLogoForPdf(); final pdf = pw.Document(); pdf.addPage(buildIdCardPdfPage(s, logo)); pdf.addPage(buildIdCardBackPdfPage(s, logo)); final bytes = await pdf.save(); final dir = await getTemporaryDirectory(); final f = File('${dir.path}/ID_${s.name.replaceAll(' ','_')}.pdf'); await f.writeAsBytes(bytes); await Share.shareXFiles([XFile(f.path)], text: "ID Card - ${s.name} - ${s.admissionNo}"); }
Future<void> printAllIdCardsInClass(String cls) async {
  final logo=await loadLogoForPdf();
  final pdf = pw.Document(); final students = schoolStudents.where((s)=> cls=='All' ? true : s.studentClass==cls).toList();
  for(var st in students){ pdf.addPage(buildIdCardPdfPage(st, logo)); pdf.addPage(buildIdCardBackPdfPage(st, logo)); }
  await Printing.layoutPdf(onLayout: (f) async => pdf.save(), name: "ID_Cards_$cls");
}
Future<void> shareAllIdCardsPdf(String cls) async {
  final logo=await loadLogoForPdf();
  final pdf = pw.Document(); final students = schoolStudents.where((s)=> cls=='All' ? true : s.studentClass==cls).toList();
  for(var st in students){ pdf.addPage(buildIdCardPdfPage(st, logo)); pdf.addPage(buildIdCardBackPdfPage(st, logo)); }
  final bytes = await pdf.save(); final dir = await getTemporaryDirectory(); final f = File('${dir.path}/ID_Cards_$cls.pdf'); await f.writeAsBytes(bytes); await Share.shareXFiles([XFile(f.path)], text: "ID Cards - $cls");
}
Future<File> exportResultsToExcel(String cls) async {
  var excel=Excel.createExcel(); Sheet sheet=excel['Results $cls'];
  sheet.appendRow([TextCellValue('Name'),TextCellValue('Admission'),TextCellValue('Class'),TextCellValue('Total'),TextCellValue('Average'),TextCellValue('Position')]);
  final students=schoolStudents.where((s)=>s.studentClass==cls).toList();
  for(var s in students){ sheet.appendRow([TextCellValue(s.name),TextCellValue(s.admissionNo),TextCellValue(s.studentClass),IntCellValue(totalForStudent(s.admissionNo)),DoubleCellValue(avgForStudent(s.admissionNo)),TextCellValue(positionSuffix(positionForStudent(s)))]); }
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
  await p.setStringList('schoolClasses', schoolClasses); await p.setStringList('schoolSubjects', schoolSubjects); await p.setString('schoolTerm', currentTerm); await p.setString('schoolSession', currentSession);
  await p.setString('idCardValidTill', idCardValidTill);
  await p.setString('idCardStyle', schoolIdCardStyle==IdCardStyle.vertical?'vertical':'horizontal');
  await p.setStringList('schoolStudents', schoolStudents.map((s)=>jsonEncode({'name':s.name,'adm':s.admissionNo,'cls':s.studentClass,'gender':s.gender,'phone':s.parentPhone,'note':s.teacherNote,'remark':s.teacherRemark,'photo':s.photoPath,'ctComment':s.classTeacherComment,'prComment':s.principalComment})).toList());
  await p.setString('resultScores', jsonEncode(resultScores));
}
Future<void> loadSchoolDataOffline() async {
  final p=await SharedPreferences.getInstance();
  final c=p.getStringList('schoolClasses'); if(c!=null&&c.isNotEmpty) schoolClasses=c;
  final s=p.getStringList('schoolSubjects'); if(s!=null&&s.isNotEmpty) schoolSubjects=s;
  currentTerm=p.getString('schoolTerm')??currentTerm; currentSession=p.getString('schoolSession')??currentSession;
  idCardValidTill=p.getString('idCardValidTill')??'June 2028';
  if(p.getString('idCardStyle')=='horizontal') schoolIdCardStyle=IdCardStyle.horizontal;
  final stu=p.getStringList('schoolStudents');
  if(stu!=null&&stu.isNotEmpty){ schoolStudents=stu.map((e){ final m=jsonDecode(e); return Student(name:m['name'],admissionNo:m['adm'],studentClass:m['cls'],gender:m['gender']??'Male',parentPhone:m['phone']??'',teacherNote:m['note']??'',teacherRemark:m['remark']??'',photoPath:m['photo'],classTeacherComment:m['ctComment']??'',principalComment:m['prComment']??''); }).toList(); }
  final res=p.getString('resultScores'); if(res!=null&&res.isNotEmpty){ try{ final d=jsonDecode(res) as Map<String,dynamic>; resultScores=d.map((k,v){ final inner=(v as Map<String,dynamic>).map((sk,sv)=>MapEntry(sk,List<int>.from(sv))); return MapEntry(k,inner); }); }catch(e){} }
}
Future<void> saveAttendanceOffline() async { final p=await SharedPreferences.getInstance(); await p.setString('attendanceMap', jsonEncode(attendanceMap)); await p.setStringList('pendingSync', pendingSyncAttendance.map((e)=>jsonEncode(e)).toList()); }
Future<void> loadAttendanceOffline() async {
  final p=await SharedPreferences.getInstance(); final a=p.getString('attendanceMap'); if(a!=null&&a.isNotEmpty){ try{ final d=jsonDecode(a) as Map<String,dynamic>; attendanceMap=d.map((k,v)=>MapEntry(k,List<String>.from(v))); }catch(e){} }
  final pen=p.getStringList('pendingSync'); if(pen!=null){ pendingSyncAttendance=pen.map((e)=>Map<String,dynamic>.from(jsonDecode(e))).toList(); }
}
Future<int> syncAttendanceToFirebase() async {
  if(pendingSyncAttendance.isEmpty) return 0; int synced=0;
  try{ for(var item in List.from(pendingSyncAttendance)){ final docId="${item['date']}_${item['class']}_${item['adm']}".replaceAll('/','-'); await FirebaseFirestore.instance.collection('school_attendance').doc(docId).set({...item,'timestamp':FieldValue.serverTimestamp()}); pendingSyncAttendance.remove(item); synced++; } await saveAttendanceOffline(); }catch(e){} return synced;
}
Future<void> loadAttendanceFromFirebase(String dateKey, String cls) async {
  try{ final snap=await FirebaseFirestore.instance.collection('school_attendance').where('date',isEqualTo:dateKey).where('class',isEqualTo:cls).get(); final key="${dateKey}_$cls"; attendanceMap[key]=snap.docs.map((d)=>d.data()['adm'] as String).toList(); await saveAttendanceOffline(); }catch(e){}
}
class SchoolApp extends StatelessWidget { const SchoolApp({super.key}); @override Widget build(BuildContext context){ return MaterialApp(title:'FSTC Jalingo - College App', debugShowCheckedModeBanner:false, theme:ThemeData(colorScheme:ColorScheme.fromSeed(seedColor:Colors.green), useMaterial3:true), home:const HomeScreen()); } }

class HomeScreen extends StatefulWidget { const HomeScreen({super.key}); @override State<HomeScreen> createState()=>_HomeScreenState(); }
class _HomeScreenState extends State<HomeScreen>{
  @override void initState(){ super.initState(); _trySync(); }
  void _trySync() async { final s=await syncAttendanceToFirebase(); if(s>0&&mounted) setState((){}); }
  void _logout(){ setState((){ currentTeacher=null; isAdminLoggedIn=false; currentAdminName=null; currentAdminUsername=null; currentAdminDocId=null; }); }
  Widget _loginBtn({required IconData icon, required String label, required String sub, required Color color, required Widget screen}){
    return SizedBox(width:double.infinity,height:62, child:ElevatedButton.icon(icon:Icon(icon, size:26), label:Column(crossAxisAlignment:CrossAxisAlignment.start, mainAxisSize:MainAxisSize.min, children:[Text(label, style:const TextStyle(fontWeight:FontWeight.bold, fontSize:16)), Text(sub, style:const TextStyle(fontSize:11, color:Colors.white70))]), style:ElevatedButton.styleFrom(backgroundColor:color, foregroundColor:Colors.white, shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(12)), alignment:Alignment.centerLeft, padding:const EdgeInsets.symmetric(horizontal:20)), onPressed:() async{ await Navigator.push(context, MaterialPageRoute(builder:(_)=>screen)); setState((){}); }));
  }
  Widget _gridCard({required IconData icon, required String label, required String sub, required Color color, required Widget screen}){
    return InkWell(onTap:() async{ await Navigator.push(context, MaterialPageRoute(builder:(_)=>screen)); setState((){}); }, child:Container(padding:const EdgeInsets.all(14), decoration:BoxDecoration(color:Colors.white, borderRadius:BorderRadius.circular(14), border:Border.all(color:Colors.grey.shade200), boxShadow:[BoxShadow(color:Colors.black.withOpacity(0.04), blurRadius:6, offset:const Offset(0,2))]), child:Column(crossAxisAlignment:CrossAxisAlignment.start, children:[ Container(padding:const EdgeInsets.all(10), decoration:BoxDecoration(color:color.withOpacity(0.12), borderRadius:BorderRadius.circular(10)), child:Icon(icon, color:color, size:26)), const SizedBox(height:10), Text(label, style:const TextStyle(fontWeight:FontWeight.bold, fontSize:15)), const SizedBox(height:2), Text(sub, style:const TextStyle(fontSize:11, color:Colors.black54)) ])));
  }
  Widget _statCard(String title, String value, Color color){
    return Expanded(child:Container(padding:const EdgeInsets.all(12), decoration:BoxDecoration(color:Colors.white, borderRadius:BorderRadius.circular(12), border:Border.all(color:Colors.grey.shade200)), child:Column(children:[ Text(value, style:TextStyle(fontSize:20, fontWeight:FontWeight.w900, color:color)), const SizedBox(height:2), Text(title, style:const TextStyle(fontSize:11, color:Colors.black54), textAlign:TextAlign.center) ])));
  }
  @override Widget build(BuildContext context){
    final bool loggedIn = isAdminLoggedIn || currentTeacher != null;
    final bool isAdmin = isAdminLoggedIn;
    final filteredStudents = adminDashboardFilter=='All' ? schoolStudents : schoolStudents.where((s)=>s.studentClass==adminDashboardFilter).toList();
    final todayPresent = adminDashboardFilter=='All' ? (attendanceMap[todayKey()+'_SS1A']?.length ?? 0) : (attendanceMap["${todayKey()}_$adminDashboardFilter"]?.length ?? 0);
    return Scaffold(backgroundColor:const Color(0xFFF7FBF7),
      body:SafeArea(child:SingleChildScrollView(padding:const EdgeInsets.all(20), child:Column(children:[
        Row(mainAxisAlignment:MainAxisAlignment.end, children:[IconButton(icon:const Icon(Icons.info_outline,color:Colors.green), onPressed:()=>Navigator.push(context, MaterialPageRoute(builder:(_)=>const AboutScreen())))]),
        Container(width:110,height:110,padding:const EdgeInsets.all(6), decoration:BoxDecoration(color:Colors.white, shape:BoxShape.circle, border:Border.all(color:Colors.green.shade200,width:2), boxShadow:[BoxShadow(color:Colors.green.withOpacity(0.15), blurRadius:10)]), child:ClipOval(child:Image.asset(appLogo, width:100,height:100, fit:BoxFit.cover))),
        const SizedBox(height:14), const Text("FSTC JALINGO", style:TextStyle(fontSize:30,fontWeight:FontWeight.w900,color:Colors.green, letterSpacing:1.2)), Text(schoolName, textAlign:TextAlign.center, style:const TextStyle(fontSize:13,color:Colors.black54, fontWeight:FontWeight.w500)), const SizedBox(height:4), const Text("Jalingo - Taraba State", style:TextStyle(fontSize:12,color:Colors.black45, fontWeight:FontWeight.w600)),
        const SizedBox(height:14),
        Container(padding:const EdgeInsets.symmetric(horizontal:14,vertical:7), decoration:BoxDecoration(color:Colors.green, borderRadius:BorderRadius.circular(20)), child:Text(loggedIn ? (isAdmin ? "ADMIN DASHBOARD" : "TEACHER DASHBOARD") : "WELCOME TO COLLEGE PORTAL", style:const TextStyle(color:Colors.white,fontWeight:FontWeight.bold, fontSize:12))),
        const SizedBox(height:16),
        if(isAdminLoggedIn) Container(width:double.infinity,padding:const EdgeInsets.all(12), decoration:BoxDecoration(color:Colors.white,borderRadius:BorderRadius.circular(12), border:Border.all(color:Colors.grey.shade200)), child:Row(children:[const Icon(Icons.admin_panel_settings, color:Colors.grey), const SizedBox(width:8), Expanded(child:Text("Admin: ${currentAdminName ?? 'Admin'}", style:const TextStyle(fontWeight:FontWeight.bold))), TextButton(onPressed:_logout, child:const Text("LOGOUT"))])),
        if(currentTeacher!=null) Container(width:double.infinity,padding:const EdgeInsets.all(12), decoration:BoxDecoration(color:Colors.blue.shade50,borderRadius:BorderRadius.circular(12)), child:Column(crossAxisAlignment:CrossAxisAlignment.start, children:[Text("Welcome, ${currentTeacher!.name}", style:const TextStyle(fontWeight:FontWeight.w900,color:Colors.blue)), Text("Classes: ${currentTeacher!.assignedClasses.join(', ')}  •  Subjects: ${currentTeacher!.assignedSubjects.join(', ')}"), TextButton(onPressed:_logout, child:const Text("LOGOUT"))])),
        if(pendingSyncAttendance.isNotEmpty) Container(width:double.infinity,margin:const EdgeInsets.only(top:8),padding:const EdgeInsets.all(12), decoration:BoxDecoration(color:Colors.amber.shade50,borderRadius:BorderRadius.circular(10)), child:Row(children:[const Icon(Icons.cloud_off,color:Colors.orange), const SizedBox(width:8), Expanded(child:Text("${pendingSyncAttendance.length} waiting to sync", style:const TextStyle(fontWeight:FontWeight.bold))), TextButton(onPressed:() async{ final s=await syncAttendanceToFirebase(); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(s>0?"$s synced!":"No internet yet"))); setState((){}); }, child:const Text("SYNC NOW"))])),
        if(!loggedIn) ...[
          const SizedBox(height:8),
          Container(width:double.infinity, padding:const EdgeInsets.all(18), decoration:BoxDecoration(color:Colors.white, borderRadius:BorderRadius.circular(16), border:Border.all(color:Colors.grey.shade200), boxShadow:[BoxShadow(color:Colors.black.withOpacity(0.05), blurRadius:10)]), child:Column(children:[
            const Text("Welcome Back", style:TextStyle(fontSize:20, fontWeight:FontWeight.w900)),
            const SizedBox(height:4), const Text("Please login to continue", style:TextStyle(color:Colors.black54, fontSize:13)),
            const SizedBox(height:18),
            _loginBtn(icon:Icons.admin_panel_settings,label:"ADMIN LOGIN",sub:"Manage college, teachers & students",color:Colors.green.shade800,screen:const AdminLoginScreen()),
            const SizedBox(height:12),
            _loginBtn(icon:Icons.school,label:"TEACHER LOGIN",sub:"Attendance, results & my classes",color:Colors.green,screen:const LoginScreen()),
          ])),
          const SizedBox(height:18),
          Container(padding:const EdgeInsets.symmetric(horizontal:14, vertical:10), decoration:BoxDecoration(color:Colors.green.shade50, borderRadius:BorderRadius.circular(10)), child:Row(mainAxisAlignment:MainAxisAlignment.center, children:[ const Icon(Icons.calendar_today, size:16, color:Colors.green), const SizedBox(width:6), Text("$currentTerm  •  $currentSession", style:const TextStyle(fontWeight:FontWeight.bold, color:Colors.green)) ])),
        ],
        if(isAdmin) ...[
          const SizedBox(height:8),
          Row(children:[ Expanded(child:DropdownButtonFormField<String>(value:adminDashboardFilter, decoration:const InputDecoration(labelText:"Filter Dashboard by Class", border:OutlineInputBorder(), contentPadding:EdgeInsets.symmetric(horizontal:12, vertical:8)), items:['All',...schoolClasses].map((c)=>DropdownMenuItem(value:c, child:Text(c=='All'?'All Classes':c))).toList(), onChanged:(v)=>setState(()=>adminDashboardFilter=v!))), const SizedBox(width:8), Expanded(child:DropdownButtonFormField<String>(value:currentTerm, decoration:const InputDecoration(labelText:"Term", border:OutlineInputBorder(), contentPadding:EdgeInsets.symmetric(horizontal:12, vertical:8)), items:['1st Term','2nd Term','3rd Term'].map((e)=>DropdownMenuItem(value:e, child:Text(e))).toList(), onChanged:(v) async{ setState(()=>currentTerm=v!); await saveSchoolDataOffline(); })) ]),
          const SizedBox(height:12),
          Row(children:[ _statCard("Students\n${adminDashboardFilter=='All'?'All':adminDashboardFilter}", "${filteredStudents.length}", Colors.blue), const SizedBox(width:8), _statCard("Teachers", "${schoolTeachers.length}", Colors.purple), const SizedBox(width:8), _statCard("Present\nToday", "$todayPresent", Colors.green) ]),
          const SizedBox(height:14),
          GridView.count(crossAxisCount:2, shrinkWrap:true, physics:const NeverScrollableScrollPhysics(), crossAxisSpacing:10, mainAxisSpacing:10, childAspectRatio:1.25, children:[
            _gridCard(icon:Icons.people, label:"Students", sub: adminDashboardFilter=='All'?"All classes":"Class $adminDashboardFilter", color:Colors.blue, screen:const StudentsScreen()),
            _gridCard(icon:Icons.check_circle, label:"Attendance", sub:"Mark today", color:Colors.orange, screen:const AttendanceScreen()),
            _gridCard(icon:Icons.grade, label:"Results", sub:"Scores & reports", color:Colors.purple, screen:const ResultsScreen()),
            _gridCard(icon:Icons.badge, label:"ID Cards", sub:"Print & share", color:Colors.teal, screen:const IdCardScreen()),
            _gridCard(icon:Icons.qr_code_scanner, label:"Scan ID", sub:"QR Attendance", color:Colors.redAccent, screen:const QrScanScreen()),
            _gridCard(icon:Icons.settings, label:"Settings", sub:"Admin only", color:Colors.grey, screen:const AdminScreen()),
          ]),
        ],
        if(currentTeacher != null && !isAdmin) ...[
          GridView.count(crossAxisCount:2, shrinkWrap:true, physics:const NeverScrollableScrollPhysics(), crossAxisSpacing:10, mainAxisSpacing:10, childAspectRatio:1.25, children:[
            _gridCard(icon:Icons.people, label:"My Students", sub:currentTeacher!.assignedClasses.join(', '), color:Colors.blue, screen:const StudentsScreen()),
            _gridCard(icon:Icons.check_circle, label:"Attendance", sub:"My classes", color:Colors.orange, screen:const AttendanceScreen()),
            _gridCard(icon:Icons.grade, label:"Results", sub:currentTeacher!.assignedSubjects.join(', '), color:Colors.purple, screen:const ResultsScreen()),
            _gridCard(icon:Icons.qr_code_scanner, label:"Scan ID", sub:"QR Attendance", color:Colors.redAccent, screen:const QrScanScreen()),
          ]),
        ],
        const SizedBox(height:24),
        const Divider(),
        const Text("FSTC Jalingo  •  Jalingo - Taraba State", style:TextStyle(color:Colors.black45,fontSize:11, fontWeight:FontWeight.w600)),
        Text("$currentTerm - $currentSession", style:const TextStyle(color:Colors.black45,fontSize:11)),
      ]))));
  }
}

class LoginScreen extends StatefulWidget { const LoginScreen({super.key}); @override State<LoginScreen> createState()=>_LoginScreenState(); }
class _LoginScreenState extends State<LoginScreen>{
  final userC=TextEditingController(); final passC=TextEditingController(); bool showPass=false; bool loading=false;
  @override Widget build(BuildContext context){ return Scaffold(backgroundColor:const Color(0xFFF7FBF7), appBar:AppBar(backgroundColor:Colors.white, elevation:0, title:const Text("Teacher Login", style:TextStyle(fontWeight:FontWeight.bold)), foregroundColor:Colors.black),
    body:SingleChildScrollView(padding:const EdgeInsets.all(20), child:Column(children:[
      const SizedBox(height:10),
      Container(width:90,height:90,padding:const EdgeInsets.all(5), decoration:BoxDecoration(color:Colors.white, shape:BoxShape.circle, border:Border.all(color:Colors.green.shade200,width:2)), child:ClipOval(child:Image.asset(appLogo, fit:BoxFit.cover))),
      const SizedBox(height:12), const Text("FSTC JALINGO", style:TextStyle(fontSize:22,fontWeight:FontWeight.w900,color:Colors.green)), Text(schoolName, textAlign:TextAlign.center, style:const TextStyle(fontSize:12,color:Colors.black54)), const Text("Jalingo - Taraba State", style:TextStyle(fontSize:11,color:Colors.black45, fontWeight:FontWeight.w600)),
      const SizedBox(height:20),
      Container(width:double.infinity, padding:const EdgeInsets.all(20), decoration:BoxDecoration(color:Colors.white, borderRadius:BorderRadius.circular(16), border:Border.all(color:Colors.grey.shade200), boxShadow:[BoxShadow(color:Colors.black.withOpacity(0.05), blurRadius:10)]), child:Column(children:[
        const Text("Welcome Back, Teacher", style:TextStyle(fontSize:19, fontWeight:FontWeight.w900)), const SizedBox(height:4), const Text("Login to manage your classes", style:TextStyle(color:Colors.black54, fontSize:13)), const SizedBox(height:18),
        TextField(controller:userC, textCapitalization:TextCapitalization.characters, decoration:const InputDecoration(labelText:"Username", hintText:"e.g HABIBU", border:OutlineInputBorder(), prefixIcon:Icon(Icons.person), contentPadding:EdgeInsets.symmetric(horizontal:14, vertical:14))), const SizedBox(height:12),
        TextField(controller:passC, obscureText:!showPass, decoration:InputDecoration(labelText:"Password", border:const OutlineInputBorder(), prefixIcon:const Icon(Icons.lock), suffixIcon:IconButton(icon:Icon(showPass?Icons.visibility_off:Icons.visibility), onPressed:()=>setState(()=>showPass=!showPass)), contentPadding:const EdgeInsets.symmetric(horizontal:14, vertical:14))), const SizedBox(height:18),
        SizedBox(width:double.infinity,height:52, child:ElevatedButton(style:ElevatedButton.styleFrom(backgroundColor:Colors.green, foregroundColor:Colors.white, shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(12))), onPressed:() async{
          if(userC.text.trim().isEmpty || passC.text.trim().isEmpty){ ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text("Enter username and password"))); return; }
          setState(()=>loading=true);
          final u=userC.text.trim().toUpperCase(); final p=passC.text.trim();
          bool found=false;
          try{ final t=schoolTeachers.firstWhere((e)=>e.username==u&&e.password==p); setState((){ currentTeacher=t; }); found=true; ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text("Welcome ${t.name}"))); Navigator.pop(context); }catch(e){}
          if(!found){
            try{ final snap=await FirebaseFirestore.instance.collection('school_teachers').doc(u).get(); if(snap.exists){ final d=snap.data()!; if(d['password']==p){ final t=Teacher(name:d['name'], username:d['username'], password:d['password'], assignedClasses:List<String>.from(d['classes']??[]), assignedSubjects:List<String>.from(d['subjects']??[]), isClassTeacher:d['isClassTeacher']??false); if(!schoolTeachers.any((e)=>e.username==t.username)) schoolTeachers.add(t); await saveTeachersOffline(); setState(()=>currentTeacher=t); found=true; ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text("Welcome ${t.name}"))); Navigator.pop(context); } } }catch(e){}
          }
          setState(()=>loading=false);
          if(!found) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text("Wrong username or password - Contact Admin")));
        }, child: loading ? const CircularProgressIndicator(color:Colors.white) : const Text("LOGIN", style:TextStyle(fontWeight:FontWeight.bold, fontSize:16)))),
        const SizedBox(height:12), const Text("Contact Admin if you forgot your login", style:TextStyle(fontSize:11,color:Colors.black54)),
      ])),
      const SizedBox(height:18), const Text("FSTC Jalingo  •  Jalingo - Taraba State", style:TextStyle(fontSize:11,color:Colors.black45, fontWeight:FontWeight.w600)),
    ]))); }
}
class AdminLoginScreen extends StatefulWidget { const AdminLoginScreen({super.key}); @override State<AdminLoginScreen> createState()=>_AdminLoginScreenState(); }
class _AdminLoginScreenState extends State<AdminLoginScreen>{
  final userC=TextEditingController(); final passC=TextEditingController(); bool loading=false; bool showPass=false;
  @override Widget build(BuildContext context){
    return Scaffold(backgroundColor:const Color(0xFFF7FBF7), appBar:AppBar(backgroundColor:Colors.white, elevation:0, title:const Text("Admin Login", style:TextStyle(fontWeight:FontWeight.bold)), foregroundColor:Colors.black),
      body:SingleChildScrollView(padding:const EdgeInsets.all(20), child:Column(children:[
        const SizedBox(height:10),
        Container(width:90,height:90,padding:const EdgeInsets.all(5), decoration:BoxDecoration(color:Colors.white, shape:BoxShape.circle, border:Border.all(color:Colors.green.shade200,width:2)), child:ClipOval(child:Image.asset(appLogo, fit:BoxFit.cover))),
        const SizedBox(height:12), const Text("FSTC JALINGO", style:TextStyle(fontSize:22,fontWeight:FontWeight.w900,color:Colors.green)), Text(schoolName, textAlign:TextAlign.center, style:const TextStyle(fontSize:12,color:Colors.black54)), const Text("Jalingo - Taraba State", style:TextStyle(fontSize:11,color:Colors.black45, fontWeight:FontWeight.w600)),
        const SizedBox(height:20),
        Container(width:double.infinity, padding:const EdgeInsets.all(20), decoration:BoxDecoration(color:Colors.white, borderRadius:BorderRadius.circular(16), border:Border.all(color:Colors.grey.shade200), boxShadow:[BoxShadow(color:Colors.black.withOpacity(0.05), blurRadius:10)]), child:Column(children:[
          const Text("Welcome Back, Admin", style:TextStyle(fontSize:19, fontWeight:FontWeight.w900)), const SizedBox(height:4), const Text("Admin Portal - Manage College", style:TextStyle(color:Colors.black54, fontSize:13)), const SizedBox(height:18),
          TextField(controller:userC, textCapitalization:TextCapitalization.characters, decoration:const InputDecoration(labelText:"Admin Username", hintText:"e.g ADMIN", border:OutlineInputBorder(), prefixIcon:Icon(Icons.admin_panel_settings), contentPadding:EdgeInsets.symmetric(horizontal:14, vertical:14))), const SizedBox(height:12),
          TextField(controller:passC, obscureText:!showPass, decoration:InputDecoration(labelText:"Admin Password", border:const OutlineInputBorder(), prefixIcon:const Icon(Icons.lock), suffixIcon:IconButton(icon:Icon(showPass?Icons.visibility_off:Icons.visibility), onPressed:()=>setState(()=>showPass=!showPass)), contentPadding:const EdgeInsets.symmetric(horizontal:14, vertical:14))), const SizedBox(height:18),
          SizedBox(width:double.infinity,height:52, child:ElevatedButton(style:ElevatedButton.styleFrom(backgroundColor:Colors.green.shade800, foregroundColor:Colors.white, shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(12))), onPressed:() async{
            if(userC.text.trim().isEmpty || passC.text.trim().isEmpty){ ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text("Enter username and password"))); return; }
            setState(()=>loading=true); final ok = await checkAdminLogin(userC.text, passC.text); setState(()=>loading=false);
            if(ok){ setState(()=>isAdminLoggedIn=true); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text("Welcome Admin - ${currentAdminName ?? ''}"))); Navigator.pushReplacement(context, MaterialPageRoute(builder:(_)=>const HomeScreen())); } else { ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text("Wrong admin username or password"))); }
          }, child: loading ? const CircularProgressIndicator(color:Colors.white) : const Text("LOGIN AS ADMIN", style:TextStyle(fontWeight:FontWeight.bold, fontSize:15)))),
          const SizedBox(height:12), const Text("Principal: Login with your Principal account. Admin cannot edit Principal Comment.", textAlign:TextAlign.center, style:TextStyle(fontSize:11,color:Colors.black54)),
        ])),
        const SizedBox(height:18), const Text("FSTC Jalingo  •  Jalingo - Taraba State", style:TextStyle(fontSize:11,color:Colors.black45, fontWeight:FontWeight.w600)),
      ])));
  }
}

// ===== PROFESSIONAL STUDENTS SCREEN =====
class StudentsScreen extends StatefulWidget { const StudentsScreen({super.key}); @override State<StudentsScreen> createState()=>_StudentsScreenState(); }
class _StudentsScreenState extends State<StudentsScreen>{
  String filterClass='All';
  @override void initState(){ super.initState(); final allowed = allowedClassesForCurrentUser(); if(!isAdminLoggedIn && allowed.isNotEmpty) filterClass = allowed.first; else if(isAdminLoggedIn && adminDashboardFilter!='All') filterClass = adminDashboardFilter; }
  String _subtitleFor(Student s){
    String t = "${s.admissionNo} • ${s.studentClass} • ${s.gender}";
    if(s.classTeacherComment.isNotEmpty) t += "\nClass Teacher: ${s.classTeacherComment}";
    if(s.principalComment.isNotEmpty) t += "\nPrincipal: ${s.principalComment}";
    if(s.teacherNote.isNotEmpty) t += "\nNote: ${s.teacherNote}";
    return t;
  }
  @override Widget build(BuildContext context){
    final allowed = allowedClassesForCurrentUser();
    final baseList = isAdminLoggedIn ? schoolStudents : schoolStudents.where((s)=> allowed.contains(s.studentClass)).toList();
    final list = (filterClass=='All' && isAdminLoggedIn) ? baseList : baseList.where((s)=> s.studentClass==filterClass).toList();
    final dropdownItems = isAdminLoggedIn ? ['All',...schoolClasses] : allowed;
    final String titleText = isAdminLoggedIn ? "Students — All" : "My Students — ${filterClass=='All' ? allowed.join(', ') : filterClass}";
    return Scaffold(appBar:AppBar(title:Text(titleText), actions:[if(isAdminLoggedIn) IconButton(icon:const Icon(Icons.file_download), onPressed:() async{ final f=await exportResultsToExcel(filterClass=='All'?'SS1A':filterClass); await Share.shareXFiles([XFile(f.path)]); })]),
      floatingActionButton: isAdminLoggedIn ? FloatingActionButton(onPressed:()=>_addStudent(), child:const Icon(Icons.add)) : null,
      body:Column(children:[
        Padding(padding:const EdgeInsets.all(12), child:DropdownButtonFormField<String>(value:dropdownItems.contains(filterClass)?filterClass:dropdownItems.first, decoration:const InputDecoration(labelText:"Filter by Class", border:OutlineInputBorder()), items:dropdownItems.map((c)=>DropdownMenuItem(value:c, child:Text(c))).toList(), onChanged:(v)=>setState(()=>filterClass=v!))),
        Padding(padding:const EdgeInsets.symmetric(horizontal:12), child:Row(children:[Text("${list.length} Students", style:const TextStyle(fontWeight:FontWeight.bold, color:Colors.black54)), const Spacer(), if(currentTeacher!=null) Text(currentTeacher!.name, style:const TextStyle(fontSize:12, color:Colors.black45)) ])),
        const SizedBox(height:6),
        Expanded(child:ListView.builder(itemCount:list.length, itemBuilder:(c,i){ final s=list[i]; return Card(child:ListTile(leading:CircleAvatar(child:Text(getDisplayInitial(s.name))), title:Text(s.name, style:const TextStyle(fontWeight:FontWeight.bold)), subtitle:Text(_subtitleFor(s)), isThreeLine:true, trailing:Row(mainAxisSize:MainAxisSize.min, children:[IconButton(icon:const Icon(Icons.edit, color:Colors.blue), onPressed:()=>_editStudent(s)), IconButton(icon:const Icon(Icons.picture_as_pdf), onPressed:()=>printOneStudentReport(s)), IconButton(icon:const Icon(Icons.share), onPressed:()=>shareOneStudentPdf(s)), if(isAdminLoggedIn) IconButton(icon:const Icon(Icons.delete, color:Colors.red), onPressed:() async{ setState(()=>schoolStudents.remove(s)); await saveSchoolDataOffline(); })]), onTap:()=>_editStudent(s))); })),
      ]));
  }
  void _addStudent() async {
    if(!isAdminLoggedIn){ ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text("Only Admin can add students."))); return; }
    final nameC=TextEditingController(); final admC=TextEditingController(); final phoneC=TextEditingController(); String cls=schoolClasses[0]; String gender='Male';
    final ok=await showDialog<bool>(context:context, builder:(c)=>AlertDialog(title:const Text("Add Student - Admin Only"), content:SingleChildScrollView(child:Column(children:[
      const CircleAvatar(radius: 40, child: Icon(Icons.camera_alt, size: 30)),
      const SizedBox(height: 4),
      const Text("Tap to Add Photo", style: TextStyle(fontSize: 12, color: Colors.grey)),
      const SizedBox(height: 8),
      TextField(controller:nameC, decoration:const InputDecoration(labelText:"Full Name")), TextField(controller:admC, decoration:const InputDecoration(labelText:"Admission No")), TextField(controller:phoneC, keyboardType:TextInputType.phone, decoration:const InputDecoration(labelText:"Parent Phone (Private - Admin Only)")), DropdownButtonFormField(value:cls, items:schoolClasses.map((e)=>DropdownMenuItem(value:e, child:Text(e))).toList(), onChanged:(v)=>cls=v!), DropdownButtonFormField(value:gender, items:['Male','Female'].map((e)=>DropdownMenuItem(value:e, child:Text(e))).toList(), onChanged:(v)=>gender=v!)])),
      actions:[TextButton(onPressed:()=>Navigator.pop(c,false), child:const Text("Cancel")), ElevatedButton(onPressed:()=>Navigator.pop(c,true), child:const Text("Save"))]));
    if(ok==true&&nameC.text.isNotEmpty){ setState(()=>schoolStudents.add(Student(name:nameC.text, admissionNo:admC.text, studentClass:cls, gender:gender, parentPhone:phoneC.text))); await saveSchoolDataOffline(); }
  }
  void _editStudent(Student s) async {
    final ctC=TextEditingController(text:s.classTeacherComment); final prC=TextEditingController(text:s.principalComment); final noteC=TextEditingController(text:s.teacherNote);
    final bool teacherMode = currentTeacher != null && !isAdminLoggedIn;
    final bool adminMode = isAdminLoggedIn;
    final ok=await showDialog<bool>(context:context, builder:(c)=>AlertDialog(title:Text("Comments - ${s.name}"), content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min, children:[
      if(teacherMode && currentTeacher!.isClassTeacher) TextField(controller:ctC, maxLines:3, decoration:const InputDecoration(labelText:"Class Teacher's Comment (Your Comment Only)", hintText:"e.g Good behaviour, work harder")),
      if(teacherMode && !currentTeacher!.isClassTeacher) TextField(controller:noteC, decoration:const InputDecoration(labelText:"Teacher Note (Your Comment Only)")),
      if(adminMode) ...[
        TextField(controller:ctC, maxLines:3, decoration:const InputDecoration(labelText:"Class Teacher's Comment")),
        const SizedBox(height:12),
        TextField(controller:prC, maxLines:3, enabled: isPrincipalLoggedIn, decoration:InputDecoration(labelText:"Principal's Comment", hintText: isPrincipalLoggedIn ? "Write as Principal" : "View only - Only Principal can edit")),
        const SizedBox(height:12),
        TextField(controller:noteC, decoration:const InputDecoration(labelText:"Teacher Note")),
        if(isAdminViewOnlyForComments) const Padding(padding:EdgeInsets.only(top:8), child:Text("Admin: You can view Principal Comment but cannot edit it.", style:TextStyle(fontSize:11, color:Colors.orange))),
      ],
    ])), actions:[TextButton(onPressed:()=>Navigator.pop(c,false), child:const Text("Cancel")), ElevatedButton(onPressed:()=>Navigator.pop(c,true), child:const Text("Save"))]));
    if(ok==true){ setState((){
      if(teacherMode){ if(currentTeacher!.isClassTeacher) s.classTeacherComment=ctC.text; else s.teacherNote=noteC.text; }
      if(adminMode){ s.classTeacherComment=ctC.text; s.teacherNote=noteC.text; if(isPrincipalLoggedIn) s.principalComment=prC.text; }
    }); await saveSchoolDataOffline(); ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text("Comments Saved"))); }
  }
}
class AttendanceScreen extends StatefulWidget { const AttendanceScreen({super.key}); @override State<AttendanceScreen> createState()=>_AttendanceScreenState(); }
class _AttendanceScreenState extends State<AttendanceScreen>{
  late String cls; bool isSyncing=false;
  @override void initState(){ super.initState(); final allowed=allowedClassesForCurrentUser(); if(isAdminLoggedIn && adminDashboardFilter!='All') { cls = adminDashboardFilter; } else { cls = allowed.isNotEmpty ? allowed.first : 'SS1A'; } }
  @override Widget build(BuildContext context){
    final allowed = allowedClassesForCurrentUser();
    final key="${todayKey()}_$cls"; final present=attendanceMap[key]??[]; final students=schoolStudents.where((s)=>s.studentClass==cls).toList();
    return Scaffold(appBar:AppBar(title:Text("Attendance - $cls - ${todayDisplay()}"), actions:[if(isAdminLoggedIn) IconButton(icon:const Icon(Icons.file_download), onPressed:() async{ final f=await exportAttendanceToExcel(todayKey(), cls); await Share.shareXFiles([XFile(f.path)]); }), IconButton(icon:const Icon(Icons.cloud_download), onPressed:() async{ await loadAttendanceFromFirebase(todayKey(), cls); setState((){}); })]),
      body:Column(children:[
        Padding(padding:const EdgeInsets.all(12), child:DropdownButtonFormField(value:allowed.contains(cls)?cls:allowed.first, decoration:const InputDecoration(labelText:"Filter by Class", border:OutlineInputBorder()), items:allowed.map((e)=>DropdownMenuItem(value:e, child:Text(e))).toList(), onChanged:(v)=>setState(()=>cls=v!))),
        Padding(padding:const EdgeInsets.symmetric(horizontal:12), child:Text("${present.length} / ${students.length} Present", style:const TextStyle(fontWeight:FontWeight.bold))),
        Expanded(child:ListView.builder(itemCount:students.length, itemBuilder:(c,i){ final s=students[i]; final isPresent=present.contains(s.admissionNo); return CheckboxListTile(value:isPresent, title:Text(s.name), subtitle:Text(s.admissionNo), onChanged:(v) async{ setState((){ if(v==true){ present.add(s.admissionNo); pendingSyncAttendance.add({'date':todayKey(),'class':cls,'adm':s.admissionNo,'name':s.name}); } else { present.remove(s.admissionNo); } attendanceMap[key]=present; }); await saveAttendanceOffline(); }); })),
        Padding(padding:const EdgeInsets.all(12), child:SizedBox(width:double.infinity, height:50, child:ElevatedButton(
          onPressed: isSyncing ? null : () async { setState(()=> isSyncing=true); final n=await syncAttendanceToFirebase(); if(mounted) setState(()=> isSyncing=false); if(mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(n>0?"$n synced ✓":"Saved on phone, will sync when network returns"))); setState((){}); },
          style: ElevatedButton.styleFrom(backgroundColor: isSyncing ? Colors.grey : Colors.green, foregroundColor: Colors.white),
          child: Text(isSyncing ? "SYNCING... PLEASE WAIT" : "SAVE & SYNC", style:const TextStyle(fontWeight:FontWeight.bold)),
        ))),
      ]));
  }
}
class ResultsScreen extends StatefulWidget { const ResultsScreen({super.key}); @override State<ResultsScreen> createState()=>_ResultsScreenState(); }
class _ResultsScreenState extends State<ResultsScreen>{
  late String cls; late String subj;
  @override void initState(){ super.initState(); final ac=allowedClassesForCurrentUser(); final asub=allowedSubjectsForCurrentUser(); if(isAdminLoggedIn && adminDashboardFilter!='All') cls=adminDashboardFilter; else cls=ac.isNotEmpty?ac.first:'SS1A'; subj=asub.isNotEmpty?asub.first:'English'; }
  @override Widget build(BuildContext context){
    final allowedC = allowedClassesForCurrentUser(); final allowedS = allowedSubjectsForCurrentUser();
    final students=schoolStudents.where((s)=>s.studentClass==cls).toList();
    return Scaffold(appBar:AppBar(title:const Text("Results / Scores"), actions:[if(isAdminLoggedIn) IconButton(icon:const Icon(Icons.file_download), onPressed:() async{ final f=await exportResultsToExcel(cls); await Share.shareXFiles([XFile(f.path)]); })]),
      body:Column(children:[
        Padding(padding:const EdgeInsets.all(12), child:Row(children:[Expanded(child:DropdownButtonFormField(value:allowedC.contains(cls)?cls:allowedC.first, decoration:const InputDecoration(labelText:"Class", border:OutlineInputBorder()), items:allowedC.map((e)=>DropdownMenuItem(value:e, child:Text(e))).toList(), onChanged:(v)=>setState(()=>cls=v!))), const SizedBox(width:8), Expanded(child:DropdownButtonFormField(value:allowedS.contains(subj)?subj:allowedS.first, decoration:const InputDecoration(labelText:"Subject", border:OutlineInputBorder()), items:allowedS.map((e)=>DropdownMenuItem(value:e, child:Text(e))).toList(), onChanged:(v)=>setState(()=>subj=v!)))])),
        Padding(padding:const EdgeInsets.symmetric(horizontal:12), child:Text("Teacher: ${teacherForSubject(subj)}", style:const TextStyle(color:Colors.black54))),
        if(!isAdminLoggedIn) Container(margin:const EdgeInsets.all(8), padding:const EdgeInsets.all(8), color:Colors.purple.shade50, child:Text("You can only enter scores for: ${allowedS.join(', ')}", style:const TextStyle(fontSize:12, fontWeight:FontWeight.bold, color:Colors.purple))),
        Expanded(child:ListView.builder(itemCount:students.length, itemBuilder:(c,i){ final s=students[i]; final existing=resultScores[s.admissionNo]?[subj]; return Card(child:Padding(padding:const EdgeInsets.all(12), child:Row(children:[Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start, children:[Text(s.name, style:const TextStyle(fontWeight:FontWeight.bold)), Text(s.admissionNo, style:const TextStyle(fontSize:11,color:Colors.black54))])), Expanded(child:scoreText(existing)), IconButton(icon:const Icon(Icons.edit), onPressed:()=>_enterScore(s)), IconButton(icon:const Icon(Icons.comment, color:Colors.green), onPressed:()=>_editComments(s))] ))); })),
        Padding(padding:const EdgeInsets.all(12), child:Row(children:[Expanded(child:ElevatedButton(onPressed:()=>printAllStudentsInClass(cls), child:const Text("PRINT ALL"))), const SizedBox(width:8), Expanded(child:OutlinedButton(onPressed:()=>shareAllReportsToParents(cls, context), child:const Text("SEND TO PARENTS")))])),
      ]));
  }
  void _editComments(Student s) async {
    final ctC=TextEditingController(text:s.classTeacherComment); final prC=TextEditingController(text:s.principalComment); final noteC=TextEditingController(text:s.teacherNote);
    final bool teacherMode = currentTeacher != null && !isAdminLoggedIn;
    final bool adminMode = isAdminLoggedIn;
    final ok=await showDialog<bool>(context:context, builder:(c)=>AlertDialog(title:Text("Comments - ${s.name}"), content:Column(mainAxisSize:MainAxisSize.min, children:[
      if(teacherMode && currentTeacher!.isClassTeacher) TextField(controller:ctC, maxLines:3, decoration:const InputDecoration(labelText:"Class Teacher's Comment (Your Comment Only)")),
      if(teacherMode && !currentTeacher!.isClassTeacher) TextField(controller:noteC, decoration:const InputDecoration(labelText:"Teacher Note (Your Comment Only)")),
      if(adminMode) ...[
        TextField(controller:ctC, maxLines:3, decoration:const InputDecoration(labelText:"Class Teacher's Comment")),
        const SizedBox(height:10),
        TextField(controller:prC, maxLines:3, enabled: isPrincipalLoggedIn, decoration:InputDecoration(labelText:"Principal's Comment", hintText: isPrincipalLoggedIn ? "Write as Principal" : "View only - Only Principal can edit")),
      ],
    ]), actions:[TextButton(onPressed:()=>Navigator.pop(c,false), child:const Text("Cancel")), ElevatedButton(onPressed:()=>Navigator.pop(c,true), child:const Text("Save"))]));
    if(ok==true){ setState((){
      if(teacherMode){ if(currentTeacher!.isClassTeacher) s.classTeacherComment=ctC.text; else s.teacherNote=noteC.text; }
      if(adminMode){ s.classTeacherComment=ctC.text; if(isPrincipalLoggedIn) s.principalComment=prC.text; }
    }); await saveSchoolDataOffline(); }
  }
  void _enterScore(Student s) async {
    final cur=resultScores[s.admissionNo]?[subj];
    final caC=TextEditingController(text:cur==null?'':cur[0].toString()); final exC=TextEditingController(text:cur==null?'':cur[1].toString());
    final ok=await showDialog<bool>(context:context, builder:(c)=>AlertDialog(title:Text("${s.name} - $subj"), content:Column(mainAxisSize:MainAxisSize.min, children:[TextField(controller:caC, keyboardType:TextInputType.number, decoration:const InputDecoration(labelText:"CA /40")), TextField(controller:exC, keyboardType:TextInputType.number, decoration:const InputDecoration(labelText:"Exam /60"))]), actions:[TextButton(onPressed:()=>Navigator.pop(c,false), child:const Text("Cancel")), ElevatedButton(onPressed:()=>Navigator.pop(c,true), child:const Text("Save"))]));
    if(ok==true){ final ca=int.tryParse(caC.text)??0; final ex=int.tryParse(exC.text)??0; setState(()=>{ resultScores.putIfAbsent(s.admissionNo, ()=>{}), resultScores[s.admissionNo]![subj]=[ca,ex] }); await saveSchoolDataOffline(); }
  }
}
class IdCardScreen extends StatefulWidget { const IdCardScreen({super.key}); @override State<IdCardScreen> createState()=>_IdCardScreenState(); }
class _IdCardScreenState extends State<IdCardScreen>{
  String filterClass='All';
  @override Widget build(BuildContext context){
    if(!isAdminLoggedIn){ return Scaffold(appBar:AppBar(title:const Text("ID Cards - Admin Only")), body:Center(child:Column(mainAxisSize:MainAxisSize.min, children:[const Icon(Icons.lock, size:60, color:Colors.teal), const SizedBox(height:12), const Text("Only Admin can print ID Cards", style:TextStyle(fontWeight:FontWeight.bold)), const SizedBox(height:12), ElevatedButton(onPressed:()=>Navigator.pop(context), child:const Text("GO BACK"))]))); }
    final list=filterClass=='All'?schoolStudents:schoolStudents.where((s)=>s.studentClass==filterClass).toList();
    return Scaffold(appBar:AppBar(title:const Text("ID Cards - Admin (PVC)")),
      body:Column(children:[
        Padding(padding:const EdgeInsets.all(12), child:DropdownButtonFormField(value:filterClass, decoration:const InputDecoration(labelText:"Filter by Class", border:OutlineInputBorder()), items:['All',...schoolClasses].map((c)=>DropdownMenuItem(value:c, child:Text(c))).toList(), onChanged:(v)=>setState(()=>filterClass=v!))),
        Padding(padding:const EdgeInsets.symmetric(horizontal:12), child:Row(children:[ Expanded(child:ElevatedButton.icon(icon:const Icon(Icons.print), label:Text("PRINT ALL - $filterClass"), style:ElevatedButton.styleFrom(backgroundColor:Colors.teal, foregroundColor:Colors.white), onPressed:()=>printAllIdCardsInClass(filterClass))), const SizedBox(width:8), Expanded(child:OutlinedButton.icon(icon:const Icon(Icons.share), label:const Text("SHARE ALL PDF"), onPressed:()=>shareAllIdCardsPdf(filterClass))), ])),
        const SizedBox(height:8),
        Expanded(child:ListView.builder(itemCount:list.length, itemBuilder:(c,i){ final s=list[i]; return Card(child:ListTile(leading:CircleAvatar(child:Text(getDisplayInitial(s.name))), title:Text(s.name), subtitle:Text("${s.admissionNo} - ${s.studentClass}"), trailing:Row(mainAxisSize:MainAxisSize.min, children:[IconButton(icon:const Icon(Icons.print, color:Colors.teal), onPressed:()=>printOneIdCard(s)), IconButton(icon:const Icon(Icons.share, color:Colors.blue), onPressed:()=>shareOneIdCardPdf(s))]), onTap:()=>Navigator.push(context, MaterialPageRoute(builder:(_)=>IdCardDetailScreen(student:s))))); })),
      ]));
  }
}
class IdCardDetailScreen extends StatelessWidget {
  final Student student; const IdCardDetailScreen({super.key, required this.student});
  @override Widget build(BuildContext context){
    return Scaffold(appBar:AppBar(title:Text("ID Card - ${student.name}")),
      body:Padding(padding:const EdgeInsets.all(16), child:Column(children:[
        Container(width:double.infinity, padding:const EdgeInsets.all(12), decoration:BoxDecoration(color:Colors.white, borderRadius:BorderRadius.circular(12), border:Border.all(color:Colors.green.shade200)), child:Column(children:[
          Row(children:[Container(width:48,height:48, decoration:BoxDecoration(shape:BoxShape.circle, border:Border.all(color:Colors.green)), child:Center(child:Text(getDisplayInitial(student.name), style:const TextStyle(fontWeight:FontWeight.bold, color:Colors.green, fontSize:20)))), const SizedBox(width:12), Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start, children:[Text(student.name, style:const TextStyle(fontWeight:FontWeight.bold, fontSize:16)), Text(student.admissionNo), Text("Class: ${student.studentClass} • ${student.gender}"), Text("Valid Till: ${expiryForStudent(student)}", style: TextStyle(fontWeight: FontWeight.bold, color: Colors.red))]))]),
          const Divider(),
          Row(mainAxisAlignment:MainAxisAlignment.spaceBetween, children:[const Text("Principal Sign: ________"), Text("Session: $currentSession")]),
        ])),
        const SizedBox(height:16),
        SizedBox(width:double.infinity, child:ElevatedButton.icon(icon:const Icon(Icons.print), label:const Text("PRINT PVC CARD"), style:ElevatedButton.styleFrom(backgroundColor:Colors.teal, foregroundColor:Colors.white), onPressed:()=>printOneIdCard(student))),
      ])));
  }
}
class QrScanScreen extends StatefulWidget { const QrScanScreen({super.key}); @override State<QrScanScreen> createState()=>_QrScanScreenState(); }
class _QrScanScreenState extends State<QrScanScreen>{
  String? lastScanned;
  @override Widget build(BuildContext context){
    return Scaffold(appBar:AppBar(title:const Text("Scan ID - QR Attendance")),
      body:Column(children:[
        Expanded(child:MobileScanner(onDetect:(cap){ final code=cap.barcodes.firstOrNull?.rawValue; if(code!=null && code!=lastScanned){ setState(()=>lastScanned=code); final s=schoolStudents.where((e)=>e.admissionNo==code).firstOrNull; if(s!=null){ final key="${todayKey()}_${s.studentClass}"; final list=attendanceMap[key]??[]; if(!list.contains(s.admissionNo)){ list.add(s.admissionNo); attendanceMap[key]=list; pendingSyncAttendance.add({'date':todayKey(),'class':s.studentClass,'adm':s.admissionNo,'name':s.name}); saveAttendanceOffline(); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text("${s.name} marked Present"))); } else { ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text("${s.name} already present"))); } } else { ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text("Student not found"))); } } })),
        Padding(padding:const EdgeInsets.all(16), child:Text(lastScanned==null ? "Point camera at student ID QR" : "Last: $lastScanned", style:const TextStyle(fontWeight:FontWeight.bold))),
      ]));
  }
}
class AdminScreen extends StatefulWidget { const AdminScreen({super.key}); @override State<AdminScreen> createState()=>_AdminScreenState(); }
class _AdminScreenState extends State<AdminScreen>{
  @override Widget build(BuildContext context){
    return Scaffold(appBar:AppBar(title:const Text("Admin Settings")),
      body:ListView(children:[
        // ===== ADMIN SETS VALID TILL HERE =====
        ListTile(
          leading: const Icon(Icons.badge, color: Colors.teal),
          title: Text("ID Card Valid Till: $idCardValidTill", style: const TextStyle(fontWeight: FontWeight.bold)),
          subtitle: const Text("Tap to change - Applies to all ID Cards"),
          trailing: const Icon(Icons.edit, color: Colors.blue),
          onTap: () async {
            final c = TextEditingController(text: idCardValidTill);
            final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
              title: const Text("Set ID Card Valid Till"),
              content: TextField(controller: c, decoration: const InputDecoration(labelText: "e.g June 2028 / July 2029", hintText: "June 2028")),
              actions: [TextButton(onPressed: ()=>Navigator.pop(ctx,false), child: const Text("Cancel")), ElevatedButton(onPressed: ()=>Navigator.pop(ctx,true), child: const Text("Save"))],
            ));
            if(ok == true && c.text.isNotEmpty){
              setState(()=> idCardValidTill = c.text.trim());
              await saveSchoolDataOffline();
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Valid Till updated to $idCardValidTill")));
            }
          },
        ),
        const Divider(),
        const Padding(padding:EdgeInsets.all(16), child:Text("Teachers", style:TextStyle(fontSize:18, fontWeight:FontWeight.bold))),
        for(var t in schoolTeachers) ListTile(
          leading:CircleAvatar(child:Text(getDisplayInitial(t.name))),
          title:Text(t.name, style:const TextStyle(fontWeight:FontWeight.bold)),
          subtitle:Text("${t.username} • ${t.assignedClasses.join(', ')} • ${t.assignedSubjects.join(', ')}${t.isClassTeacher ? ' • Class Teacher' : ''}"),
          trailing:Row(mainAxisSize:MainAxisSize.min, children:[
            IconButton(icon:const Icon(Icons.edit, color:Colors.blue), onPressed:()=>_editTeacher(t)),
            IconButton(icon:const Icon(Icons.delete, color:Colors.red), onPressed:() async{ setState(()=>schoolTeachers.remove(t)); await saveTeachersOffline(); }),
          ]),
        ),
        Padding(padding:const EdgeInsets.all(16), child:Column(children:[
          SizedBox(width:double.infinity, child:ElevatedButton.icon(icon:const Icon(Icons.add), label:const Text("ADD NEW TEACHER"), onPressed:()=>_addTeacher())),
          const SizedBox(height:10),
          SizedBox(width:double.infinity, child:OutlinedButton.icon(icon:const Icon(Icons.lock), label:const Text("CHANGE MY PASSWORD"), onPressed:()=>_changePass())),
          const SizedBox(height:10),
          SizedBox(width:double.infinity, child:OutlinedButton.icon(icon:const Icon(Icons.admin_panel_settings), label:const Text("ADD NEW ADMIN"), onPressed:()=>_addAdmin())),
          const SizedBox(height:20),
          const Text("All changes save immediately. No Save All needed.", style:TextStyle(fontSize:12, color:Colors.black54), textAlign:TextAlign.center),
        ])),
      ]));
  }
  void _addTeacher() async {
    final nameC=TextEditingController(); final userC=TextEditingController(); final passC=TextEditingController(); List<String> classes=[]; List<String> subjects=[]; bool isCT=false;
    final ok=await showDialog<bool>(context:context, builder:(c)=>AlertDialog(title:const Text("Add New Teacher"), content:SingleChildScrollView(child:Column(children:[
      TextField(controller:nameC, decoration:const InputDecoration(labelText:"Full Name e.g Mr. Habibu Armaya'u")),
      TextField(controller:userC, decoration:const InputDecoration(labelText:"Username e.g HABIBU")),
      TextField(controller:passC, decoration:const InputDecoration(labelText:"Password")),
      CheckboxListTile(title:const Text("Is Class Teacher?"), value:isCT, onChanged:(v){ isCT=v!; (c as Element).markNeedsBuild(); }),
      const Text("Classes:", style:TextStyle(fontWeight:FontWeight.bold)),
      for(var cl in schoolClasses) CheckboxListTile(title:Text(cl), value:classes.contains(cl), onChanged:(v){ if(v==true) classes.add(cl); else classes.remove(cl); (c as Element).markNeedsBuild(); }),
      const Text("Subjects:", style:TextStyle(fontWeight:FontWeight.bold)),
      for(var sb in schoolSubjects) CheckboxListTile(title:Text(sb), value:subjects.contains(sb), onChanged:(v){ if(v==true) subjects.add(sb); else subjects.remove(sb); (c as Element).markNeedsBuild(); }),
    ])), actions:[TextButton(onPressed:()=>Navigator.pop(c,false), child:const Text("Cancel")), ElevatedButton(onPressed:()=>Navigator.pop(c,true), child:const Text("Save"))]));
    if(ok==true && nameC.text.isNotEmpty){ setState(()=>schoolTeachers.add(Teacher(name:nameC.text, username:userC.text.toUpperCase(), password:passC.text, assignedClasses:classes, assignedSubjects:subjects, isClassTeacher:isCT))); await saveTeachersOffline(); }
  }
  void _editTeacher(Teacher t) async {
    final nameC=TextEditingController(text:t.name); final passC=TextEditingController(text:t.password);
    final ok=await showDialog<bool>(context:context, builder:(c)=>AlertDialog(title:Text("Edit - ${t.name}"), content:Column(mainAxisSize:MainAxisSize.min, children:[TextField(controller:nameC, decoration:const InputDecoration(labelText:"Full Name")), TextField(controller:passC, decoration:const InputDecoration(labelText:"Password"))]), actions:[TextButton(onPressed:()=>Navigator.pop(c,false), child:const Text("Cancel")), ElevatedButton(onPressed:()=>Navigator.pop(c,true), child:const Text("Save"))]));
    if(ok==true){ setState(()=>{ t.name=nameC.text, t.password=passC.text }); await saveTeachersOffline(); }
  }
  void _changePass() async {
    final oldC=TextEditingController(); final newC=TextEditingController();
    final ok=await showDialog<bool>(context:context, builder:(c)=>AlertDialog(title:const Text("Change My Password"), content:Column(mainAxisSize:MainAxisSize.min, children:[TextField(controller:oldC, decoration:const InputDecoration(labelText:"Old Password")), TextField(controller:newC, decoration:const InputDecoration(labelText:"New Password"))]), actions:[TextButton(onPressed:()=>Navigator.pop(c,false), child:const Text("Cancel")), ElevatedButton(onPressed:()=>Navigator.pop(c,true), child:const Text("Save"))]));
    if(ok==true){ final done=await changeAdminPassword(oldC.text, newC.text); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(done?"Password changed":"Failed"))); }
  }
  void _addAdmin() async {
    final nameC=TextEditingController(); final userC=TextEditingController(); final passC=TextEditingController();
    final ok=await showDialog<bool>(context:context, builder:(c)=>AlertDialog(title:const Text("Add New Admin"), content:Column(mainAxisSize:MainAxisSize.min, children:[TextField(controller:nameC, decoration:const InputDecoration(labelText:"Full Name - For Principal use: Principal - Name")), TextField(controller:userC, decoration:const InputDecoration(labelText:"Username")), TextField(controller:passC, decoration:const InputDecoration(labelText:"Password"))]), actions:[TextButton(onPressed:()=>Navigator.pop(c,false), child:const Text("Cancel")), ElevatedButton(onPressed:()=>Navigator.pop(c,true), child:const Text("Save"))]));
    if(ok==true){ await saveNewAdminToFirebase(userC.text, passC.text, nameC.text); ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text("Admin added - Saves immediately"))); }
  }
}
class AboutScreen extends StatelessWidget { const AboutScreen({super.key}); @override Widget build(BuildContext context){ return Scaffold(appBar:AppBar(title:const Text("About")), body:Padding(padding:const EdgeInsets.all(20), child:Column(crossAxisAlignment:CrossAxisAlignment.start, children:[const Text("FSTC JALINGO", style:TextStyle(fontSize:22, fontWeight:FontWeight.bold, color:Colors.green)), Text(schoolName), const SizedBox(height:12), const Text("College Management App - Attendance, Results, ID Cards (PVC), QR Scan."), const SizedBox(height:12), Text("$currentTerm - $currentSession"), const SizedBox(height:12), const Text("Parent phone is private - Admin only. Principal Comment can only be edited by Principal account. ID Card Valid Till is set by Admin.", style:TextStyle(color:Colors.black54))]))); } }
