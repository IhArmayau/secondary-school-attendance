import 'dart:convert';
import 'dart:io';
import 'package:excel/excel.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

// ================= GLOBALS =================
const String appLogo = 'assets/icon/fstc_logo.jpeg';
const String schoolNameCaps = 'FEDERAL SCIENCE AND TECHNICAL COLLEGE, JALINGO';
const String schoolAddress = 'P.M.B. 1038, Jalingo, Taraba State';
const Color kGreen = Color(0xFF0F5B2E);

String currentTerm = '1st Term';
String currentSession = '2025/2026';
String idCardValidTill = 'June 2028';
String schoolEmergencyNumber = '08065395103';
enum IdCardStyle { horizontal, vertical }
IdCardStyle schoolIdCardStyle = IdCardStyle.vertical;

List<String> schoolClasses = ['SS1A','SS1B','SS1C','SS2A','SS2B','SS2C'];
List<String> schoolSubjects = ['English','Mathematics','Biology','Chemistry','Physics','Further Maths','Civic','Economics'];
List<Student> schoolStudents = [
  Student(name: 'Amina Bello', admissionNo: 'FSTC/JAL/025', studentClass: 'SS1A', gender: 'Female', parentPhone: '08030000000'),
  Student(name: 'Musa Ibrahim', admissionNo: 'FSTC/JAL/026', studentClass: 'SS1A', gender: 'Male', parentPhone: '08031111111'),
];
List<Teacher> schoolTeachers = [
  Teacher(name: 'Mrs. Amina Yusuf', username: 'AMINA', password: '1234', assignedClasses: ['SS1A','SS2A'], assignedSubjects: ['English'], isClassTeacher: true),
  Teacher(name: 'Habibu', username: 'ARMAYAU', password: '1234', assignedClasses: ['SS1A'], assignedSubjects: ['English'], isClassTeacher: false),
  Teacher(name: 'Mr. John Okafor', username: 'JOHN', password: '1234', assignedClasses: ['SS1A','SS1B','SS2A'], assignedSubjects: ['Biology','Chemistry'], isClassTeacher: false),
  Teacher(name: 'Mr. Musa Ibrahim', username: 'MUSA', password: '1234', assignedClasses: ['SS1A','SS1B'], assignedSubjects: ['Mathematics'], isClassTeacher: false),
];
Map<String, Map<String, List<int>>> resultScores = {};
Map<String, List<String>> attendanceMap = {};
List<Map<String,dynamic>> pendingSyncAttendance = [];

bool isAdminLoggedIn = false;
bool isPrincipalLoggedIn = false;
String? currentAdminName;
Teacher? currentTeacher;

// ================= MODELS =================
class Student {
  String name; String admissionNo; String studentClass; String gender;
  String parentPhone; String teacherNote; String teacherRemark; String? photoPath;
  String classTeacherComment; String principalComment;
  Student({required this.name, required this.admissionNo, this.studentClass='', this.gender='Male', this.parentPhone='', this.teacherNote='', this.teacherRemark='', this.photoPath, this.classTeacherComment='', this.principalComment=''});
}
class Teacher {
  String name; String username; String password;
  List<String> assignedClasses; List<String> assignedSubjects; bool isClassTeacher;
  Teacher({required this.name, required this.username, required this.password, required this.assignedClasses, required this.assignedSubjects, this.isClassTeacher=false});
}

// ================= HELPERS =================
String getDisplayInitial(String name) => name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase();
String todayKey(){ final n=DateTime.now(); return "${n.year}-${n.month.toString().padLeft(2,'0')}-${n.day.toString().padLeft(2,'0')}"; }
int totalForStudent(String adm){ final m=resultScores[adm]??{}; int t=0; for(var v in m.values){ t+=v[0]+v[1]; } return t; }
double avgForStudent(String adm){ final m=resultScores[adm]??{}; if(m.isEmpty) return 0; return totalForStudent(adm)/m.length; }
int positionForStudent(Student s){ final list=schoolStudents.where((x)=>x.studentClass==s.studentClass).toList(); list.sort((a,b)=>totalForStudent(b.admissionNo).compareTo(totalForStudent(a.admissionNo))); for(int i=0;i<list.length;i++){ if(list[i].admissionNo==s.admissionNo) return i+1; } return 1; }
int totalInClass(String cls)=>schoolStudents.where((s)=>s.studentClass==cls).length;
String positionSuffix(int p){ if(p%100>=11 && p%100<=13) return "${p}th"; if(p%10==1) return "${p}st"; if(p%10==2) return "${p}nd"; if(p%10==3) return "${p}rd"; return "${p}th"; }
String gradeFor(int t){ if(t>=70) return 'A'; if(t>=60) return 'B'; if(t>=50) return 'C'; if(t>=40) return 'D'; if(t>=30) return 'E'; return 'F'; }
String remarkFor(int t){ if(t>=70) return 'Excellent'; if(t>=60) return 'Very Good'; if(t>=50) return 'Good'; if(t>=40) return 'Fair'; if(t>=30) return 'Pass'; return 'Fail'; }
String expiryForStudent(Student s)=>idCardValidTill;
String formatPhoneForWhatsApp(String p){ var d=p.replaceAll(RegExp(r'[^0-9]'), ''); if(d.startsWith('0')) d='234${d.substring(1)}'; if(!d.startsWith('234')) d='234$d'; return d; }
List<String> allowedClassesForCurrentUser(){ if(isAdminLoggedIn) return schoolClasses; return currentTeacher?.assignedClasses ?? []; }
List<String> allowedSubjectsForCurrentUser(){ if(isAdminLoggedIn) return schoolSubjects; return currentTeacher?.assignedSubjects ?? []; }
Future<bool> checkAdminLogin(String u,String p) async { if(u=='ADMIN' && p=='admin123'){ currentAdminName='ADMIN'; isPrincipalLoggedIn=false; return true; } if(u=='PRINCIPAL' && p=='principal123'){ currentAdminName='Principal'; isPrincipalLoggedIn=true; return true; } return false; }
Future<bool> changeAdminPassword(String oldP,String newP) async { return true; }
Future<void> saveNewAdminToFirebase(String u,String p,String n) async {}
Future<void> saveTeachersOffline() async { final pr=await SharedPreferences.getInstance(); await pr.setString('teachers', jsonEncode(schoolTeachers.map((t)=>{'name':t.name,'user':t.username,'pass':t.password,'cls':t.assignedClasses,'sub':t.assignedSubjects,'ct':t.isClassTeacher}).toList())); }

Future<pw.MemoryImage?> loadLogoForPdf() async { try{ final d=await DefaultAssetBundle.of(WidgetsBinding.instance.rootElement!).load(appLogo); return pw.MemoryImage(d.buffer.asUint8List()); }catch(e){ return null; } }
Future<pw.MemoryImage?> loadStudentPhotoForPdf(String? path) async { if(path==null) return null; try{ final f=File(path); if(!await f.exists()) return null; return pw.MemoryImage(await f.readAsBytes()); }catch(e){ return null; } }
pw.Widget pdfLogoWidget(pw.MemoryImage? logo, double size){ if(logo!=null) return pw.Image(logo, width: size, height: size); return pw.Container(width: size, height: size, decoration: pw.BoxDecoration(shape: pw.BoxShape.circle, border: pw.Border.all(color: PdfColors.green900, width: 1.5)), child: pw.Center(child: pw.Text('FSTC', style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: PdfColors.green900)))); }
pw.Widget pdfStudentPhotoWidget(pw.MemoryImage? photo, String name, double size){ if(photo!=null) return pw.Container(width: size, height: size, decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.green900, width: 1.2)), child: pw.Image(photo, fit: pw.BoxFit.cover)); return pw.Container(width: size, height: size, decoration: pw.BoxDecoration(shape: pw.BoxShape.circle, border: pw.Border.all(color: PdfColors.green900, width: 1.5)), child: pw.Center(child: pw.Text(getDisplayInitial(name), style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold, color: PdfColors.green900)))); }

void main(){ runApp(const SchoolApp()); }

