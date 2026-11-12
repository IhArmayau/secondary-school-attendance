import 'dart:io';
import 'dart:convert';
import 'package:flutter/material.dart';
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
// ===== 2 TYPES - PROFESSIONAL =====
// 1. Title Case - for App Screens (Login, Home, About)
String schoolName = 'Federal Science & Technical College';
// 2. CAPS - for Official Papers (Report Sheet PDF, ID Card)
String schoolNameCaps = 'FEDERAL SCIENCE AND TECHNICAL COLLEGE, JALINGO';
String schoolAddress = 'Jalingo - Taraba State';
String adminDashboardFilter = 'All';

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

Future<bool> checkAdminLogin(String username, String password) async {
  final u = username.trim().toUpperCase();
  final p = password.trim();
  try {
    final snap = await FirebaseFirestore.instance.collection('school_admins').where('username', isEqualTo: u).get();
    if (snap.docs.isNotEmpty) {
      final data = snap.docs.first.data();
      if (data['password'] == p) { currentAdminName = data['name'] ?? u; currentAdminUsername = u; currentAdminDocId = snap.docs.first.id; return true; } else { return false; }
    }
    final snap2 = await FirebaseFirestore.instance.collection('school_admins').get();
    for (var d in snap2.docs) {
      final data = d.data();
      final dbUser = (data['username'] ?? '').toString().toUpperCase();
      if (dbUser == u && data['password'] == p) { currentAdminName = data['name'] ?? u; currentAdminUsername = u; currentAdminDocId = d.id; return true; }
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
  Teacher({required this.name, required this.username, required this.password, required this.assignedClasses, required this.assignedSubjects});
}
List<Teacher> schoolTeachers = [
  Teacher(name: 'Mr. Musa Ibrahim', username: 'MUSA', password: '1234', assignedClasses: ['SS1A','SS1B'], assignedSubjects: ['Mathematics']),
  Teacher(name: 'Mrs. Amina Yusuf', username: 'AMINA', password: '1234', assignedClasses: ['SS1A','SS2A'], assignedSubjects: ['English']),
  Teacher(name: 'Mr. John Okafor', username: 'JOHN', password: '1234', assignedClasses: ['SS1A','SS1B','SS2A'], assignedSubjects: ['Biology','Chemistry']),
];
Teacher? currentTeacher;

Future<void> saveTeachersOffline() async {
  final p = await SharedPreferences.getInstance();
  await p.setStringList('schoolTeachers', schoolTeachers.map((t) => jsonEncode({'name':t.name,'user':t.username,'pass':t.password,'classes':t.assignedClasses,'subjects':t.assignedSubjects})).toList());
  try {
    for (var t in schoolTeachers) {
      await FirebaseFirestore.instance.collection('school_teachers').doc(t.username).set({'name': t.name,'username': t.username,'password': t.password,'classes': t.assignedClasses,'subjects': t.assignedSubjects});
    }
  } catch(e){}
}
Future<void> loadTeachersOffline() async {
  final p = await SharedPreferences.getInstance();
  final list = p.getStringList('schoolTeachers');
  if (list != null && list.isNotEmpty) { schoolTeachers = list.map((e){ final m=jsonDecode(e); return Teacher(name:m['name'],username:m['user'],password:m['pass'],assignedClasses:List<String>.from(m['classes']),assignedSubjects:List<String>.from(m['subjects'])); }).toList(); }
  try {
    final snap = await FirebaseFirestore.instance.collection('school_teachers').get();
    if (snap.docs.isNotEmpty) { schoolTeachers = snap.docs.map((d){ final m=d.data(); return Teacher(name:m['name'],username:m['username'],password:m['password'],assignedClasses:List<String>.from(m['classes']??[]),assignedSubjects:List<String>.from(m['subjects']??[])); }).toList(); await p.setStringList('schoolTeachers', schoolTeachers.map((t) => jsonEncode({'name':t.name,'user':t.username,'pass':t.password,'classes':t.assignedClasses,'subjects':t.assignedSubjects})).toList()); }
  } catch(e){}
}

class Student {
  String name; String admissionNo; String studentClass; String gender; String parentPhone; String teacherNote; String teacherRemark;
  Student({required this.name, required this.admissionNo, required this.studentClass, this.gender='Male', this.parentPhone='', this.teacherNote='', this.teacherRemark=''});
}
List<Student> schoolStudents = [
  Student(name:'Amina Bello', admissionNo:'FSTC/JAL/025', studentClass:'SS1A', gender:'Female', parentPhone:'08030000000'),
  Student(name:'Musa Ibrahim', admissionNo:'FSTC/JAL/026', studentClass:'SS1A', gender:'Male', parentPhone:'08031111111'),
  Student(name:'John Doe', admissionNo:'FSTC/JAL/030', studentClass:'SS1B', gender:'Male', parentPhone:'08032222222'),
];

Map<String, Map<String, List<int>>> resultScores = {};
Map<String, List<String>> attendanceMap = {};
List<Map<String,dynamic>> pendingSyncAttendance = [];

String todayKey(){ final n=DateTime.now(); return "${n.year}-${n.month.toString().padLeft(2,'0')}-${n.day.toString().padLeft(2,'0')}"; }
String todayDisplay(){ final n=DateTime.now(); return "${n.day.toString().padLeft(2,'0')}/${n.month.toString().padLeft(2,'0')}/${n.year}"; }
String gradeFor(int t){ if(t>=70) return 'A'; if(t>=60) return 'B'; if(t>=50) return 'C'; if(t>=40) return 'D'; return 'F'; }
String remarkFor(int t){ if(t>=70) return 'Excellent'; if(t>=60) return 'Very Good'; if(t>=50) return 'Good'; if(t>=40) return 'Fair'; return 'Poor'; }
String teacherForSubject(String subj){ try{ return schoolTeachers.firstWhere((e)=>e.assignedSubjects.contains(subj)).name; }catch(e){ return "No Teacher Assigned"; } }
String positionSuffix(int pos){ if(pos==1) return "1st"; if(pos==2) return "2nd"; if(pos==3) return "3rd"; return "${pos}th"; }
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
  final total=totalForStudent(s.admissionNo); final avg=avgForStudent(s.admissionNo).toStringAsFixed(1); final pos=positionSuffix(positionForStudent(s)); final count=totalInClass(s.studentClass); final remark=s.teacherRemark.isEmpty?'Good':s.teacherRemark;
  return "Hello, this is FSTC Jalingo.\n\nReport Sheet for ${s.name} (${s.studentClass})\n$currentTerm - $currentSession\n\nTotal: $total | Average: $avg | Position: $pos out of $count\n\nTeacher Remark: $remark\n\nPlease sign and return. Thank you.\nFSTC Jalingo";
}
Future<File> makeReportPdfFile(Student s) async {
  final pdf=pw.Document(); pdf.addPage(buildReportSheetPage(s)); final bytes=await pdf.save(); final dir=await getTemporaryDirectory(); final safeName=s.name.replaceAll(' ','_'); final f=File('${dir.path}/Report_${safeName}_${s.studentClass}.pdf'); await f.writeAsBytes(bytes); return f;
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
pw.Page buildReportSheetPage(Student s){
  final scores=resultScores[s.admissionNo]??{}; final total=totalForStudent(s.admissionNo); final avg=avgForStudent(s.admissionNo); final pos=positionForStudent(s); final totalStudents=totalInClass(s.studentClass);
  return pw.Page(pageFormat:PdfPageFormat.a4, margin:const pw.EdgeInsets.all(20), build:(context){
    return pw.Column(crossAxisAlignment:pw.CrossAxisAlignment.start, children:[
      pw.Center(child:pw.Text(schoolNameCaps, style:pw.TextStyle(fontSize:15,fontWeight:pw.FontWeight.bold,color:PdfColors.green900))),
      pw.Center(child:pw.Text(schoolAddress, style:const pw.TextStyle(fontSize:10,color:PdfColors.grey700))),
      pw.Divider(thickness:2,color:PdfColors.green900),
      pw.Center(child:pw.Text("$currentTerm REPORT SHEET - $currentSession", style:pw.TextStyle(fontSize:13,fontWeight:pw.FontWeight.bold))),
      pw.SizedBox(height:12),
      pw.Text("Name: ${s.name}"), pw.Text("Admission No: ${s.admissionNo}"), pw.Text("Class: ${s.studentClass}"), pw.Text("Gender: ${s.gender}"), pw.Text("Parent Phone: ${s.parentPhone}"),
      pw.SizedBox(height:10), pw.Text("Total: $total"), pw.Text("Average: ${avg.toStringAsFixed(1)}"), pw.Text("Position: ${positionSuffix(pos)} / $totalStudents"),
      pw.SizedBox(height:10),
      pw.Table(border:pw.TableBorder.all(color:PdfColors.grey400), children:[
        pw.TableRow(children:[pw.Text("Subject"),pw.Text("CA"),pw.Text("Exam"),pw.Text("Total"),pw.Text("Grade"),pw.Text("Teacher")]),
        for(var subj in schoolSubjects) pw.TableRow(children:[pw.Text(subj),pw.Text(scores.containsKey(subj)?"${scores[subj]![0]}":"-"),pw.Text(scores.containsKey(subj)?"${scores[subj]![1]}":"-"),pw.Text(scores.containsKey(subj)?"${scores[subj]![0]+scores[subj]![1]}":"No Score"),pw.Text(scores.containsKey(subj)?gradeFor(scores[subj]![0]+scores[subj]![1]):"-"),pw.Text(teacherForSubject(subj))]),
      ]),
      pw.SizedBox(height:12), if(s.teacherRemark.isNotEmpty) pw.Text("Remark: ${s.teacherRemark}"), if(s.teacherNote.isNotEmpty) pw.Text("Note: ${s.teacherNote}"),
      pw.SizedBox(height:20), pw.Row(mainAxisAlignment:pw.MainAxisAlignment.spaceBetween, children:[pw.Text("Teacher Sign: __________"), pw.Text("Principal Sign: __________")]),
    ]);
  });
}
Future<void> printOneStudentReport(Student s) async { final pdf=pw.Document(); pdf.addPage(buildReportSheetPage(s)); await Printing.layoutPdf(onLayout:(format) async=>pdf.save()); }
Future<void> printAllStudentsInClass(String cls) async {
  final pdf=pw.Document(); final students=schoolStudents.where((s)=>s.studentClass==cls).toList(); students.sort((a,b)=>totalForStudent(b.admissionNo).compareTo(totalForStudent(a.admissionNo))); for(var s in students){ pdf.addPage(buildReportSheetPage(s)); } await Printing.layoutPdf(onLayout:(format) async=>pdf.save());
}
Future<void> shareOneStudentPdf(Student s) async { final file=await makeReportPdfFile(s); await Share.shareXFiles([XFile(file.path)], text:whatsappMessageForStudent(s)); }
pw.Widget buildIdCardPdfWidget(Student s){
  final isVertical = schoolIdCardStyle == IdCardStyle.vertical;
  if(isVertical){
    return pw.Container(width: 230, height: 360, padding: const pw.EdgeInsets.all(12), decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.green900, width: 2), borderRadius: pw.BorderRadius.circular(12), color: PdfColors.white),
      child: pw.Column(children:[
        pw.Text("FSTC JALINGO", style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold, color: PdfColors.green900)),
        pw.Text(schoolNameCaps, style: const pw.TextStyle(fontSize: 7, color: PdfColors.grey700)),
        pw.Divider(color: PdfColors.green900, thickness: 1.5),
        pw.Container(width: 70, height: 70, decoration: pw.BoxDecoration(shape: pw.BoxShape.circle, border: pw.Border.all(color: PdfColors.green900)), child: pw.Center(child: pw.Text(s.name.isNotEmpty ? s.name[0] : "S", style: pw.TextStyle(fontSize: 28, fontWeight: pw.FontWeight.bold, color: PdfColors.green900)))),
        pw.SizedBox(height: 8),
        pw.Text(s.name, style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
        pw.Text(s.admissionNo, style: const pw.TextStyle(fontSize: 9)),
        pw.Text("Class: ${s.studentClass}  |  ${s.gender}", style: const pw.TextStyle(fontSize: 9)),
        pw.Text("Session: $currentSession", style: const pw.TextStyle(fontSize: 9)),
        pw.SizedBox(height: 8),
        pw.BarcodeWidget(barcode: pw.Barcode.qrCode(), data: s.admissionNo, width: 90, height: 90),
        pw.SizedBox(height: 4),
        pw.Text("SCAN FOR ATTENDANCE", style: const pw.TextStyle(fontSize: 7, color: PdfColors.grey700)),
        pw.Spacer(),
        pw.Text("Principal Signature", style: const pw.TextStyle(fontSize: 7)),
        pw.Text("________________", style: const pw.TextStyle(fontSize: 7)),
      ]));
  } else {
    return pw.Container(width: 360, height: 230, padding: const pw.EdgeInsets.all(12), decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.green900, width: 2), borderRadius: pw.BorderRadius.circular(12), color: PdfColors.white),
      child: pw.Row(children:[
        pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children:[
          pw.Text("FSTC JALINGO", style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold, color: PdfColors.green900)),
          pw.Text(schoolNameCaps, style: const pw.TextStyle(fontSize: 7, color: PdfColors.grey700)),
          pw.SizedBox(height: 10),
          pw.Text(s.name, style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
          pw.Text(s.admissionNo, style: const pw.TextStyle(fontSize: 10)),
          pw.Text("Class: ${s.studentClass}  |  ${s.gender}", style: const pw.TextStyle(fontSize: 10)),
          pw.Text("Session: $currentSession", style: const pw.TextStyle(fontSize: 10)),
          pw.Spacer(),
          pw.Text("Principal Sign: ________", style: const pw.TextStyle(fontSize: 8)),
        ])),
        pw.Column(children:[ pw.BarcodeWidget(barcode: pw.Barcode.qrCode(), data: s.admissionNo, width: 100, height: 100), pw.Text("SCAN FOR ATTENDANCE", style: const pw.TextStyle(fontSize: 7, color: PdfColors.grey700)), ]),
      ]));
  }
}
pw.Page buildIdCardPdfPage(Student s){ return pw.Page(pageFormat: PdfPageFormat.a4, margin: const pw.EdgeInsets.all(20), build: (ctx)=> pw.Center(child: buildIdCardPdfWidget(s))); }
Future<void> printOneIdCard(Student s) async { final pdf = pw.Document(); pdf.addPage(buildIdCardPdfPage(s)); await Printing.layoutPdf(onLayout: (f) async => pdf.save(), name: "ID_${s.name}"); }
Future<void> shareOneIdCardPdf(Student s) async { final pdf = pw.Document(); pdf.addPage(buildIdCardPdfPage(s)); final bytes = await pdf.save(); final dir = await getTemporaryDirectory(); final f = File('${dir.path}/ID_${s.name.replaceAll(' ','_')}.pdf'); await f.writeAsBytes(bytes); await Share.shareXFiles([XFile(f.path)], text: "ID Card - ${s.name} - ${s.admissionNo}"); }
Future<void> printAllIdCardsInClass(String cls) async {
  final pdf = pw.Document(); final students = schoolStudents.where((s)=> cls=='All' ? true : s.studentClass==cls).toList();
  for(int i=0; i<students.length; i+=2){ final first = students[i]; final second = i+1 < students.length ? students[i+1] : null; pdf.addPage(pw.Page(pageFormat: PdfPageFormat.a4, margin: const pw.EdgeInsets.all(20), build: (ctx){ return pw.Column(children:[buildIdCardPdfWidget(first), pw.SizedBox(height: 20), if(second!=null) buildIdCardPdfWidget(second)]); })); }
  await Printing.layoutPdf(onLayout: (f) async => pdf.save(), name: "ID_Cards_$cls");
}
Future<void> shareAllIdCardsPdf(String cls) async {
  final pdf = pw.Document(); final students = schoolStudents.where((s)=> cls=='All' ? true : s.studentClass==cls).toList();
  for(int i=0; i<students.length; i+=2){ final first = students[i]; final second = i+1 < students.length ? students[i+1] : null; pdf.addPage(pw.Page(pageFormat: PdfPageFormat.a4, margin: const pw.EdgeInsets.all(20), build: (ctx)=> pw.Column(children:[buildIdCardPdfWidget(first), pw.SizedBox(height: 20), if(second!=null) buildIdCardPdfWidget(second)]))); }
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
  await p.setString('idCardStyle', schoolIdCardStyle==IdCardStyle.vertical?'vertical':'horizontal');
  await p.setStringList('schoolStudents', schoolStudents.map((s)=>jsonEncode({'name':s.name,'adm':s.admissionNo,'cls':s.studentClass,'gender':s.gender,'phone':s.parentPhone,'note':s.teacherNote,'remark':s.teacherRemark})).toList());
  await p.setString('resultScores', jsonEncode(resultScores));
}
Future<void> loadSchoolDataOffline() async {
  final p=await SharedPreferences.getInstance();
  final c=p.getStringList('schoolClasses'); if(c!=null&&c.isNotEmpty) schoolClasses=c;
  final s=p.getStringList('schoolSubjects'); if(s!=null&&s.isNotEmpty) schoolSubjects=s;
  currentTerm=p.getString('schoolTerm')??currentTerm; currentSession=p.getString('schoolSession')??currentSession;
  if(p.getString('idCardStyle')=='horizontal') schoolIdCardStyle=IdCardStyle.horizontal;
  final stu=p.getStringList('schoolStudents');
  if(stu!=null&&stu.isNotEmpty){ schoolStudents=stu.map((e){ final m=jsonDecode(e); return Student(name:m['name'],admissionNo:m['adm'],studentClass:m['cls'],gender:m['gender']??'Male',parentPhone:m['phone']??'',teacherNote:m['note']??'',teacherRemark:m['remark']??''); }).toList(); }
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
  Widget _loginBtn({required IconData icon, required String label, required String sub, required Color color, required Widget screen}){ return SizedBox(width:double.infinity,height:62, child:ElevatedButton(icon:Icon(icon, size:26), label:Column(crossAxisAlignment:CrossAxisAlignment.start, mainAxisSize:MainAxisSize.min, children:[Text(label, style:const TextStyle(fontWeight:FontWeight.bold, fontSize:16)), Text(sub, style:const TextStyle(fontSize:11, color:Colors.white70))]), style:ElevatedButton.styleFrom(backgroundColor:color, foregroundColor:Colors.white, shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(12)), alignment:Alignment.centerLeft, padding:const EdgeInsets.symmetric(horizontal:20)), onPressed:() async{ await Navigator.push(context, MaterialPageRoute(builder:(_)=>screen)); setState((){}); })); }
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
        TextField(controller:userC, textCapitalization:TextCapitalization.characters, decoration:const InputDecoration(labelText:"Username", hintText:"e.g MUSA", border:OutlineInputBorder(), prefixIcon:Icon(Icons.person), contentPadding:EdgeInsets.symmetric(horizontal:14, vertical:14))), const SizedBox(height:12),
        TextField(controller:passC, obscureText:!showPass, decoration:InputDecoration(labelText:"Password", border:const OutlineInputBorder(), prefixIcon:const Icon(Icons.lock), suffixIcon:IconButton(icon:Icon(showPass?Icons.visibility_off:Icons.visibility), onPressed:()=>setState(()=>showPass=!showPass)), contentPadding:const EdgeInsets.symmetric(horizontal:14, vertical:14))), const SizedBox(height:18),
        SizedBox(width:double.infinity,height:52, child:ElevatedButton(style:ElevatedButton.styleFrom(backgroundColor:Colors.green, foregroundColor:Colors.white, shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(12))), onPressed:() async{
          if(userC.text.trim().isEmpty || passC.text.trim().isEmpty){ ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text("Enter username and password"))); return; }
          setState(()=>loading=true);
          final u=userC.text.trim().toUpperCase(); final p=passC.text.trim();
          bool found=false;
          try{ final t=schoolTeachers.firstWhere((e)=>e.username==u&&e.password==p); setState((){ currentTeacher=t; }); found=true; ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text("Welcome ${t.name}"))); Navigator.pop(context); }catch(e){}
          if(!found){
            try{ final snap=await FirebaseFirestore.instance.collection('school_teachers').doc(u).get(); if(snap.exists){ final d=snap.data()!; if(d['password']==p){ final t=Teacher(name:d['name'], username:d['username'], password:d['password'], assignedClasses:List<String>.from(d['classes']??[]), assignedSubjects:List<String>.from(d['subjects']??[])); if(!schoolTeachers.any((e)=>e.username==t.username)) schoolTeachers.add(t); await saveTeachersOffline(); setState(()=>currentTeacher=t); found=true; ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text("Welcome ${t.name}"))); Navigator.pop(context); } } }catch(e){}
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
          const SizedBox(height:12), const Text("Contact Principal for Admin access", textAlign:TextAlign.center, style:TextStyle(fontSize:11,color:Colors.black54)),
        ])),
        const SizedBox(height:18), const Text("FSTC Jalingo  •  Jalingo - Taraba State", style:TextStyle(fontSize:11,color:Colors.black45, fontWeight:FontWeight.w600)),
      ])));
  }
}
class StudentsScreen extends StatefulWidget { const StudentsScreen({super.key}); @override State<StudentsScreen> createState()=>_StudentsScreenState(); }
class _StudentsScreenState extends State<StudentsScreen>{
  String filterClass='All';
  @override void initState(){ super.initState(); final allowed = allowedClassesForCurrentUser(); if(!isAdminLoggedIn && allowed.isNotEmpty) filterClass = allowed.first; else if(isAdminLoggedIn && adminDashboardFilter!='All') filterClass = adminDashboardFilter; }
  @override Widget build(BuildContext context){
    final allowed = allowedClassesForCurrentUser();
    final baseList = isAdminLoggedIn ? schoolStudents : schoolStudents.where((s)=> allowed.contains(s.studentClass)).toList();
    final list = (filterClass=='All' && isAdminLoggedIn) ? baseList : baseList.where((s)=> s.studentClass==filterClass).toList();
    final dropdownItems = isAdminLoggedIn ? ['All',...schoolClasses] : allowed;
    return Scaffold(appBar:AppBar(title:Text(isAdminLoggedIn ? "Students - All" : "My Students - ${currentTeacher?.name ?? ''}"), actions:[if(isAdminLoggedIn) IconButton(icon:const Icon(Icons.file_download), onPressed:() async{ final f=await exportResultsToExcel(filterClass=='All'?'SS1A':filterClass); await Share.shareXFiles([XFile(f.path)]); })]),
      floatingActionButton: isAdminLoggedIn ? FloatingActionButton(onPressed:()=>_addStudent(), child:const Icon(Icons.add)) : null,
      body:Column(children:[
        if(!isAdminLoggedIn) Container(width:double.infinity, padding:const EdgeInsets.all(10), color:Colors.blue.shade50, child:Text("View only - My Classes: ${allowed.join(', ')} - Only Admin can Add / Delete", textAlign:TextAlign.center, style:const TextStyle(fontSize:12, fontWeight:FontWeight.bold, color:Colors.blue))),
        Padding(padding:const EdgeInsets.all(12), child:DropdownButtonFormField<String>(value:dropdownItems.contains(filterClass)?filterClass:dropdownItems.first, decoration:const InputDecoration(labelText:"Filter by Class", border:OutlineInputBorder()), items:dropdownItems.map((c)=>DropdownMenuItem(value:c, child:Text(c))).toList(), onChanged:(v)=>setState(()=>filterClass=v!))),
        Expanded(child:ListView.builder(itemCount:list.length, itemBuilder:(c,i){ final s=list[i]; return Card(child:ListTile(leading:CircleAvatar(child:Text(s.name[0])), title:Text(s.name, style:const TextStyle(fontWeight:FontWeight.bold)), subtitle:Text("${s.admissionNo} - ${s.studentClass} - ${s.gender}\nParent: ${s.parentPhone}"), isThreeLine:true, trailing:Row(mainAxisSize:MainAxisSize.min, children:[IconButton(icon:const Icon(Icons.picture_as_pdf), onPressed:()=>printOneStudentReport(s)), IconButton(icon:const Icon(Icons.share), onPressed:()=>shareOneStudentPdf(s)), if(isAdminLoggedIn) IconButton(icon:const Icon(Icons.delete, color:Colors.red), onPressed:() async{ setState(()=>schoolStudents.remove(s)); await saveSchoolDataOffline(); })]), onTap:()=>_editStudent(s))); })),
      ]));
  }
  void _addStudent() async {
    if(!isAdminLoggedIn){ ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text("Only Admin can add students."))); return; }
    final nameC=TextEditingController(); final admC=TextEditingController(); final phoneC=TextEditingController(); String cls=schoolClasses[0]; String gender='Male';
    final ok=await showDialog<bool>(context:context, builder:(c)=>AlertDialog(title:const Text("Add Student - Admin Only"), content:SingleChildScrollView(child:Column(children:[TextField(controller:nameC, decoration:const InputDecoration(labelText:"Full Name")), TextField(controller:admC, decoration:const InputDecoration(labelText:"Admission No")), TextField(controller:phoneC, keyboardType:TextInputType.phone, decoration:const InputDecoration(labelText:"Parent Phone")), DropdownButtonFormField(value:cls, items:schoolClasses.map((e)=>DropdownMenuItem(value:e, child:Text(e))).toList(), onChanged:(v)=>cls=v!), DropdownButtonFormField(value:gender, items:['Male','Female'].map((e)=>DropdownMenuItem(value:e, child:Text(e))).toList(), onChanged:(v)=>gender=v!)])),
      actions:[TextButton(onPressed:()=>Navigator.pop(c,false), child:const Text("Cancel")), ElevatedButton(onPressed:()=>Navigator.pop(c,true), child:const Text("Save"))]));
    if(ok==true&&nameC.text.isNotEmpty){ setState(()=>schoolStudents.add(Student(name:nameC.text, admissionNo:admC.text, studentClass:cls, gender:gender, parentPhone:phoneC.text))); await saveSchoolDataOffline(); }
  }
  void _editStudent(Student s) async {
    final noteC=TextEditingController(text:s.teacherNote); final remarkC=TextEditingController(text:s.teacherRemark);
    final ok=await showDialog<bool>(context:context, builder:(c)=>AlertDialog(title:Text(s.name), content:Column(mainAxisSize:MainAxisSize.min, children:[TextField(controller:remarkC, decoration:const InputDecoration(labelText:"Teacher Remark")), TextField(controller:noteC, decoration:const InputDecoration(labelText:"Teacher Note"))]), actions:[TextButton(onPressed:()=>Navigator.pop(c,false), child:const Text("Cancel")), ElevatedButton(onPressed:()=>Navigator.pop(c,true), child:const Text("Save"))]));
    if(ok==true){ setState(()=>{ s.teacherRemark=remarkC.text, s.teacherNote=noteC.text }); await saveSchoolDataOffline(); }
  }
}
class AttendanceScreen extends StatefulWidget { const AttendanceScreen({super.key}); @override State<AttendanceScreen> createState()=>_AttendanceScreenState(); }
class _AttendanceScreenState extends State<AttendanceScreen>{
  late String cls;
  @override void initState(){ super.initState(); final allowed=allowedClassesForCurrentUser(); if(isAdminLoggedIn && adminDashboardFilter!='All') { cls = adminDashboardFilter; } else { cls = allowed.isNotEmpty ? allowed.first : 'SS1A'; } }
  @override Widget build(BuildContext context){
    final allowed = allowedClassesForCurrentUser();
    final key="${todayKey()}_$cls"; final present=attendanceMap[key]??[]; final students=schoolStudents.where((s)=>s.studentClass==cls).toList();
    return Scaffold(appBar:AppBar(title:Text("Attendance - $cls - ${todayDisplay()}"), actions:[if(isAdminLoggedIn) IconButton(icon:const Icon(Icons.file_download), onPressed:() async{ final f=await exportAttendanceToExcel(todayKey(), cls); await Share.shareXFiles([XFile(f.path)]); }), IconButton(icon:const Icon(Icons.cloud_download), onPressed:() async{ await loadAttendanceFromFirebase(todayKey(), cls); setState((){}); })]),
      body:Column(children:[
        Padding(padding:const EdgeInsets.all(12), child:DropdownButtonFormField(value:allowed.contains(cls)?cls:allowed.first, decoration:const InputDecoration(labelText:"Filter by Class", border:OutlineInputBorder()), items:allowed.map((e)=>DropdownMenuItem(value:e, child:Text(e))).toList(), onChanged:(v)=>setState(()=>cls=v!))),
        Padding(padding:const EdgeInsets.symmetric(horizontal:12), child:Text("${present.length} / ${students.length} Present", style:const TextStyle(fontWeight:FontWeight.bold))),
        Expanded(child:ListView.builder(itemCount:students.length, itemBuilder:(c,i){ final s=students[i]; final isPresent=present.contains(s.admissionNo); return CheckboxListTile(value:isPresent, title:Text(s.name), subtitle:Text(s.admissionNo), onChanged:(v) async{ setState((){ if(v==true){ present.add(s.admissionNo); pendingSyncAttendance.add({'date':todayKey(),'class':cls,'adm':s.admissionNo,'name':s.name}); } else { present.remove(s.admissionNo); } attendanceMap[key]=present; }); await saveAttendanceOffline(); }); })),
        Padding(padding:const EdgeInsets.all(12), child:SizedBox(width:double.infinity, child:ElevatedButton(onPressed:() async{ final n=await syncAttendanceToFirebase(); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(n>0?"$n synced":"Saved offline"))); setState((){}); }, child:const Text("SAVE & SYNC")))),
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
        Expanded(child:ListView.builder(itemCount:students.length, itemBuilder:(c,i){ final s=students[i]; final existing=resultScores[s.admissionNo]?[subj]; return Card(child:Padding(padding:const EdgeInsets.all(12), child:Row(children:[Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start, children:[Text(s.name, style:const TextStyle(fontWeight:FontWeight.bold)), Text(s.admissionNo, style:const TextStyle(fontSize:11,color:Colors.black54))])), Expanded(child:scoreText(existing)), IconButton(icon:const Icon(Icons.edit), onPressed:()=>_enterScore(s))] ))); })),
        Padding(padding:const EdgeInsets.all(12), child:Row(children:[Expanded(child:ElevatedButton(onPressed:()=>printAllStudentsInClass(cls), child:const Text("PRINT ALL"))), const SizedBox(width:8), Expanded(child:OutlinedButton(onPressed:()=>shareAllReportsToParents(cls, context), child:const Text("SEND TO PARENTS")))])),
      ]));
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
    return Scaffold(appBar:AppBar(title:const Text("ID Cards - Admin"), actions:[IconButton(icon:const Icon(Icons.swap_horiz), onPressed:() async{ setState(()=>schoolIdCardStyle=schoolIdCardStyle==IdCardStyle.vertical?IdCardStyle.horizontal:IdCardStyle.vertical); await saveSchoolDataOffline(); })]),
      body:Column(children:[
        Padding(padding:const EdgeInsets.all(12), child:DropdownButtonFormField(value:filterClass, decoration:const InputDecoration(labelText:"Filter by Class", border:OutlineInputBorder()), items:['All',...schoolClasses].map((c)=>DropdownMenuItem(value:c, child:Text(c))).toList(), onChanged:(v)=>setState(()=>filterClass=v!))),
        Padding(padding:const EdgeInsets.symmetric(horizontal:12), child:Row(children:[ Expanded(child:ElevatedButton.icon(icon:const Icon(Icons.print), label:Text("PRINT ALL - $filterClass"), style:ElevatedButton.styleFrom(backgroundColor:Colors.teal, foregroundColor:Colors.white), onPressed:()=>printAllIdCardsInClass(filterClass))), const SizedBox(width:8), Expanded(child:OutlinedButton.icon(icon:const Icon(Icons.share), label:const Text("SHARE ALL PDF"), onPressed:()=>shareAllIdCardsPdf(filterClass))), ])),
        const SizedBox(height:8),
        Expanded(child:ListView.builder(itemCount:list.length, itemBuilder:(c,i){ final s=list[i]; return Card(child:ListTile(leading:CircleAvatar(backgroundImage:AssetImage(appLogo)), title:Text(s.name), subtitle:Text("${s.admissionNo} - ${s.studentClass}"), trailing:Row(mainAxisSize:MainAxisSize.min, children:[IconButton(icon:const Icon(Icons.print, color:Colors.teal), onPressed:()=>printOneIdCard(s)), IconButton(icon:const Icon(Icons.share, color:Colors.blue), onPressed:()=>shareOneIdCardPdf(s))]), onTap:()=>Navigator.push(context, MaterialPageRoute(builder:(_)=>IdCardDetailScreen(student:s))))); })),
      ]));
  }
}
class IdCardDetailScreen extends StatelessWidget {
  final Student student; const IdCardDetailScreen({super.key, required this.student});
  @override Widget build(BuildContext context){
    final isVertical=schoolIdCardStyle==IdCardStyle.vertical;
    return Scaffold(appBar:AppBar(title:Text(student.name), actions:[IconButton(icon:const Icon(Icons.share), onPressed:()=>shareOneIdCardPdf(student))]),
      body:Center(child:Column(mainAxisSize:MainAxisSize.min, children:[
        Container(width:isVertical?320:520, height:isVertical?520:320, padding:const EdgeInsets.all(16), decoration:BoxDecoration(color:Colors.white, borderRadius:BorderRadius.circular(16), border:Border.all(color:Colors.green, width:2)), child:isVertical?Column(children:[Image.asset(appLogo, width:90,height:90), const Text("FSTC JALINGO", style:TextStyle(fontWeight:FontWeight.w900,color:Colors.green)), Text(student.name, style:const TextStyle(fontSize:20,fontWeight:FontWeight.bold)), Text(student.admissionNo), Text(student.studentClass), Text("Session: $currentSession"), const SizedBox(height:10), QrImageView(data:student.admissionNo, size:120), const Text("Scan for Attendance", style:TextStyle(fontSize:11)), const Spacer(), const Text("Principal Signature: __________", style:TextStyle(fontSize:11))]):Row(children:[Expanded(child:Column(mainAxisAlignment:MainAxisAlignment.center, children:[Image.asset(appLogo, width:80,height:80), Text(student.name, style:const TextStyle(fontWeight:FontWeight.bold)), Text(student.admissionNo), Text(student.studentClass)])), QrImageView(data:student.admissionNo, size:130)])),
        const SizedBox(height:20),
        Row(children:[ Expanded(child:ElevatedButton.icon(icon:const Icon(Icons.print), label:const Text("PRINT THIS ONE"), style:ElevatedButton.styleFrom(backgroundColor:Colors.teal, foregroundColor:Colors.white), onPressed:()=>printOneIdCard(student))), const SizedBox(width:8), Expanded(child:OutlinedButton.icon(icon:const Icon(Icons.share), label:const Text("SHARE PDF"), onPressed:()=>shareOneIdCardPdf(student))), ]),
        const SizedBox(height:12),
        SizedBox(width:double.infinity, child:ElevatedButton.icon(icon:const Icon(Icons.print), label:Text("PRINT ALL - ${student.studentClass}"), onPressed:()=>printAllIdCardsInClass(student.studentClass))),
      ])));
  }
}
class QrScanScreen extends StatefulWidget { const QrScanScreen({super.key}); @override State<QrScanScreen> createState()=>_QrScanScreenState(); }
class _QrScanScreenState extends State<QrScanScreen>{
  String? lastScanned;
  @override Widget build(BuildContext context){
    return Scaffold(appBar:AppBar(title:const Text("Scan ID - Attendance")),
      body:Column(children:[
        Expanded(child:MobileScanner(onDetect:(cap){ final code=cap.barcodes.first.rawValue; if(code!=null&&code!=lastScanned){ setState(()=>lastScanned=code); _markAttendance(code); } })),
        Padding(padding:const EdgeInsets.all(16), child:Text(lastScanned==null?"Point camera at student QR": "Scanned: $lastScanned", style:const TextStyle(fontWeight:FontWeight.bold))),
        if(lastScanned!=null) Padding(padding:const EdgeInsets.all(12), child:ElevatedButton(onPressed:() async{ final n=await syncAttendanceToFirebase(); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(n>0?"$n synced":"Saved offline"))); }, child:const Text("SAVE & SYNC"))),
      ]));
  }
  void _markAttendance(String adm) async {
    final s=schoolStudents.where((e)=>e.admissionNo==adm).toList();
    if(s.isEmpty){ ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text("Student not found"))); return; }
    final student=s.first; final key="${todayKey()}_${student.studentClass}"; final present=attendanceMap[key]??[];
    if(!present.contains(adm)){ present.add(adm); attendanceMap[key]=present; pendingSyncAttendance.add({'date':todayKey(),'class':student.studentClass,'adm':adm,'name':student.name}); await saveAttendanceOffline(); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text("${student.name} marked Present"))); } else { ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text("${student.name} already present"))); }
  }
}