// ================= WHATSAPP / REPORT =================
String whatsappMessageForStudent(Student s){
  final scores = resultScores[s.admissionNo] ?? {};
  final hasScores = scores.isNotEmpty;
  final total = hasScores ? totalForStudent(s.admissionNo).toString() : '-';
  final avg = hasScores ? avgForStudent(s.admissionNo).toStringAsFixed(1) : '-';
  final pos = hasScores ? "${positionSuffix(positionForStudent(s))} out of ${totalInClass(s.studentClass)}" : '-';
  return "Hello, this is FSTC Jalingo.\n\nReport Sheet for ${s.name} (${s.studentClass})\n$currentTerm - $currentSession\n\nTotal: $total | Average: $avg | Position: $pos\n\nClass Teacher Comment: ${s.classTeacherComment}\nPrincipal Comment: ${s.principalComment}\n\nPlease sign and return. Thank you.\nFSTC Jalingo";
}
Future<void> openWhatsAppForStudent(Student s, BuildContext context) async {
  if(s.parentPhone.isEmpty){ ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text("No parent phone provided"))); return; }
  final phone = formatPhoneForWhatsApp(s.parentPhone);
  final msg = whatsappMessageForStudent(s);
  final url = Uri.parse("https://wa.me/$phone?text=${Uri.encodeComponent(msg)}");
  try{ if(await canLaunchUrl(url)){ await launchUrl(url, mode: LaunchMode.externalApplication); return; } }catch(e){}
  await shareReportToParentWhatsApp(s);
}
pw.Page buildReportSheetPage(Student s, [pw.MemoryImage? logo, pw.MemoryImage? photo]){
  final scores=resultScores[s.admissionNo]??{};
  final total=totalForStudent(s.admissionNo);
  final hasScores = scores.isNotEmpty;
  final avg=hasScores ? avgForStudent(s.admissionNo) : 0.0;
  final pos=hasScores ? positionForStudent(s) : 0;
  final totalStudents=totalInClass(s.studentClass);
  return pw.Page(pageFormat:PdfPageFormat.a4, margin:const pw.EdgeInsets.all(20), build:(context){
    return pw.Column(crossAxisAlignment:pw.CrossAxisAlignment.start, children:[
      pw.Center(child: pdfLogoWidget(logo, 65)),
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
          pw.Text(scores.containsKey(subj) ? "${(scores[subj] as List)[0]}" : "-"),
          pw.Text(scores.containsKey(subj) ? "${(scores[subj] as List)[1]}" : "-"),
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
  final logo = await loadLogoForPdf(); final photo = await loadStudentPhotoForPdf(s.photoPath);
  final pdf=pw.Document(); pdf.addPage(buildReportSheetPage(s, logo, photo)); final bytes=await pdf.save(); final dir=await getTemporaryDirectory(); final f=File('${dir.path}/Report_${s.name.replaceAll(' ','_')}_${s.studentClass}.pdf'); await f.writeAsBytes(bytes); return f;
}
Future<void> shareReportToParentWhatsApp(Student s) async { final file=await makeReportPdfFile(s); await Share.shareXFiles([XFile(file.path)], text:whatsappMessageForStudent(s), subject:"Report Sheet - ${s.name}"); }
Future<void> shareAllReportsToParents(String cls, BuildContext context) async {
  final students=schoolStudents.where((s)=>s.studentClass==cls).toList();
  for(var s in students){ if(s.parentPhone.isEmpty) continue; ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text("Now sending: ${s.name}"))); await shareReportToParentWhatsApp(s); await Future.delayed(const Duration(seconds:1)); }
}
Widget scoreText(List? existing){
  if(existing==null) return const Text("-", style:TextStyle(fontWeight:FontWeight.bold,color:Colors.grey,fontSize:12));
  final total= (existing[0] as num).toInt() + (existing[1] as num).toInt();
  return Text("$total - ${gradeFor(total)}", style:const TextStyle(fontWeight:FontWeight.bold));
}
Future<void> printOneStudentReport(Student s) async { final logo=await loadLogoForPdf(); final photo = await loadStudentPhotoForPdf(s.photoPath); final pdf=pw.Document(); pdf.addPage(buildReportSheetPage(s, logo, photo)); await Printing.layoutPdf(onLayout:(format) async=>pdf.save()); }
Future<void> printAllStudentsInClass(String cls) async {
  final logo=await loadLogoForPdf(); final pdf=pw.Document(); final students=schoolStudents.where((s)=>s.studentClass==cls).toList(); students.sort((a,b)=>totalForStudent(b.admissionNo).compareTo(totalForStudent(a.admissionNo))); for(var s in students){ final photo = await loadStudentPhotoForPdf(s.photoPath); pdf.addPage(buildReportSheetPage(s, logo, photo)); } await Printing.layoutPdf(onLayout:(format) async=>pdf.save());
}
Future<void> shareOneStudentPdf(Student s) async { final file=await makeReportPdfFile(s); await Share.shareXFiles([XFile(file.path)], text:whatsappMessageForStudent(s)); }

// ================= ID CARD =================
pw.Widget buildIdCardFront(Student s, [pw.MemoryImage? logo, pw.MemoryImage? photo]){
  if(schoolIdCardStyle == IdCardStyle.horizontal){
    return pw.Container(width: 243, height: 153, padding: const pw.EdgeInsets.all(8), decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.green900, width: 1.5), borderRadius: pw.BorderRadius.circular(8), color: PdfColors.white),
      child: pw.Column(children:[
        pw.Row(children:[ pdfLogoWidget(logo, 24), pw.SizedBox(width: 6), pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children:[ pw.Text("FSTC JALINGO", style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: PdfColors.green900)), pw.Text("STUDENT IDENTITY CARD", style: const pw.TextStyle(fontSize: 6, color: PdfColors.grey700)), ]))]),
        pw.Divider(color: PdfColors.green900, thickness: 1),
        pw.Row(children:[
          pdfStudentPhotoWidget(photo, s.name, 45),
          pw.SizedBox(width: 8),
          pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children:[
            pw.Text(s.name, style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
            pw.Text(s.admissionNo, style: const pw.TextStyle(fontSize: 7)),
            pw.Text("Class: ${s.studentClass} | ${s.gender}", style: const pw.TextStyle(fontSize: 7)),
            pw.Text("Valid Till: ${expiryForStudent(s)}", style: const pw.TextStyle(fontSize: 7, color: PdfColors.black)),
          ])),
        ]),
        pw.Spacer(),
        pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children:[ pw.Text("Principal Sign: _______", style: const pw.TextStyle(fontSize: 6)), pw.Text("Session: $currentSession", style: const pw.TextStyle(fontSize: 6)) ]),
      ]),
    );
  }
  return pw.Container(width: 153, height: 243, padding: const pw.EdgeInsets.all(8), decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.green900, width: 1.5), borderRadius: pw.BorderRadius.circular(8), color: PdfColors.white),
    child: pw.Column(children:[
      pw.Row(children:[ pdfLogoWidget(logo, 28), pw.SizedBox(width: 6), pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children:[ pw.Text("FSTC JALINGO", style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: PdfColors.green900)), pw.Text("STUDENT IDENTITY CARD", style: const pw.TextStyle(fontSize: 6, color: PdfColors.grey700)), ]))]),
      pw.Divider(color: PdfColors.green900, thickness: 1),
      pw.Center(child: pdfStudentPhotoWidget(photo, s.name, 55)),
      pw.SizedBox(height: 6),
      pw.Center(child: pw.Text(s.name, style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold))),
      pw.Center(child: pw.Text(s.admissionNo, style: const pw.TextStyle(fontSize: 7))),
      pw.Center(child: pw.Text("Class: ${s.studentClass}  |  ${s.gender}", style: const pw.TextStyle(fontSize: 7))),
      pw.Center(child: pw.Text("Valid Till: ${expiryForStudent(s)}", style: const pw.TextStyle(fontSize: 7, color: PdfColors.black))),
      pw.Spacer(),
      pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children:[ pw.Text("Principal Sign: ________", style: const pw.TextStyle(fontSize: 6)), pw.Text("Session: $currentSession", style: const pw.TextStyle(fontSize: 6)), ]),
    ]),
  );
}
pw.Widget buildIdCardBack(Student s, [pw.MemoryImage? logo]){
  final isH = schoolIdCardStyle == IdCardStyle.horizontal;
  if(isH){
    return pw.Container(width: 243, height: 153, padding: const pw.EdgeInsets.all(8), decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.green900, width: 1.5), borderRadius: pw.BorderRadius.circular(8), color: PdfColors.white),
      child: pw.Row(children:[
        pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children:[
          pw.Text("SCAN FOR ATTENDANCE", style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: PdfColors.green900)),
          pw.SizedBox(height: 4),
          pw.Text("1. Always wear this card", style: const pw.TextStyle(fontSize: 7)),
          pw.Text("2. If lost, report to Admin", style: const pw.TextStyle(fontSize: 7)),
          pw.Text("3. Not transferable", style: const pw.TextStyle(fontSize: 7)),
          pw.SizedBox(height: 6),
          pw.Text("Emergency: $schoolEmergencyNumber", style: const pw.TextStyle(fontSize: 7, color: PdfColors.grey700)),
          pw.Text("FSTC Jalingo", style: const pw.TextStyle(fontSize: 7)),
        ])),
        pw.BarcodeWidget(barcode: pw.Barcode.qrCode(), data: s.admissionNo, width: 70, height: 70),
      ]));
  }
  return pw.Container(width: 153, height: 243, padding: const pw.EdgeInsets.all(8), decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.green900, width: 1.5), borderRadius: pw.BorderRadius.circular(8), color: PdfColors.white),
    child: pw.Column(children:[
      pw.Text("SCAN FOR ATTENDANCE", style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: PdfColors.green900)),
      pw.SizedBox(height: 4),
      pw.Text("1. Always wear this card", style: const pw.TextStyle(fontSize: 7)),
      pw.Text("2. If lost, report to Admin", style: const pw.TextStyle(fontSize: 7)),
      pw.Text("3. Not transferable", style: const pw.TextStyle(fontSize: 7)),
      pw.SizedBox(height: 6),
      pw.Text("Emergency: $schoolEmergencyNumber", style: const pw.TextStyle(fontSize: 7, color: PdfColors.grey700)),
      pw.Text("FSTC Jalingo", style: const pw.TextStyle(fontSize: 7)),
      pw.SizedBox(height: 8),
      pw.BarcodeWidget(barcode: pw.Barcode.qrCode(), data: s.admissionNo, width: 70, height: 70),
    ]));
}
pw.Page buildIdCardPdfPage(Student s, [pw.MemoryImage? logo, pw.MemoryImage? photo]){
  final isH = schoolIdCardStyle == IdCardStyle.horizontal;
  return pw.Page(pageFormat: isH ? const PdfPageFormat(85.6 * PdfPageFormat.mm, 53.98 * PdfPageFormat.mm) : const PdfPageFormat(53.98 * PdfPageFormat.mm, 85.6 * PdfPageFormat.mm), margin: pw.EdgeInsets.zero, build: (ctx) => buildIdCardFront(s, logo, photo));
}
pw.Page buildIdCardBackPdfPage(Student s, [pw.MemoryImage? logo]){
  final isH = schoolIdCardStyle == IdCardStyle.horizontal;
  return pw.Page(pageFormat: isH ? const PdfPageFormat(85.6 * PdfPageFormat.mm, 53.98 * PdfPageFormat.mm) : const PdfPageFormat(53.98 * PdfPageFormat.mm, 85.6 * PdfPageFormat.mm), margin: pw.EdgeInsets.zero, build: (ctx)=> buildIdCardBack(s, logo));
}
Future<void> printOneIdCard(Student s) async { final logo=await loadLogoForPdf(); final photo = await loadStudentPhotoForPdf(s.photoPath); final pdf = pw.Document(); pdf.addPage(buildIdCardPdfPage(s, logo, photo)); pdf.addPage(buildIdCardBackPdfPage(s, logo)); await Printing.layoutPdf(onLayout: (f) async => pdf.save(), name: "ID_${s.name}"); }
Future<void> shareOneIdCardPdf(Student s) async { final logo=await loadLogoForPdf(); final photo = await loadStudentPhotoForPdf(s.photoPath); final pdf = pw.Document(); pdf.addPage(buildIdCardPdfPage(s, logo, photo)); pdf.addPage(buildIdCardBackPdfPage(s, logo)); final bytes = await pdf.save(); final dir = await getTemporaryDirectory(); final f = File('${dir.path}/ID_${s.name.replaceAll(' ','_')}.pdf'); await f.writeAsBytes(bytes); await Share.shareXFiles([XFile(f.path)], text: "ID Card - ${s.name} - ${s.admissionNo}"); }
Future<void> printAllIdCardsInClass(String cls) async { final logo=await loadLogoForPdf(); final pdf = pw.Document(); final students = schoolStudents.where((s)=> cls=='All' ? true : s.studentClass==cls).toList(); for(var st in students){ final photo = await loadStudentPhotoForPdf(st.photoPath); pdf.addPage(buildIdCardPdfPage(st, logo, photo)); pdf.addPage(buildIdCardBackPdfPage(st, logo)); } await Printing.layoutPdf(onLayout: (f) async => pdf.save(), name: "ID_Cards_$cls"); }
Future<void> shareAllIdCardsPdf(String cls) async { final logo=await loadLogoForPdf(); final pdf = pw.Document(); final students = schoolStudents.where((s)=> cls=='All' ? true : s.studentClass==cls).toList(); for(var st in students){ final photo = await loadStudentPhotoForPdf(st.photoPath); pdf.addPage(buildIdCardPdfPage(st, logo, photo)); pdf.addPage(buildIdCardBackPdfPage(st, logo)); } final bytes = await pdf.save(); final dir = await getTemporaryDirectory(); final f = File('${dir.path}/ID_Cards_$cls.pdf'); await f.writeAsBytes(bytes); await Share.shareXFiles([XFile(f.path)], text: "ID Cards - $cls"); }

// ================= EXCEL / SAVE =================
Future<File> exportResultsToExcel(String cls) async {
  var excel=Excel.createExcel(); Sheet sheet=excel['Results $cls'];
  sheet.appendRow([TextCellValue('Name'),TextCellValue('Admission'),TextCellValue('Class'),TextCellValue('Total'),TextCellValue('Average'),TextCellValue('Position')]);
  final students=schoolStudents.where((s)=>s.studentClass==cls).toList();
  for(var s in students){ final scores = resultScores[s.admissionNo] ?? {}; final hasScores = scores.isNotEmpty; sheet.appendRow([TextCellValue(s.name),TextCellValue(s.admissionNo),TextCellValue(s.studentClass),hasScores ? IntCellValue(totalForStudent(s.admissionNo)) : TextCellValue('-'),hasScores ? DoubleCellValue(avgForStudent(s.admissionNo)) : TextCellValue('-'),hasScores ? TextCellValue(positionSuffix(positionForStudent(s))) : TextCellValue('-')]); }
  final dir=await getTemporaryDirectory(); final f=File('${dir.path}/Results_$cls.xlsx'); await f.writeAsBytes(excel.encode()!); return f;
}
Future<File> exportAttendanceToExcel(String dateKey, String cls) async {
  var excel=Excel.createExcel(); Sheet sheet=excel['Attendance'];
  sheet.appendRow([TextCellValue('Date'),TextCellValue('Class'),TextCellValue('Name'),TextCellValue('Admission'),TextCellValue('Status')]);
  final key="${dateKey}_$cls"; final present=attendanceMap[key]??[]; final students=schoolStudents.where((s)=>s.studentClass==cls).toList();
  for(var s in students){ sheet.appendRow([TextCellValue(dateKey),TextCellValue(cls),TextCellValue(s.name),TextCellValue(s.admissionNo),TextCellValue(present.contains(s.admissionNo)?'Present':'Absent')]); }
  final dir=await getTemporaryDirectory(); final f=File('${dir.path}/Attendance_${cls}_$dateKey.xlsx'); await f.writeAsBytes(excel.encode()!); return f;
}
Future<void> saveSchoolDataOffline() async {
  final p=await SharedPreferences.getInstance();
  await p.setStringList('schoolClasses', schoolClasses); await p.setStringList('schoolSubjects', schoolSubjects); await p.setString('schoolTerm', currentTerm); await p.setString('schoolSession', currentSession);
  await p.setString('idCardValidTill', idCardValidTill); await p.setString('schoolEmergencyNumber', schoolEmergencyNumber);
  await p.setString('idCardStyle', schoolIdCardStyle==IdCardStyle.vertical?'vertical':'horizontal');
  await p.setStringList('schoolStudents', schoolStudents.map((s)=>jsonEncode({'name':s.name,'adm':s.admissionNo,'cls':s.studentClass,'gender':s.gender,'phone':s.parentPhone,'note':s.teacherNote,'remark':s.teacherRemark,'photo':s.photoPath,'ctComment':s.classTeacherComment,'prComment':s.principalComment})).toList());
  await p.setString('resultScores', jsonEncode(resultScores));
  try{ for (var s in schoolStudents) { await FirebaseFirestore.instance.collection('school_students').doc(s.admissionNo.replaceAll('/', '_')).set({'name': s.name, 'admissionNo': s.admissionNo, 'studentClass': s.studentClass, 'gender': s.gender, 'parentPhone': s.parentPhone, 'photoPath': s.photoPath, 'classTeacherComment': s.classTeacherComment, 'principalComment': s.principalComment}); } await FirebaseFirestore.instance.collection('school_results').doc('term_scores').set(Map<String, dynamic>.from(resultScores)); }catch(e){}
}
Future<void> loadSchoolDataOffline() async {
  final p=await SharedPreferences.getInstance();
  final c=p.getStringList('schoolClasses'); if(c!=null&&c.isNotEmpty) schoolClasses=c;
  final s=p.getStringList('schoolSubjects'); if(s!=null&&s.isNotEmpty) schoolSubjects=s;
  currentTerm=p.getString('schoolTerm')??currentTerm; currentSession=p.getString('schoolSession')??currentSession;
  idCardValidTill=p.getString('idCardValidTill')??'June 2028'; schoolEmergencyNumber=p.getString('schoolEmergencyNumber')??'0800 000 0000';
  if(p.getString('idCardStyle')=='horizontal') schoolIdCardStyle=IdCardStyle.horizontal; else if(p.getString('idCardStyle')=='vertical') schoolIdCardStyle=IdCardStyle.vertical;
  final stu=p.getStringList('schoolStudents'); if(stu!=null&&stu.isNotEmpty){ schoolStudents=stu.map((e){ final m=jsonDecode(e); return Student(name:m['name'],admissionNo:m['adm'],studentClass:m['cls'],gender:m['gender']??'Male',parentPhone:m['phone']??'',teacherNote:m['note']??'',teacherRemark:m['remark']??'',photoPath:m['photo'],classTeacherComment:m['ctComment']??'',principalComment:m['prComment']??''); }).toList(); }
  final res=p.getString('resultScores'); if(res!=null&&res.isNotEmpty){ try{ final d=jsonDecode(res) as Map<String,dynamic>; resultScores=d.map((k,v){ final inner=(v as Map<String,dynamic>).map((sk,sv)=>MapEntry(sk,(sv as List).map((e)=>(e as num).toInt()).toList())); return MapEntry(k,inner); }); }catch(e){} }
}
Future<void> saveAttendanceOffline() async { final p=await SharedPreferences.getInstance(); await p.setString('attendanceMap', jsonEncode(attendanceMap)); await p.setStringList('pendingSync', pendingSyncAttendance.map((e)=>jsonEncode(e)).toList()); }
Future<void> loadAttendanceOffline() async { final p=await SharedPreferences.getInstance(); final a=p.getString('attendanceMap'); if(a!=null&&a.isNotEmpty){ try{ final d=jsonDecode(a) as Map<String,dynamic>; attendanceMap=d.map((k,v)=>MapEntry(k,(v as List).map((e)=>e.toString()).toList())); }catch(e){} } final pen=p.getStringList('pendingSync'); if(pen!=null){ pendingSyncAttendance=pen.map((e)=>Map<String,dynamic>.from(jsonDecode(e))).toList(); } }
Future<int> syncAttendanceToFirebase() async { if(pendingSyncAttendance.isEmpty) return 0; int synced=0; try{ for(var item in List.from(pendingSyncAttendance)){ final docId="${item['date']}_${item['class']}_${item['adm']}".replaceAll('/','-'); await FirebaseFirestore.instance.collection('school_attendance').doc(docId).set({...item,'timestamp':FieldValue.serverTimestamp()}); pendingSyncAttendance.remove(item); synced++; } await saveAttendanceOffline(); }catch(e){} return synced; }
Future<void> loadAttendanceFromFirebase(String dateKey, String cls) async { try{ final snap=await FirebaseFirestore.instance.collection('school_attendance').where('date',isEqualTo:dateKey).where('class',isEqualTo:cls).get(); final key="${dateKey}_$cls"; attendanceMap[key]=snap.docs.map((d)=>d.data()['adm'] as String).toList(); await saveAttendanceOffline(); }catch(e){} }