class AdminScreen extends StatefulWidget { const AdminScreen({super.key}); @override State<AdminScreen> createState()=>_AdminScreenState(); }
class _AdminScreenState extends State<AdminScreen>{
  Widget _sectionCard({required String title, required IconData icon, required Color color, required List<Widget> children}){
    return Container(width:double.infinity, margin:const EdgeInsets.only(bottom:14), padding:const EdgeInsets.all(14), decoration:BoxDecoration(color:Colors.white, borderRadius:BorderRadius.circular(14), border:Border.all(color:Colors.grey.shade200), boxShadow:[BoxShadow(color:Colors.black.withOpacity(0.03), blurRadius:6, offset:const Offset(0,2))]), child:Column(crossAxisAlignment:CrossAxisAlignment.start, children:[ Row(children:[ Container(padding:const EdgeInsets.all(8), decoration:BoxDecoration(color:color.withOpacity(0.12), borderRadius:BorderRadius.circular(9)), child:Icon(icon, color:color, size:20)), const SizedBox(width:10), Text(title, style:const TextStyle(fontWeight:FontWeight.bold, fontSize:16)) ]), const SizedBox(height:12), ...children ]));
  }
  @override Widget build(BuildContext context){
    if(!isAdminLoggedIn){ return Scaffold(appBar:AppBar(title:const Text("Admin - Locked")), body:Center(child:Column(mainAxisSize:MainAxisSize.min, children:[const Icon(Icons.lock, size:60, color:Colors.grey), const Text("Please login as Admin first"), const SizedBox(height:12), ElevatedButton(onPressed:()=>Navigator.pushReplacement(context, MaterialPageRoute(builder:(_)=>const AdminLoginScreen())), child:const Text("GO TO ADMIN LOGIN"))]))); }
    return Scaffold(backgroundColor:const Color(0xFFF7FBF7), appBar:AppBar(title:Text("Admin Settings - ${currentAdminName ?? 'Admin'}"), backgroundColor:Colors.white, foregroundColor:Colors.black, elevation:0, actions:[IconButton(icon:const Icon(Icons.logout, color:Colors.red), onPressed:(){ setState((){ isAdminLoggedIn=false; currentAdminName=null; currentAdminUsername=null; currentAdminDocId=null; }); Navigator.pop(context); })]),
      body:SingleChildScrollView(padding:const EdgeInsets.all(16), child:Column(children:[
        Container(width:double.infinity, padding:const EdgeInsets.all(14), decoration:BoxDecoration(color:Colors.green, borderRadius:BorderRadius.circular(14)), child:Row(children:[ const CircleAvatar(radius:26, backgroundColor:Colors.white, child:Icon(Icons.admin_panel_settings, color:Colors.green, size:28)), const SizedBox(width:12), Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start, children:[ Text(currentAdminName ?? 'Admin', style:const TextStyle(color:Colors.white, fontWeight:FontWeight.bold, fontSize:17)), Text("Username: ${currentAdminUsername ?? ''}  •  $currentTerm - $currentSession", style:const TextStyle(color:Colors.white70, fontSize:12)), const Text("Jalingo - Taraba State", style:TextStyle(color:Colors.white70, fontSize:11)) ])), IconButton(onPressed:()=>_changePassword(), icon:const Icon(Icons.lock_reset, color:Colors.white)) ])),
        const SizedBox(height:14),
        _sectionCard(title:"College Settings", icon:Icons.school, color:Colors.green, children:[
          Row(children:[ Expanded(child:DropdownButtonFormField<String>(value:currentTerm, decoration:const InputDecoration(labelText:"Term", border:OutlineInputBorder()), items:['1st Term','2nd Term','3rd Term'].map((e)=>DropdownMenuItem(value:e, child:Text(e))).toList(), onChanged:(v) async{ setState(()=>currentTerm=v!); await saveSchoolDataOffline(); })), const SizedBox(width:10), Expanded(child:TextFormField(initialValue:currentSession, decoration:const InputDecoration(labelText:"Session e.g 2025/2026", border:OutlineInputBorder()), onChanged:(v){ currentSession=v; }, onFieldSubmitted:(v) async{ await saveSchoolDataOffline(); })) ]),
          const SizedBox(height:14),
          const Text("Classes", style:TextStyle(fontWeight:FontWeight.bold, fontSize:14)),
          const SizedBox(height:6),
          Wrap(spacing:8, runSpacing:8, children:[ for(var c in schoolClasses) Chip(label:Text(c, style:const TextStyle(fontWeight:FontWeight.bold)), backgroundColor:Colors.blue.shade50, deleteIcon:const Icon(Icons.close, size:16), onDeleted:() async{ setState(()=>schoolClasses.remove(c)); if(adminDashboardFilter==c) adminDashboardFilter='All'; await saveSchoolDataOffline(); },), ActionChip(label:const Text("+ ADD CLASS"), backgroundColor:Colors.green, labelStyle:const TextStyle(color:Colors.white, fontWeight:FontWeight.bold), onPressed:()=>_addClass()) ]),
          const SizedBox(height:14),
          const Text("Subjects", style:TextStyle(fontWeight:FontWeight.bold, fontSize:14)),
          const SizedBox(height:6),
          Wrap(spacing:8, runSpacing:8, children:[ for(var s in schoolSubjects) Chip(label:Text(s), backgroundColor:Colors.purple.shade50, deleteIcon:const Icon(Icons.close, size:16), onDeleted:() async{ setState(()=>schoolSubjects.remove(s)); await saveSchoolDataOffline(); },), ActionChip(label:const Text("+ ADD SUBJECT"), backgroundColor:Colors.purple, labelStyle:const TextStyle(color:Colors.white, fontWeight:FontWeight.bold), onPressed:()=>_addSubject()) ]),
        ]),
        _sectionCard(title:"Students", icon:Icons.people, color:Colors.blue, children:[
          Row(children:[ Expanded(child:Text("${schoolStudents.length} students in ${schoolClasses.length} classes", style:const TextStyle(color:Colors.black54))), ElevatedButton.icon(icon:const Icon(Icons.people, size:18), label:const Text("MANAGE"), onPressed:() async{ await Navigator.push(context, MaterialPageRoute(builder:(_)=>const StudentsScreen())); setState((){}); }) ]),
        ]),
        _sectionCard(title:"Teachers - ${schoolTeachers.length}", icon:Icons.person, color:Colors.orange, children:[
          ...schoolTeachers.map((t)=>Container(margin:const EdgeInsets.only(bottom:8), padding:const EdgeInsets.all(10), decoration:BoxDecoration(color:Colors.grey.shade50, borderRadius:BorderRadius.circular(10)), child:Row(children:[ CircleAvatar(child:Text(t.name.isNotEmpty?t.name[0]:'T')), const SizedBox(width:10), Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start, children:[ Text(t.name, style:const TextStyle(fontWeight:FontWeight.bold)), Text("${t.username}  •  Pass: ${t.password}", style:const TextStyle(fontSize:11, color:Colors.black54)), Text("${t.assignedClasses.join(', ')}  •  ${t.assignedSubjects.join(', ')}", style:const TextStyle(fontSize:11, color:Colors.black54)) ])), IconButton(icon:const Icon(Icons.edit, color:Colors.blue), onPressed:()=>_editTeacher(t)), IconButton(icon:const Icon(Icons.delete, color:Colors.red), onPressed:() async{ setState(()=>schoolTeachers.remove(t)); await saveTeachersOffline(); }) ]))),
          SizedBox(width:double.infinity, child:ElevatedButton.icon(icon:const Icon(Icons.person_add), label:const Text("ADD TEACHER"), style:ElevatedButton.styleFrom(backgroundColor:Colors.orange, foregroundColor:Colors.white), onPressed:()=>_addTeacher())),
        ]),
        _sectionCard(title:"Admins & Security", icon:Icons.security, color:Colors.red, children:[
          SizedBox(width:double.infinity, child:OutlinedButton.icon(icon:const Icon(Icons.lock_reset), label:const Text("CHANGE MY PASSWORD"), onPressed:()=>_changePassword())),
          const SizedBox(height:8),
          SizedBox(width:double.infinity, child:ElevatedButton.icon(icon:const Icon(Icons.admin_panel_settings), label:const Text("ADD NEW ADMIN"), style:ElevatedButton.styleFrom(backgroundColor:Colors.grey.shade800, foregroundColor:Colors.white), onPressed:()=>_addAdmin())),
        ]),
        SizedBox(width:double.infinity, child:ElevatedButton(onPressed:() async{ await saveSchoolDataOffline(); await saveTeachersOffline(); ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text("All Saved"))); setState((){}); }, child:const Text("SAVE ALL"))),
        const SizedBox(height:20),
      ])));
  }
  void _addClass() async {
    final c=TextEditingController();
    final ok=await showDialog<bool>(context:context, builder:(ctx)=>AlertDialog(title:const Text("Add New Class"), content:TextField(controller:c, decoration:const InputDecoration(labelText:"e.g SS3B, JSS1A, SS2C", border:OutlineInputBorder()), textCapitalization:TextCapitalization.characters), actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false), child:const Text("Cancel")), ElevatedButton(onPressed:()=>Navigator.pop(ctx,true), child:const Text("ADD"))]));
    if(ok==true && c.text.trim().isNotEmpty){ final v=c.text.trim().toUpperCase(); if(!schoolClasses.contains(v)){ setState(()=>schoolClasses.add(v)); await saveSchoolDataOffline(); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text("Class $v added"))); } else { ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text("Class already exists"))); } }
  }
  void _addSubject() async {
    final c=TextEditingController();
    final ok=await showDialog<bool>(context:context, builder:(ctx)=>AlertDialog(title:const Text("Add New Subject"), content:TextField(controller:c, decoration:const InputDecoration(labelText:"e.g Further Maths, ICT, Hausa", border:OutlineInputBorder()), textCapitalization:TextCapitalization.words), actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false), child:const Text("Cancel")), ElevatedButton(onPressed:()=>Navigator.pop(ctx,true), child:const Text("ADD"))]));
    if(ok==true && c.text.trim().isNotEmpty){ String v=c.text.trim(); v=v[0].toUpperCase()+v.substring(1); if(!schoolSubjects.contains(v)){ setState(()=>schoolSubjects.add(v)); await saveSchoolDataOffline(); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text("Subject $v added"))); } }
  }
  void _addTeacher() async {
    final nC=TextEditingController(); final uC=TextEditingController(); final pC=TextEditingController();
    List<String> selClasses=[]; List<String> selSubjects=[];
    final ok=await showDialog<bool>(context:context, builder:(c)=>StatefulBuilder(builder:(ctx,setD)=>AlertDialog(title:const Text("Add Teacher"), content:SingleChildScrollView(child:Column(crossAxisAlignment:CrossAxisAlignment.start, children:[ TextField(controller:nC, decoration:const InputDecoration(labelText:"Full Name")), const SizedBox(height:8), TextField(controller:uC, decoration:const InputDecoration(labelText:"Username e.g MUSA")), const SizedBox(height:8), TextField(controller:pC, decoration:const InputDecoration(labelText:"Password")), const SizedBox(height:12), const Text("Classes - tap to select", style:TextStyle(fontWeight:FontWeight.bold)), Wrap(spacing:6, children:[ for(var cl in schoolClasses) FilterChip(label:Text(cl), selected:selClasses.contains(cl), onSelected:(v)=>setD(()=> v? selClasses.add(cl) : selClasses.remove(cl)) ) ]), const SizedBox(height:10), const Text("Subjects - tap to select", style:TextStyle(fontWeight:FontWeight.bold)), Wrap(spacing:6, children:[ for(var sb in schoolSubjects) FilterChip(label:Text(sb), selected:selSubjects.contains(sb), onSelected:(v)=>setD(()=> v? selSubjects.add(sb) : selSubjects.remove(sb)) ) ]) ])), actions:[TextButton(onPressed:()=>Navigator.pop(c,false), child:const Text("Cancel")), ElevatedButton(onPressed:()=>Navigator.pop(c,true), child:const Text("Save"))])));
    if(ok==true&&nC.text.isNotEmpty){
      final newTeacher = Teacher(name:nC.text, username:uC.text.trim().toUpperCase(), password:pC.text.trim(), assignedClasses:selClasses.isEmpty?[schoolClasses[0]]:selClasses, assignedSubjects:selSubjects.isEmpty?[schoolSubjects[0]]:selSubjects);
      schoolTeachers.removeWhere((e)=>e.username==newTeacher.username);
      setState(()=>schoolTeachers.add(newTeacher));
      await saveTeachersOffline();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Teacher ${newTeacher.name} added & saved to Firebase - Can login now")));
    }
  }
  void _editTeacher(Teacher t) async {
    final nC=TextEditingController(text:t.name); final uC=TextEditingController(text:t.username); final pC=TextEditingController(text:t.password);
    List<String> selClasses=List.from(t.assignedClasses); List<String> selSubjects=List.from(t.assignedSubjects);
    final ok=await showDialog<bool>(context:context, builder:(c)=>StatefulBuilder(builder:(ctx,setD)=>AlertDialog(title:Text("Edit - ${t.name}"), content:SingleChildScrollView(child:Column(crossAxisAlignment:CrossAxisAlignment.start, children:[ TextField(controller:nC, decoration:const InputDecoration(labelText:"Full Name")), const SizedBox(height:8), TextField(controller:uC, decoration:const InputDecoration(labelText:"Username")), const SizedBox(height:8), TextField(controller:pC, decoration:const InputDecoration(labelText:"Password")), const SizedBox(height:12), const Text("Classes", style:TextStyle(fontWeight:FontWeight.bold)), Wrap(spacing:6, children:[ for(var cl in schoolClasses) FilterChip(label:Text(cl), selected:selClasses.contains(cl), onSelected:(v)=>setD(()=> v? selClasses.add(cl) : selClasses.remove(cl)) ) ]), const SizedBox(height:10), const Text("Subjects", style:TextStyle(fontWeight:FontWeight.bold)), Wrap(spacing:6, children:[ for(var sb in schoolSubjects) FilterChip(label:Text(sb), selected:selSubjects.contains(sb), onSelected:(v)=>setD(()=> v? selSubjects.add(sb) : selSubjects.remove(sb)) ) ]) ])), actions:[TextButton(onPressed:()=>Navigator.pop(c,false), child:const Text("Cancel")), ElevatedButton(onPressed:()=>Navigator.pop(c,true), child:const Text("SAVE"))])));
    if(ok==true){ setState(()=>{ t.name=nC.text, t.username=uC.text.trim().toUpperCase(), t.password=pC.text.trim(), t.assignedClasses=selClasses, t.assignedSubjects=selSubjects }); await saveTeachersOffline(); ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text("Teacher updated & saved to Firebase"))); }
  }
  void _addAdmin() async {
    final nC=TextEditingController(); final uC=TextEditingController(); final pC=TextEditingController();
    final ok=await showDialog<bool>(context:context, builder:(c)=>AlertDialog(title:const Text("Add New Admin"), content:Column(mainAxisSize:MainAxisSize.min, children:[TextField(controller:nC, decoration:const InputDecoration(labelText:"Admin Full Name")), TextField(controller:uC, decoration:const InputDecoration(labelText:"Username e.g PRINCIPAL")), TextField(controller:pC, decoration:const InputDecoration(labelText:"Password"))]), actions:[TextButton(onPressed:()=>Navigator.pop(c,false), child:const Text("Cancel")), ElevatedButton(onPressed:()=>Navigator.pop(c,true), child:const Text("Save to Firebase"))]));
    if(ok==true&&uC.text.isNotEmpty&&pC.text.isNotEmpty){ await saveNewAdminToFirebase(uC.text, pC.text, nC.text.isEmpty ? uC.text : nC.text); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text("Admin ${uC.text.toUpperCase()} saved to Firebase"))); }
  }
  void _changePassword() async {
    final oldC=TextEditingController(); final newC=TextEditingController(); final confirmC=TextEditingController();
    bool showOld=false; bool showNew=false; bool showConfirm=false;
    final ok=await showDialog<bool>(context:context, builder:(c)=>StatefulBuilder(builder:(ctx, setD){
      return AlertDialog(title:const Text("Change My Password"), content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min, children:[
        Text("Admin: ${currentAdminUsername ?? ''}", style:const TextStyle(fontWeight:FontWeight.bold)),
        const SizedBox(height:12),
        TextField(controller:oldC, obscureText:!showOld, decoration:InputDecoration(labelText:"Old Password", border:const OutlineInputBorder(), suffixIcon:IconButton(icon:Icon(showOld?Icons.visibility_off:Icons.visibility), onPressed:()=>setD(()=>showOld=!showOld)))),
        const SizedBox(height:10),
        TextField(controller:newC, obscureText:!showNew, decoration:InputDecoration(labelText:"New Password", border:const OutlineInputBorder(), suffixIcon:IconButton(icon:Icon(showNew?Icons.visibility_off:Icons.visibility), onPressed:()=>setD(()=>showNew=!showNew)))),
        const SizedBox(height:10),
        TextField(controller:confirmC, obscureText:!showConfirm, decoration:InputDecoration(labelText:"Confirm New Password", border:const OutlineInputBorder(), suffixIcon:IconButton(icon:Icon(showConfirm?Icons.visibility_off:Icons.visibility), onPressed:()=>setD(()=>showConfirm=!showConfirm)))),
      ])),
      actions:[TextButton(onPressed:()=>Navigator.pop(c,false), child:const Text("Cancel")), ElevatedButton(style:ElevatedButton.styleFrom(backgroundColor:Colors.orange), onPressed:(){
        if(oldC.text.isEmpty || newC.text.isEmpty || confirmC.text.isEmpty){ ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text("Fill all 3 fields"))); return; }
        if(newC.text != confirmC.text){ ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text("New passwords do not match"))); return; }
        if(newC.text.length < 4){ ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text("New password must be at least 4 characters"))); return; }
        Navigator.pop(c,true);
      }, child:const Text("CHANGE PASSWORD", style:TextStyle(color:Colors.white)))]);
    }));
    if(ok==true){
      final isOldCorrect = await checkAdminLogin(currentAdminUsername ?? '', oldC.text);
      if(!isOldCorrect){ ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text("Old password is WRONG - not changed"))); return; }
      final success = await changeAdminPassword(oldC.text, newC.text);
      if(success){ ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text("Password changed! Use new password next time. Saved to Firebase."))); }
      else { ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text("Failed - Check internet and try again"))); }
    }
  }
}
class AboutScreen extends StatelessWidget { const AboutScreen({super.key}); @override Widget build(BuildContext context){
  return Scaffold(appBar:AppBar(title:const Text("About")), body:Padding(padding:const EdgeInsets.all(20), child:Column(children:[
    Image.asset(appLogo, width:120, height:120),
    const SizedBox(height:16), const Text("FSTC JALINGO", style:TextStyle(fontSize:24, fontWeight:FontWeight.bold, color:Colors.green)),
    Text(schoolName, textAlign:TextAlign.center),
    const Text("Jalingo - Taraba State", textAlign:TextAlign.center, style:TextStyle(color:Colors.black54)),
    const SizedBox(height:12), Text("$currentTerm - $currentSession", style:const TextStyle(fontWeight:FontWeight.bold)),
    const SizedBox(height:12), const Text("College App - Offline + Auto Sync\nAdmin controls everything. Teacher handles only his classes.", textAlign:TextAlign.center, style:TextStyle(color:Colors.black54)),
  ])));
}}