// ================= APP / LOGIN / HOME =================
class SchoolApp extends StatelessWidget { const SchoolApp({super.key}); @override Widget build(BuildContext context){ return MaterialApp(title:'FSTC Jalingo', debugShowCheckedModeBanner:false, theme:ThemeData(primarySwatch:Colors.green, useMaterial3:false), home:const LoginScreen()); } }
class LoginScreen extends StatefulWidget { const LoginScreen({super.key}); @override State<LoginScreen> createState()=>_LoginScreenState(); }
class _LoginScreenState extends State<LoginScreen>{
  final uC=TextEditingController(); final pC=TextEditingController(); bool loading=false; bool _obscurePassword=true; String? err;
  @override void initState(){ super.initState(); loadSchoolDataOffline(); loadAttendanceOffline(); }
  @override Widget build(BuildContext context){
    return Scaffold(backgroundColor: kGreen, body: SafeArea(child: SingleChildScrollView(padding: const EdgeInsets.all(24), child: Column(children:[
      const SizedBox(height:30),
      ClipOval(child: Image.asset(appLogo, width:110, height:110, fit:BoxFit.cover, errorBuilder:(c,e,s)=>Container(width:110,height:110,color:Colors.white,child:const Center(child:Text('FSTC'))))),
      const SizedBox(height:16),
      const Text("FEDERAL SCIENCE AND\nTECHNICAL COLLEGE", textAlign:TextAlign.center, style:TextStyle(color:Colors.white,fontSize:20,fontWeight:FontWeight.bold)),
      const Text("JALINGO", style:TextStyle(color:Color(0xFFFFC107),fontSize:18,fontWeight:FontWeight.bold)),
      const SizedBox(height:6),
      const Text("Attendance • Results • ID Cards • Reports", style:TextStyle(color:Colors.white70,fontSize:12)),
      const SizedBox(height:24),
      Container(padding:const EdgeInsets.all(20), decoration:BoxDecoration(color:Colors.white, borderRadius:BorderRadius.circular(16)), child:Column(children:[
        const Text("Login", style:TextStyle(fontSize:20,fontWeight:FontWeight.bold)), const SizedBox(height:16),
        TextField(controller:uC, textCapitalization:TextCapitalization.characters, decoration:InputDecoration(labelText:"Username", prefixIcon:const Icon(Icons.person), border:OutlineInputBorder(borderRadius:BorderRadius.circular(10)))),
        const SizedBox(height:12),
        TextField(controller:pC, obscureText:_obscurePassword, decoration:InputDecoration(labelText:"Password", prefixIcon:const Icon(Icons.lock), suffixIcon:IconButton(icon:Icon(_obscurePassword ? Icons.visibility_off : Icons.visibility, color:Colors.grey), onPressed:()=>setState(()=>_obscurePassword=!_obscurePassword)), border:OutlineInputBorder(borderRadius:BorderRadius.circular(10)))),
        if(err!=null) Padding(padding:const EdgeInsets.only(top:10), child:Text(err!, style:const TextStyle(color:Colors.red,fontWeight:FontWeight.bold))),
        const SizedBox(height:16),
        SizedBox(width:double.infinity, child:ElevatedButton(style:ElevatedButton.styleFrom(backgroundColor:kGreen, padding:const EdgeInsets.symmetric(vertical:14)), onPressed:loading?null:() async {
          setState(()=>loading=true); final u=uC.text.trim(); final p=pC.text.trim();
          if(await checkAdminLogin(u,p)){ isAdminLoggedIn=true; currentTeacher=null; setState(()=>loading=false); if(!mounted) return; Navigator.pushReplacement(context, MaterialPageRoute(builder:(_)=>const HomeDashboard())); return; }
          try{ final found=schoolTeachers.firstWhere((t)=>t.username==u.toUpperCase() && t.password==p); currentTeacher=found; isAdminLoggedIn=false; setState(()=>loading=false); if(!mounted) return; Navigator.pushReplacement(context, MaterialPageRoute(builder:(_)=>const HomeDashboard())); return; }catch(e){}
          setState((){ loading=false; err="Wrong username or password."; });
        }, child:loading?const SizedBox(width:20,height:20,child:CircularProgressIndicator(color:Colors.white,strokeWidth:2)):const Text("LOGIN", style:TextStyle(fontSize:16,fontWeight:FontWeight.bold)))),
        const SizedBox(height:12), const Text("Contact Admin for login details", style:TextStyle(fontSize:12,color:Colors.black54, fontStyle:FontStyle.italic)),
      ])),
    ]))));
  }
}
class HomeDashboard extends StatefulWidget { const HomeDashboard({super.key}); @override State<HomeDashboard> createState()=>_HomeDashboardState(); }
class _HomeDashboardState extends State<HomeDashboard>{
  int _idx=0;
  String get roleText => isAdminLoggedIn ? (isPrincipalLoggedIn ? 'Principal' : 'Admin') : 'Teacher';
  @override Widget build(BuildContext context){
    // TEACHER: only 4 pages. ADMIN: all 6 pages
    final pages = [const DashboardHome(), const StudentsScreen(), const AttendanceScreen(), const ResultsScreen(), if(isAdminLoggedIn) const IdCardsScreen(), if(isAdminLoggedIn) const AdminScreen()];
    final showAdmin = isAdminLoggedIn;
    return Scaffold(
      appBar: AppBar(title: Text("FSTC Jalingo - $roleText"), backgroundColor: kGreen, actions:[ IconButton(icon:const Icon(Icons.logout), onPressed:(){ isAdminLoggedIn=false; currentTeacher=null; currentAdminName=null; Navigator.pushReplacement(context, MaterialPageRoute(builder:(_)=>const LoginScreen())); }) ]),
      body: pages[_idx],
      bottomNavigationBar: BottomNavigationBar(currentIndex:_idx, type:BottomNavigationBarType.fixed, selectedItemColor:kGreen, onTap:(i)=>setState(()=>_idx=i), items:[
        const BottomNavigationBarItem(icon:Icon(Icons.dashboard), label:"Home"),
        const BottomNavigationBarItem(icon:Icon(Icons.people), label:"Students"),
        const BottomNavigationBarItem(icon:Icon(Icons.check_circle), label:"Attend"),
        const BottomNavigationBarItem(icon:Icon(Icons.bar_chart), label:"Results"),
        if(showAdmin) const BottomNavigationBarItem(icon:Icon(Icons.badge), label:"ID Cards"),
        if(showAdmin) const BottomNavigationBarItem(icon:Icon(Icons.settings), label:"Settings"),
      ]),
    );
  }
}
class DashboardHome extends StatefulWidget { const DashboardHome({super.key}); @override State<DashboardHome> createState()=>_DashboardHomeState(); }
class _DashboardHomeState extends State<DashboardHome>{
  @override Widget build(BuildContext context){
    final totalStudents = schoolStudents.length; final totalTeachers = schoolTeachers.length;
    final todayPresent = schoolStudents.where((s){ final k="${todayKey()}_${s.studentClass}"; return (attendanceMap[k]??[]).contains(s.admissionNo); }).length;
    final name = isAdminLoggedIn ? (currentAdminName ?? 'Admin') : (currentTeacher?.name ?? 'Teacher');
    return ListView(padding:const EdgeInsets.all(16), children:[
      Container(padding:const EdgeInsets.all(18), decoration:BoxDecoration(color:kGreen, borderRadius:BorderRadius.circular(16)), child:Column(crossAxisAlignment:CrossAxisAlignment.start, children:[
        Text("Welcome, $name", style:const TextStyle(color:Colors.white,fontSize:20,fontWeight:FontWeight.bold)),
        Text(isAdminLoggedIn ? (isPrincipalLoggedIn ? "Principal Dashboard" : "Admin Dashboard") : "Teacher Dashboard", style:const TextStyle(color:Colors.white70)),
        const SizedBox(height:10),
        Row(children:[ Expanded(child:_statBox("$totalStudents","Students")), const SizedBox(width:8), if(isAdminLoggedIn) ...[Expanded(child:_statBox("$totalTeachers","Teachers")), const SizedBox(width:8)], Expanded(child:_statBox("$todayPresent","Present Today")), ]),
      ])),
      const SizedBox(height:16),
      Row(children:[ Expanded(child:ListTile(tileColor:Colors.white, shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(12)), leading:const Icon(Icons.calendar_today,color:kGreen), title:Text(currentTerm, style:const TextStyle(fontWeight:FontWeight.bold)), subtitle:Text(currentSession))), const SizedBox(width:8), Expanded(child:ListTile(tileColor:Colors.white, shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(12)), leading:const Icon(Icons.class_,color:kGreen), title:Text(isAdminLoggedIn ? "All Classes" : (currentTeacher?.assignedClasses.join(", ") ?? ""), style:const TextStyle(fontWeight:FontWeight.bold)), subtitle:Text("${schoolClasses.length} classes • ${schoolSubjects.length} subjects"))) ]),
      const SizedBox(height:16),
      if(isAdminLoggedIn) ...[
        const Text("Quick Actions", style:TextStyle(fontSize:16,fontWeight:FontWeight.bold)), const SizedBox(height:8),
        Wrap(spacing:8, runSpacing:8, children:[
          _action(context, "Attendance", Icons.check_circle, ()=>Navigator.push(context, MaterialPageRoute(builder:(_)=>const AttendanceScreen()))),
          _action(context, "Results", Icons.bar_chart, ()=>Navigator.push(context, MaterialPageRoute(builder:(_)=>const ResultsScreen()))),
          _action(context, "ID Cards", Icons.badge, ()=>Navigator.push(context, MaterialPageRoute(builder:(_)=>const IdCardsScreen()))),
          _action(context, "Add Student", Icons.person_add, ()=>Navigator.push(context, MaterialPageRoute(builder:(_)=>const StudentsScreen()))),
          _action(context, "Sync", Icons.cloud_upload, () async { final n=await syncAttendanceToFirebase(); if(mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(n==0?"Nothing to sync":"Synced $n records"))); }),
        ]),
        const SizedBox(height:16),
        if(pendingSyncAttendance.isNotEmpty) Container(padding:const EdgeInsets.all(12), decoration:BoxDecoration(color:Colors.amber[100], borderRadius:BorderRadius.circular(10)), child:Text("${pendingSyncAttendance.length} attendance records waiting to sync (offline). Tap Sync above.", style:const TextStyle(fontWeight:FontWeight.bold))),
      ] else ...[
        const Text("My Classes & Subjects", style:TextStyle(fontSize:16,fontWeight:FontWeight.bold)), const SizedBox(height:8),
        for(var c in (currentTeacher?.assignedClasses ?? [])) ListTile(tileColor:Colors.white, shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(10)), leading:const Icon(Icons.class_, color:kGreen), title:Text(c), subtitle:Text("Subjects: ${(currentTeacher?.assignedSubjects ?? []).join(', ')}")),
      ],
      const SizedBox(height:16), const Text("Recent Students", style:TextStyle(fontSize:16,fontWeight:FontWeight.bold)), const SizedBox(height:8),
      for(var s in schoolStudents.take(5)) ListTile(tileColor:Colors.white, shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(10)), leading:CircleAvatar(backgroundColor:kGreen, foregroundColor:Colors.white, backgroundImage: s.photoPath != null && File(s.photoPath!).existsSync() ? FileImage(File(s.photoPath!)) : null, child: s.photoPath == null || !File(s.photoPath!).existsSync() ? Text(getDisplayInitial(s.name)) : null), title:Text(s.name, style:const TextStyle(fontWeight:FontWeight.bold)), subtitle:Text("${s.admissionNo} • ${s.studentClass}"), trailing:Text(resultScores.containsKey(s.admissionNo) ? "${totalForStudent(s.admissionNo)} pts" : "No result yet")),
    ]);
  }
  Widget _statBox(String v, String l)=>Container(padding:const EdgeInsets.all(10), decoration:BoxDecoration(color:Colors.white.withOpacity(0.15), borderRadius:BorderRadius.circular(10)), child:Column(children:[Text(v, style:const TextStyle(color:Colors.white,fontSize:18,fontWeight:FontWeight.bold)), Text(l, style:const TextStyle(color:Colors.white70,fontSize:11))]));
  Widget _action(BuildContext ctx, String label, IconData icon, VoidCallback onTap)=>GestureDetector(onTap:onTap, child:Container(width:110, padding:const EdgeInsets.all(12), decoration:BoxDecoration(color:Colors.white, borderRadius:BorderRadius.circular(12), border:Border.all(color:Colors.grey.shade200)), child:Column(children:[Icon(icon,color:kGreen), const SizedBox(height:6), Text(label, textAlign:TextAlign.center, style:const TextStyle(fontSize:11,fontWeight:FontWeight.bold))])) );
}

// ================= STUDENTS - TEACHER CANNOT PRINT / SHARE / ID / WHATSAPP =================
class StudentsScreen extends StatefulWidget { const StudentsScreen({super.key}); @override State<StudentsScreen> createState()=>_StudentsScreenState(); }
class _StudentsScreenState extends State<StudentsScreen>{
  String filterClass='All'; String search='';
  @override Widget build(BuildContext context){
    final classes = allowedClassesForCurrentUser();
    var list = schoolStudents.where((s)=> filterClass=='All' || s.studentClass==filterClass).where((s)=> s.name.toLowerCase().contains(search.toLowerCase()) || s.admissionNo.toLowerCase().contains(search.toLowerCase())).toList();
    return SafeArea(child: Scaffold(backgroundColor: Colors.white, body: Column(children:[
      Padding(padding:const EdgeInsets.all(12), child:TextField(onChanged:(v)=>setState(()=>search=v), decoration:InputDecoration(hintText:"Search name / admission no...", prefixIcon:const Icon(Icons.search), border:OutlineInputBorder(borderRadius:BorderRadius.circular(10))))),
      SingleChildScrollView(scrollDirection:Axis.horizontal, padding:const EdgeInsets.symmetric(horizontal:12), child:Row(children:[ ChoiceChip(label:const Text("All"), selected:filterClass=='All', onSelected:(_)=>setState(()=>filterClass='All')), for(var c in classes) Padding(padding:const EdgeInsets.only(left:6), child:ChoiceChip(label:Text(c), selected:filterClass==c, onSelected:(_)=>setState(()=>filterClass=c))) ])),
      Expanded(child:ListView.builder(itemCount:list.length, itemBuilder:(ctx,i){ final s=list[i]; return Card(margin:const EdgeInsets.symmetric(horizontal:12,vertical:4), child:ListTile(
        leading: CircleAvatar(backgroundColor:kGreen, foregroundColor:Colors.white, backgroundImage: s.photoPath != null && File(s.photoPath!).existsSync() ? FileImage(File(s.photoPath!)) : null, child: s.photoPath == null || !File(s.photoPath!).existsSync() ? Text(getDisplayInitial(s.name)) : null),
        title:Text(s.name, style:const TextStyle(fontWeight:FontWeight.bold)),
        subtitle:Text("${s.admissionNo} • ${s.studentClass} • ${s.gender}\nParent: ${s.parentPhone.isEmpty?'No phone':s.parentPhone}"),
        isThreeLine:true,
        trailing: isAdminLoggedIn ? PopupMenuButton<String>(onSelected:(v) async {
          if(v=='report' && isAdminLoggedIn){ await printOneStudentReport(s); } if(v=='share' && isAdminLoggedIn){ await shareOneStudentPdf(s); } if(v=='id' && isAdminLoggedIn){ await printOneIdCard(s); } if(v=='whatsapp' && isAdminLoggedIn){ await openWhatsAppForStudent(s, context); } if(v=='edit' && isAdminLoggedIn){ _editStudent(s); } if(v=='delete' && isAdminLoggedIn){ setState(()=>schoolStudents.remove(s)); await saveSchoolDataOffline(); }
        }, itemBuilder:(_)=>[ const PopupMenuItem(value:'report', child:Text("Print Report")), const PopupMenuItem(value:'share', child:Text("Share Report PDF")), const PopupMenuItem(value:'id', child:Text("Print ID Card")), const PopupMenuItem(value:'whatsapp', child:Text("Send to Parent WhatsApp")), const PopupMenuItem(value:'edit', child:Text("Edit Student")), const PopupMenuItem(value:'delete', child:Text("Delete Student")), ]) : null,
      )); })),
    ]), floatingActionButton: isAdminLoggedIn ? FloatingActionButton.extended(backgroundColor: kGreen, onPressed:_addStudent, icon:const Icon(Icons.add, color: Colors.white), label:const Text("Add Student", style: TextStyle(color: Colors.white))) : null));
  }
  void _addStudent() async {
    final nameC=TextEditingController(); final admC=TextEditingController(); final phoneC=TextEditingController(); String cls=schoolClasses.first; String gender='Male'; String? pickedPhoto;
    await showDialog<bool>(context:context, builder:(ctx)=>StatefulBuilder(builder: (context, setDialogState) {
      return AlertDialog(title:const Text("Add New Student"), content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min, children:[
        GestureDetector(onTap: () async { final picker = ImagePicker(); final image = await picker.pickImage(source: ImageSource.gallery, imageQuality: 80); if(image != null) { setDialogState(()=> pickedPhoto = image.path); } }, child: CircleAvatar(radius: 35, backgroundColor:kGreen, backgroundImage: pickedPhoto != null ? FileImage(File(pickedPhoto!)) : null, child: pickedPhoto == null ? const Icon(Icons.camera_alt, size: 28, color:Colors.white) : null)),
        const SizedBox(height: 8), const Text("Tap to add passport photo", style: TextStyle(fontSize: 11, color: Colors.grey)),
        TextField(controller:nameC, decoration:const InputDecoration(labelText:"Full Name")), TextField(controller:admC, decoration:const InputDecoration(labelText:"Admission No e.g FSTC/JAL/027")), TextField(controller:phoneC, keyboardType:TextInputType.phone, decoration:const InputDecoration(labelText:"Parent Phone")),
        DropdownButtonFormField<String>(value:cls, items:schoolClasses.map((e)=>DropdownMenuItem(value:e, child:Text(e))).toList(), onChanged:(v)=>cls=v!),
        DropdownButtonFormField<String>(value:gender, items:['Male','Female'].map((e)=>DropdownMenuItem(value:e, child:Text(e))).toList(), onChanged:(v)=>gender=v!),
      ])), actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false), child:const Text("Cancel")), ElevatedButton(onPressed:()=>Navigator.pop(ctx,true), child:const Text("Save"))]);
    })).then((ok) async { if(ok==true && nameC.text.isNotEmpty){ setState(()=>schoolStudents.add(Student(name:nameC.text.trim(), admissionNo:admC.text.trim().isEmpty ? "FSTC/JAL/${100+schoolStudents.length}" : admC.text.trim(), studentClass:cls, gender:gender, parentPhone:phoneC.text.trim(), photoPath: pickedPhoto))); await saveSchoolDataOffline(); } });
  }
  void _editStudent(Student s) async {
    final nameC=TextEditingController(text:s.name); final phoneC=TextEditingController(text:s.parentPhone); String cls=s.studentClass; String? pickedPhoto = s.photoPath;
    await showDialog<bool>(context:context, builder:(ctx)=>StatefulBuilder(builder: (context, setDialogState) {
      return AlertDialog(title:Text("Edit - ${s.name}"), content:Column(mainAxisSize:MainAxisSize.min, children:[
        GestureDetector(onTap: () async { final picker = ImagePicker(); final image = await picker.pickImage(source: ImageSource.gallery, imageQuality: 80); if(image != null) { setDialogState(()=> pickedPhoto = image.path); } }, child: CircleAvatar(radius: 30, backgroundColor:kGreen, backgroundImage: pickedPhoto != null && File(pickedPhoto!).existsSync() ? FileImage(File(pickedPhoto!)) : null, child: pickedPhoto == null ? const Icon(Icons.camera_alt, color:Colors.white) : null)),
        TextField(controller:nameC, decoration:const InputDecoration(labelText:"Full Name")), TextField(controller:phoneC, keyboardType:TextInputType.phone, decoration:const InputDecoration(labelText:"Parent Phone")),
        DropdownButtonFormField<String>(value:cls, items:schoolClasses.map((e)=>DropdownMenuItem(value:e, child:Text(e))).toList(), onChanged:(v)=>cls=v!),
      ]), actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false), child:const Text("Cancel")), ElevatedButton(onPressed:()=>Navigator.pop(ctx,true), child:const Text("Save"))]);
    })).then((ok) async { if(ok==true){ setState((){ s.name=nameC.text.trim(); s.parentPhone=phoneC.text.trim(); s.studentClass=cls; s.photoPath=pickedPhoto; }); await saveSchoolDataOffline(); } });
  }
}

// ================= ATTENDANCE =================
class AttendanceScreen extends StatefulWidget { const AttendanceScreen({super.key}); @override State<AttendanceScreen> createState()=>_AttendanceScreenState(); }
class _AttendanceScreenState extends State<AttendanceScreen>{
  String selectedClass=''; String dateKey=''; bool showScanner=false;
  @override void initState(){ super.initState(); dateKey=todayKey(); final classes=allowedClassesForCurrentUser(); if(classes.isNotEmpty) selectedClass=classes.first; }
  @override Widget build(BuildContext context){
    final classes=allowedClassesForCurrentUser(); final students=schoolStudents.where((s)=>s.studentClass==selectedClass).toList(); final key="${dateKey}_$selectedClass"; final present=attendanceMap[key]??[];
    if(showScanner) return _buildScanner();
    return SafeArea(child: Scaffold(backgroundColor: Colors.white, body: Column(children:[
      Padding(padding:const EdgeInsets.all(12), child:Row(children:[ Expanded(child:DropdownButtonFormField<String>(value:selectedClass, items:classes.map((e)=>DropdownMenuItem(value:e, child:Text(e))).toList(), onChanged:(v)=>setState(()=>selectedClass=v!))), const SizedBox(width:8), Expanded(child:ElevatedButton.icon(style: ElevatedButton.styleFrom(backgroundColor: kGreen), icon:const Icon(Icons.qr_code_scanner, color: Colors.white), label:const Text("SCAN ID", style: TextStyle(color: Colors.white)), onPressed:()=>setState(()=>showScanner=true))) ])),
      Padding(padding:const EdgeInsets.symmetric(horizontal:12), child:Row(children:[
        InkWell(onTap: () async { final picked = await showDatePicker(context: context, initialDate: DateTime.now(), firstDate: DateTime(2025), lastDate: DateTime(2030)); if(picked != null){ setState(()=> dateKey = "${picked.year}-${picked.month.toString().padLeft(2,'0')}-${picked.day.toString().padLeft(2,'0')}"); } }, child: Row(children:[ const Icon(Icons.calendar_month, size: 16, color: kGreen), const SizedBox(width: 4), Text("Date: $dateKey", style:const TextStyle(fontSize: 14, fontWeight:FontWeight.bold, color: kGreen)), ])),
        const Spacer(), Text("Present: ${present.length}/${students.length}", style:const TextStyle(fontWeight:FontWeight.bold)), TextButton(onPressed:() async { final f=await exportAttendanceToExcel(dateKey, selectedClass); await Share.shareXFiles([XFile(f.path)]); }, child:const Text("Export Excel", style:TextStyle(color:kGreen))),
      ])),
      Expanded(child: ListView.builder(itemCount: students.length, itemBuilder: (ctx, i) {
        final s = students[i]; final isP = present.contains(s.admissionNo);
        return Card(margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 3), color: isP ? Colors.green[50] : null, child: ListTile(
          leading: CircleAvatar(backgroundColor: kGreen, foregroundColor: Colors.white, backgroundImage: s.photoPath != null && File(s.photoPath!).existsSync() ? FileImage(File(s.photoPath!)) : null, child: s.photoPath == null || !File(s.photoPath!).existsSync() ? Text(getDisplayInitial(s.name), style: const TextStyle(color: Colors.white)) : null),
          title: Text(s.name, style: const TextStyle(fontWeight: FontWeight.bold)), subtitle: Text(s.admissionNo),
          trailing: Switch(value: isP, activeColor: Colors.white, activeTrackColor: kGreen, inactiveThumbColor: Colors.white, inactiveTrackColor: Colors.grey.shade400, onChanged: (v) async {
            setState(() { if (v) { var list = attendanceMap[key]; if (list == null) { attendanceMap[key] = [s.admissionNo]; } else if(!list.contains(s.admissionNo)) { list.add(s.admissionNo); } } else { (attendanceMap[key] as List?)?.remove(s.admissionNo); } });
            await saveAttendanceOffline();
            pendingSyncAttendance.add({'date': dateKey, 'class': selectedClass, 'adm': s.admissionNo, 'status': v ? 'Present' : 'Absent'});
            await saveAttendanceOffline();
          }),
        ));
      })),
      Padding(padding:const EdgeInsets.all(12), child:SizedBox(width:double.infinity, child:ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: kGreen), onPressed:() async { final n=await syncAttendanceToFirebase(); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(n==0?"Saved offline":"Synced $n"))); }, child:const Text("SAVE & SYNC", style: TextStyle(color: Colors.white))))),
    ])));
  }
  Widget _buildScanner(){ return Scaffold(appBar:AppBar(backgroundColor:kGreen, title:const Text("Scan Student ID"), leading:IconButton(icon:const Icon(Icons.close), onPressed:()=>setState(()=>showScanner=false))), body:MobileScanner(onDetect:(cap){ final code=cap.barcodes.firstOrNull?.rawValue; if(code==null) return; final key="${dateKey}_$selectedClass"; final student=schoolStudents.firstWhere((s)=>s.admissionNo==code, orElse:()=>Student(name:'', admissionNo:'', studentClass:'')); if(student.admissionNo.isEmpty){ ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text("Not found: $code"))); return; } if(student.studentClass!=selectedClass){ ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text("${student.name} is in ${student.studentClass}, not $selectedClass"))); return; } setState((){ showScanner=false; final list = attendanceMap.putIfAbsent(key, () => []) as List; if(!list.contains(student.admissionNo)) list.add(student.admissionNo); }); saveAttendanceOffline(); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text("${student.name} marked Present"))); })); }
}

// ================= RESULTS - TEACHER CAN ENTER SCORES ONLY, NO PRINT/SHARE/WHATSAPP =================
class ResultsScreen extends StatefulWidget { const ResultsScreen({super.key}); @override State<ResultsScreen> createState()=>_ResultsScreenState(); }
class _ResultsScreenState extends State<ResultsScreen>{
  String selectedClass=''; String selectedSubject=''; String search='';
  @override void initState(){ super.initState(); final c=allowedClassesForCurrentUser(); if(c.isNotEmpty) selectedClass=c.first; final s=allowedSubjectsForCurrentUser(); if(s.isNotEmpty) selectedSubject=s.first; }
  @override Widget build(BuildContext context){
    final classes=allowedClassesForCurrentUser(); final subjects=allowedSubjectsForCurrentUser();
    final students=schoolStudents.where((s)=>s.studentClass==selectedClass).where((s)=>s.name.toLowerCase().contains(search.toLowerCase())).toList();
    students.sort((a,b)=>totalForStudent(b.admissionNo).compareTo(totalForStudent(a.admissionNo)));
    return SafeArea(child: Scaffold(backgroundColor: Colors.white, body: Column(children:[
      Padding(padding:const EdgeInsets.all(12), child:Row(children:[ Expanded(child:DropdownButtonFormField<String>(value:selectedClass, items:classes.map((e)=>DropdownMenuItem(value:e, child:Text(e))).toList(), onChanged:(v)=>setState(()=>selectedClass=v!))), const SizedBox(width:8), Expanded(child:DropdownButtonFormField<String>(value:subjects.contains(selectedSubject)?selectedSubject:null, items:subjects.map((e)=>DropdownMenuItem(value:e, child:Text(e))).toList(), onChanged:(v)=>setState(()=>selectedSubject=v!))) ])),
      Padding(padding:const EdgeInsets.symmetric(horizontal:12), child:Row(children:[ Expanded(child:TextField(onChanged:(v)=>setState(()=>search=v), decoration:InputDecoration(hintText:"Search student...", prefixIcon:const Icon(Icons.search), border:OutlineInputBorder(borderRadius:BorderRadius.circular(10))))), const SizedBox(width:8), if(isAdminLoggedIn) ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: kGreen), onPressed:() async { await printAllStudentsInClass(selectedClass); }, child:const Text("Print All", style: TextStyle(color: Colors.white))), const SizedBox(width:6), if(isAdminLoggedIn) ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: kGreen), onPressed:() async { final f=await exportResultsToExcel(selectedClass); await Share.shareXFiles([XFile(f.path)]); }, child:const Text("Excel", style: TextStyle(color: Colors.white))) ])),
      Expanded(child:ListView.builder(itemCount:students.length, itemBuilder:(ctx,i){
        final s=students[i]; final existing=(resultScores[s.admissionNo]??{})[selectedSubject]; final hasScores = (resultScores[s.admissionNo] ?? {}).isNotEmpty;
        return Card(margin:const EdgeInsets.symmetric(horizontal:12,vertical:4), child:ExpansionTile(
          collapsedTextColor: Colors.black, textColor: Colors.black, collapsedIconColor: kGreen, iconColor: kGreen,
          leading:CircleAvatar(backgroundColor:kGreen, foregroundColor:Colors.white, backgroundImage: s.photoPath != null && File(s.photoPath!).existsSync() ? FileImage(File(s.photoPath!)) : null, child: s.photoPath == null || !File(s.photoPath!).existsSync() ? Text(getDisplayInitial(s.name)) : null),
          title:Text(s.name, style:const TextStyle(fontWeight:FontWeight.bold, color:Colors.black)),
          subtitle:Column(crossAxisAlignment:CrossAxisAlignment.start, children:[ Text(s.admissionNo), scoreText(existing), Text("Total: ${hasScores ? totalForStudent(s.admissionNo) : '-'} • Avg: ${hasScores ? avgForStudent(s.admissionNo).toStringAsFixed(1) : '-'} • Pos: ${hasScores ? positionSuffix(positionForStudent(s)) : '-'}", style:const TextStyle(fontSize:11)) ]),
          children:[
            Padding(padding:const EdgeInsets.all(12), child:Column(children:[
              _scoreRow(s, selectedSubject), const SizedBox(height:8),
              Row(children:[
                Expanded(child:OutlinedButton.icon(icon:const Icon(Icons.comment, size:16), label:const Text("Teacher Comment", style:TextStyle(fontSize:12)), onPressed:() async {
                  if(!(isAdminLoggedIn || (currentTeacher?.isClassTeacher ?? false))){ ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text("Only Class Teacher or Admin can add this"))); return; }
                  final c=TextEditingController(text:s.classTeacherComment); final ok=await showDialog<bool>(context:context, builder:(ctx)=>AlertDialog(title:const Text("Class Teacher Comment"), content:TextField(controller:c, maxLines:3, decoration:const InputDecoration(hintText:"e.g Good behaviour, needs to improve in Maths")), actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false), child:const Text("Cancel")), ElevatedButton(onPressed:()=>Navigator.pop(ctx,true), child:const Text("Save"))]));
                  if(ok==true){ setState(()=>s.classTeacherComment=c.text.trim()); await saveSchoolDataOffline(); }
                })),
                const SizedBox(width:8),
                Expanded(child:OutlinedButton.icon(icon:const Icon(Icons.rate_review, size:16), label:const Text("Principal Comment", style:TextStyle(fontSize:12)), onPressed:() async {
                  if(!isPrincipalLoggedIn){ ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text("Only Principal can add this"))); return; }
                  final c=TextEditingController(text:s.principalComment); final ok=await showDialog<bool>(context:context, builder:(ctx)=>AlertDialog(title:const Text("Principal Comment"), content:TextField(controller:c, maxLines:3, decoration:const InputDecoration(hintText:"e.g Keep it up / Work harder next term")), actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false), child:const Text("Cancel")), ElevatedButton(onPressed:()=>Navigator.pop(ctx,true), child:const Text("Save"))]));
                  if(ok==true){ setState(()=>s.principalComment=c.text.trim()); await saveSchoolDataOffline(); }
                })),
              ]),
              const SizedBox(height:6),
              if(s.classTeacherComment.isNotEmpty) Align(alignment:Alignment.centerLeft, child:Text("CT: ${s.classTeacherComment}", style:const TextStyle(fontSize:12, fontStyle:FontStyle.italic))),
              if(s.principalComment.isNotEmpty) Align(alignment:Alignment.centerLeft, child:Text("Principal: ${s.principalComment}", style:const TextStyle(fontSize:12, fontStyle:FontStyle.italic, color:Colors.black))),
              if(isAdminLoggedIn) Row(children:[ TextButton.icon(icon:const Icon(Icons.print), label:const Text("Print Report"), onPressed:()=>printOneStudentReport(s)), TextButton.icon(icon:const Icon(Icons.share), label:const Text("Share PDF"), onPressed:()=>shareOneStudentPdf(s)), TextButton.icon(icon:const Icon(Icons.chat, color: kGreen), label:const Text("WhatsApp"), onPressed:()=>openWhatsAppForStudent(s, context)) ]),
            ])),
          ])); })),
    ])));
  }
  Widget _scoreRow(Student s, String subj){
    final existing=(resultScores[s.admissionNo]??{})[subj];
    final caC=TextEditingController(text: existing!=null ? "${existing[0]}" : ""); final exC=TextEditingController(text: existing!=null ? "${existing[1]}" : "");
    return Row(children:[
      Expanded(child:TextField(controller:caC, keyboardType:TextInputType.number, decoration:const InputDecoration(labelText:"CA /40", border:OutlineInputBorder()))),
      const SizedBox(width:8),
      Expanded(child:TextField(controller:exC, keyboardType:TextInputType.number, decoration:const InputDecoration(labelText:"Exam /60", border:OutlineInputBorder()))),
      const SizedBox(width:8),
      ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: kGreen), onPressed:() async {
        final ca=int.tryParse(caC.text)??0; final ex=int.tryParse(exC.text)??0;
        if(ca>40 || ex>60){ ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text("CA max 40, Exam max 60"))); return; }
        setState((){ resultScores.putIfAbsent(s.admissionNo, () => {})[subj] = [ca, ex]; });
        await saveSchoolDataOffline(); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text("Saved ${s.name} - $subj: ${ca+ex}")));
      }, child:const Text("Save", style: TextStyle(color: Colors.white))),
    ]);
  }
}

// ================= ID CARDS LIST - ADMIN ONLY =================
class IdCardsScreen extends StatefulWidget { const IdCardsScreen({super.key}); @override State<IdCardsScreen> createState()=>_IdCardsScreenState(); }
class _IdCardsScreenState extends State<IdCardsScreen>{
  String filterClass='All';
  @override Widget build(BuildContext context){
    final classes=allowedClassesForCurrentUser(); final list=schoolStudents.where((s)=> filterClass=='All' || s.studentClass==filterClass).toList();
    return SafeArea(child: Scaffold(backgroundColor: Colors.white, body: Column(children:[
      Padding(padding:const EdgeInsets.all(12), child:Row(children:[ Expanded(child:DropdownButtonFormField<String>(value:filterClass, items:[const DropdownMenuItem(value: 'All', child: Text('All')), ...classes.map((e)=>DropdownMenuItem(value:e, child:Text(e)))].toList(), onChanged:(v)=>setState(()=>filterClass=v!))), const SizedBox(width:8), ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: kGreen), onPressed:() async { await printAllIdCardsInClass(filterClass); }, child:const Text("Print All", style: TextStyle(color: Colors.white))), const SizedBox(width:6), ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: kGreen), onPressed:() async { await shareAllIdCardsPdf(filterClass); }, child:const Text("Share PDF", style: TextStyle(color: Colors.white))) ])),
      Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: Colors.green[50], borderRadius: BorderRadius.circular(10)), child: Row(children:[ const Icon(Icons.info, color: kGreen, size: 18), const SizedBox(width: 6), Expanded(child: Text("Emergency on back: $schoolEmergencyNumber • Valid Till: $idCardValidTill", style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.grey[700]))), ]))),
      Expanded(child:ListView.builder(itemCount:list.length, itemBuilder:(ctx,i){ final s=list[i]; return Card(margin:const EdgeInsets.symmetric(horizontal:12,vertical:4), child:ListTile(leading:CircleAvatar(backgroundColor:kGreen, foregroundColor:Colors.white, backgroundImage: s.photoPath != null && File(s.photoPath!).existsSync() ? FileImage(File(s.photoPath!)) : null, child: s.photoPath == null || !File(s.photoPath!).existsSync() ? Text(getDisplayInitial(s.name)) : null), title:Text(s.name, style:const TextStyle(fontWeight:FontWeight.bold)), subtitle:Text("${s.admissionNo} • ${s.studentClass}"), trailing:Row(mainAxisSize:MainAxisSize.min, children:[ IconButton(icon:const Icon(Icons.print, color:kGreen), onPressed:()=>printOneIdCard(s)), IconButton(icon:const Icon(Icons.share, color:kGreen), onPressed:()=>shareOneIdCardPdf(s)) ]))); })),
    ])));
  }
}

// ================= ADMIN SETTINGS =================
class AdminScreen extends StatefulWidget { const AdminScreen({super.key}); @override State<AdminScreen> createState()=>_AdminScreenState(); }
class _AdminScreenState extends State<AdminScreen>{
  @override Widget build(BuildContext context){
    return SafeArea(child: Scaffold(appBar:AppBar(title:const Text("Admin Settings"), backgroundColor: kGreen), body:ListView(children:[
      const Padding(padding:EdgeInsets.all(16), child:Text("Term & Session", style:TextStyle(fontSize:18, fontWeight:FontWeight.bold))),
      ListTile(leading:const Icon(Icons.calendar_today, color:kGreen), title:Text("Term: $currentTerm", style:const TextStyle(fontWeight:FontWeight.bold)), subtitle:Text("Session: $currentSession"), trailing:const Icon(Icons.edit, color:kGreen), onTap:() async {
        String term = currentTerm; final sessC = TextEditingController(text: currentSession);
        final ok = await showDialog<bool>(context:context, builder:(ctx)=>AlertDialog(title:const Text("Change Term & Session"), content:Column(mainAxisSize:MainAxisSize.min, children:[DropdownButtonFormField<String>(value:term, items:['1st Term','2nd Term','3rd Term'].map((e)=>DropdownMenuItem(value:e, child:Text(e))).toList(), onChanged:(v)=>term=v!), const SizedBox(height:12), TextField(controller:sessC, decoration:const InputDecoration(labelText:"Session e.g 2025/2026"))]), actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false), child:const Text("Cancel")), ElevatedButton(onPressed:()=>Navigator.pop(ctx,true), child:const Text("Save"))]));
        if(ok==true){ setState((){ currentTerm=term; currentSession=sessC.text.trim(); }); await saveSchoolDataOffline(); }
      }),
      const Divider(),
      const Padding(padding:EdgeInsets.all(16), child:Text("Classes", style:TextStyle(fontSize:18, fontWeight:FontWeight.bold))),
      for(var cl in schoolClasses) ListTile(leading:const Icon(Icons.class_, color:kGreen), title:Text(cl, style:const TextStyle(fontWeight:FontWeight.bold)), trailing:IconButton(icon:const Icon(Icons.delete, color:Colors.red), onPressed:() async { setState(()=> schoolClasses.remove(cl)); await saveSchoolDataOffline(); })),
      Padding(padding:const EdgeInsets.symmetric(horizontal:16), child:SizedBox(width:double.infinity, child:OutlinedButton.icon(icon:const Icon(Icons.add), label:const Text("ADD NEW CLASS"), onPressed:() async { final c = TextEditingController(); final ok = await showDialog<bool>(context:context, builder:(ctx)=>AlertDialog(title:const Text("Add New Class"), content:TextField(controller:c, textCapitalization:TextCapitalization.characters, decoration:const InputDecoration(labelText:"e.g SS3B / JSS1A")), actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false), child:const Text("Cancel")), ElevatedButton(onPressed:()=>Navigator.pop(ctx,true), child:const Text("Save"))])); if(ok==true && c.text.trim().isNotEmpty){ final v=c.text.trim().toUpperCase(); if(!schoolClasses.contains(v)){ setState(()=> schoolClasses.add(v)); await saveSchoolDataOffline(); } } }))),
      const SizedBox(height:16),
      const Padding(padding:EdgeInsets.all(16), child:Text("Subjects", style:TextStyle(fontSize:18, fontWeight:FontWeight.bold))),
      for(var sb in schoolSubjects) ListTile(leading:const Icon(Icons.book, color:kGreen), title:Text(sb, style:const TextStyle(fontWeight:FontWeight.bold)), trailing:IconButton(icon:const Icon(Icons.delete, color:Colors.red), onPressed:() async { setState(()=> schoolSubjects.remove(sb)); await saveSchoolDataOffline(); })),
      Padding(padding:const EdgeInsets.symmetric(horizontal:16), child:SizedBox(width:double.infinity, child:OutlinedButton.icon(icon:const Icon(Icons.add), label:const Text("ADD NEW SUBJECT"), onPressed:() async { final c = TextEditingController(); final ok = await showDialog<bool>(context:context, builder:(ctx)=>AlertDialog(title:const Text("Add New Subject"), content:TextField(controller:c, textCapitalization:TextCapitalization.words, decoration:const InputDecoration(labelText:"e.g Further Maths")), actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false), child:const Text("Cancel")), ElevatedButton(onPressed:()=>Navigator.pop(ctx,true), child:const Text("Save"))])); if(ok==true && c.text.trim().isNotEmpty){ final v=c.text.trim(); if(!schoolSubjects.contains(v)){ setState(()=> schoolSubjects.add(v)); await saveSchoolDataOffline(); } } }))),
      const Divider(),
      const Padding(padding:EdgeInsets.all(16), child:Text("ID Card Settings", style:TextStyle(fontSize:18, fontWeight:FontWeight.bold))),
      SwitchListTile(secondary: const Icon(Icons.style, color: kGreen), activeColor: kGreen,
        title: Text("ID Card Layout: ${schoolIdCardStyle == IdCardStyle.horizontal ? 'HORIZONTAL' : 'VERTICAL'}", style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text("Tap to switch to ${schoolIdCardStyle == IdCardStyle.horizontal ? 'VERTICAL' : 'HORIZONTAL'}"),
        value: schoolIdCardStyle == IdCardStyle.horizontal,
        onChanged: (val) async { setState(()=> schoolIdCardStyle = val ? IdCardStyle.horizontal : IdCardStyle.vertical); await saveSchoolDataOffline(); },
      ),
      ListTile(leading:const Icon(Icons.badge, color:kGreen), title:Text("Valid Till: $idCardValidTill", style:const TextStyle(fontWeight:FontWeight.bold)), subtitle:const Text("Tap to change - Applies to all ID Cards"), trailing:const Icon(Icons.edit, color:kGreen), onTap:() async { final c = TextEditingController(text:idCardValidTill); final ok = await showDialog<bool>(context:context, builder:(ctx)=>AlertDialog(title:const Text("Set ID Card Valid Till"), content:TextField(controller:c, decoration:const InputDecoration(labelText:"e.g June 2028 / July 2029")), actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false), child:const Text("Cancel")), ElevatedButton(onPressed:()=>Navigator.pop(ctx,true), child:const Text("Save"))])); if(ok==true && c.text.isNotEmpty){ setState(()=> idCardValidTill=c.text.trim()); await saveSchoolDataOffline(); } }),
      ListTile(leading:const Icon(Icons.emergency, color:Colors.red), title:Text("Emergency Number: $schoolEmergencyNumber", style:const TextStyle(fontWeight:FontWeight.bold)), subtitle:const Text("This number prints on BACK of every ID Card"), trailing:const Icon(Icons.edit, color:kGreen), onTap:() async { final c = TextEditingController(text:schoolEmergencyNumber); final ok = await showDialog<bool>(context:context, builder:(ctx)=>AlertDialog(title:const Text("Emergency Number for ID Card"), content:TextField(controller:c, keyboardType:TextInputType.phone, decoration:const InputDecoration(labelText:"e.g 0803 456 7890", hintText:"0800 000 0000")), actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false), child:const Text("Cancel")), ElevatedButton(onPressed:()=>Navigator.pop(ctx,true), child:const Text("Save"))])); if(ok==true && c.text.isNotEmpty){ setState(()=> schoolEmergencyNumber=c.text.trim()); await saveSchoolDataOffline(); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text("Emergency updated to $schoolEmergencyNumber - Reprint ID Cards to see it"))); } }),
      const Divider(),
      const Padding(padding:EdgeInsets.all(16), child:Text("Teachers", style:TextStyle(fontSize:18, fontWeight:FontWeight.bold))),
      for(var t in schoolTeachers) ListTile(leading:CircleAvatar(backgroundColor:kGreen, foregroundColor:Colors.white, child:Text(getDisplayInitial(t.name))), title:Text(t.name, style:const TextStyle(fontWeight:FontWeight.bold)), subtitle:Text("${t.username} • ${t.assignedClasses.join(', ')} • ${t.assignedSubjects.join(', ')}${t.isClassTeacher ? ' • Class Teacher' : ''}"), trailing:Row(mainAxisSize:MainAxisSize.min, children:[IconButton(icon:const Icon(Icons.edit, color:kGreen), onPressed:()=>_editTeacher(t)), IconButton(icon:const Icon(Icons.delete, color:Colors.red), onPressed:() async{ setState(()=>schoolTeachers.remove(t)); await saveTeachersOffline(); })])),
      Padding(padding:const EdgeInsets.all(16), child:Column(children:[
        SizedBox(width:double.infinity, child:ElevatedButton.icon(style: ElevatedButton.styleFrom(backgroundColor: kGreen), icon:const Icon(Icons.add, color: Colors.white), label:const Text("ADD NEW TEACHER", style: TextStyle(color: Colors.white)), onPressed:()=>_addTeacher())),
        const SizedBox(height:10),
        SizedBox(width:double.infinity, child:OutlinedButton.icon(icon:const Icon(Icons.lock), label:const Text("CHANGE MY PASSWORD"), onPressed:()=>_changePass())),
        const SizedBox(height:10),
        SizedBox(width:double.infinity, child:OutlinedButton.icon(icon:const Icon(Icons.admin_panel_settings), label:const Text("ADD NEW ADMIN / PRINCIPAL"), onPressed:()=>_addAdmin())),
        const SizedBox(height:20), const Text("All changes save immediately. No Save All needed.", style:TextStyle(fontSize:12, color:Colors.black54), textAlign:TextAlign.center),
      ])),
    ])));
  }
  void _addTeacher() async {
    final nameC = TextEditingController(); final userC = TextEditingController(); final passC = TextEditingController();
    List<String> classes = []; List<String> subjects = []; bool isCT = false;
    await showDialog<bool>(context:context, builder:(ctx)=>StatefulBuilder(builder: (context, setDialogState) {
      return AlertDialog(title:const Text("Add New Teacher"), content:SingleChildScrollView(child:Column(children:[
        TextField(controller:nameC, decoration:const InputDecoration(labelText:"Full Name e.g Mr. Habibu Armaya'u")), TextField(controller:userC, decoration:const InputDecoration(labelText:"Username e.g HABIBU")), TextField(controller:passC, decoration:const InputDecoration(labelText:"Password")),
        CheckboxListTile(title:const Text("Is Class Teacher?"), value:isCT, onChanged:(v)=>setDialogState(()=>isCT=v!)),
        const Text("Classes:", style:TextStyle(fontWeight:FontWeight.bold)),
        for(var cl in schoolClasses) CheckboxListTile(title:Text(cl), value:classes.contains(cl), onChanged:(v){ setDialogState(()=> v==true ? classes.add(cl) : classes.remove(cl)); }),
        const Text("Subjects:", style:TextStyle(fontWeight:FontWeight.bold)),
        for(var sb in schoolSubjects) CheckboxListTile(title:Text(sb), value:subjects.contains(sb), onChanged:(v){ setDialogState(()=> v==true ? subjects.add(sb) : subjects.remove(sb)); }),
      ])), actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false), child:const Text("Cancel")), ElevatedButton(onPressed:()=>Navigator.pop(ctx,true), child:const Text("Save"))]);
    })).then((ok) async { if(ok==true && nameC.text.isNotEmpty){ setState(()=>schoolTeachers.add(Teacher(name:nameC.text, username:userC.text.toUpperCase(), password:passC.text, assignedClasses:classes, assignedSubjects:subjects, isClassTeacher:isCT))); await saveTeachersOffline(); } });
  }
  void _editTeacher(Teacher t) async { final nameC=TextEditingController(text:t.name); final passC=TextEditingController(text:t.password); final ok=await showDialog<bool>(context:context, builder:(c)=>AlertDialog(title:Text("Edit - ${t.name}"), content:Column(mainAxisSize:MainAxisSize.min, children:[TextField(controller:nameC, decoration:const InputDecoration(labelText:"Full Name")), TextField(controller:passC, decoration:const InputDecoration(labelText:"Password"))]), actions:[TextButton(onPressed:()=>Navigator.pop(c,false), child:const Text("Cancel")), ElevatedButton(onPressed:()=>Navigator.pop(c,true), child:const Text("Save"))])); if(ok==true){ setState((){ t.name=nameC.text; t.password=passC.text; }); await saveTeachersOffline(); } }
  void _changePass() async { final oldC=TextEditingController(); final newC=TextEditingController(); final ok=await showDialog<bool>(context:context, builder:(c)=>AlertDialog(title:const Text("Change My Password"), content:Column(mainAxisSize:MainAxisSize.min, children:[TextField(controller:oldC, decoration:const InputDecoration(labelText:"Old Password")), TextField(controller:newC, decoration:const InputDecoration(labelText:"New Password"))]), actions:[TextButton(onPressed:()=>Navigator.pop(c,false), child:const Text("Cancel")), ElevatedButton(onPressed:()=>Navigator.pop(c,true), child:const Text("Save"))])); if(ok==true){ final done=await changeAdminPassword(oldC.text, newC.text); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(done?"Password changed":"Failed"))); } }
  void _addAdmin() async { final nameC=TextEditingController(); final userC=TextEditingController(); final passC=TextEditingController(); final ok=await showDialog<bool>(context:context, builder:(c)=>AlertDialog(title:const Text("Add New Admin / Principal"), content:Column(mainAxisSize:MainAxisSize.min, children:[TextField(controller:nameC, decoration:const InputDecoration(labelText:"Full Name - For Principal use: Principal - Name")), TextField(controller:userC, decoration:const InputDecoration(labelText:"Username - For Principal use: PRINCIPAL")), TextField(controller:passC, decoration:const InputDecoration(labelText:"Password"))]), actions:[TextButton(onPressed:()=>Navigator.pop(c,false), child:const Text("Cancel")), ElevatedButton(onPressed:()=>Navigator.pop(c,true), child:const Text("Save"))])); if(ok==true){ await saveNewAdminToFirebase(userC.text, passC.text, nameC.text); ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text("Admin / Principal added - Saves immediately"))); } }
}
