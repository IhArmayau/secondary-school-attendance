import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:image_picker/image_picker.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/student.dart';
import 'ai_suite_tab.dart';

// External references and helper functions from main.dart
external String get appLogo;
external List<String> get schoolClasses;
external List<String> get schoolSubjects;
external String get currentTerm;
external set currentTerm(String v);
external String get currentSession;
external set currentSession(String v);
external List<Student> get schoolStudents;
external List<Teacher> get schoolTeachers;

external Teacher? get currentTeacher;
external set currentTeacher(Teacher? t);

external Map get resultScores;
external Map get attendanceMap;
external List get pendingSyncAttendance;

external bool get isAdminLoggedIn;
external set isAdminLoggedIn(bool v);

external bool get isPrincipalLoggedIn;
external set isPrincipalLoggedIn(bool v);

external String? get currentAdminName;
external IdCardStyle get schoolIdCardStyle;
external set schoolIdCardStyle(IdCardStyle s);
external String get idCardValidTill;
external set idCardValidTill(String v);
external String get schoolEmergencyNumber;
external set schoolEmergencyNumber(String n);

external String todayKey();
external String getDisplayInitial(String fullName);
external List<String> allowedClassesForCurrentUser();
external List<String> allowedSubjectsForCurrentUser();
external Future<bool> checkAdminLogin(String u, String p);
external Future<void> saveSchoolDataOffline();
external Future<void> saveTeachersOffline();
external Future<int> syncAttendanceToFirebase();
external Future<void> saveAttendanceOffline();
external int totalForStudent(String adm);
external double avgForStudent(String adm);
external int positionForStudent(Student s);
external String positionSuffix(int pos);
external int totalInClass(String cls);
external String gradeFor(int t);
external Widget scoreText(List? existing);
external Future<void> printOneStudentReport(Student s);
external Future<void> shareOneStudentPdf(Student s);
external Future<void> openWhatsAppForStudent(Student s, BuildContext context);
external Future<void> printOneIdCard(Student s);
external Future<void> shareOneIdCardPdf(Student s);
external Future<void> printAllStudentsInClass(String cls);
external Future<File> exportResultsToExcel(String cls);
external Future<File> exportAttendanceToExcel(String dateKey, String cls);
external Future<void> printAllIdCardsInClass(String cls);
external Future<void> shareAllIdCardsPdf(String cls);
external Future<bool> changeAdminPassword(String oldPass, String newPass);
external Future<void> saveNewAdminToFirebase(String u, String p, String n);

// Helper: safe avatar without blocking existsSync in build()
Widget studentAvatar(Student s, {double radius = 20}) {
  // Don't use File.existsSync() in build - it freezes UI.
  // If photoPath is set, try to show it, fallback to initial on error.
  if (s.photoPath != null && s.photoPath!.isNotEmpty) {
    return CircleAvatar(
      radius: radius,
      backgroundImage: FileImage(File(s.photoPath!)),
      onBackgroundImageError: (_, __) {},
      child: null,
    );
  }
  return CircleAvatar(
    radius: radius,
    child: Text(getDisplayInitial(s.name)),
  );
}

class LoginScreen extends StatefulWidget { const LoginScreen({super.key}); @override State<LoginScreen> createState()=>_LoginScreenState(); }
class _LoginScreenState extends State<LoginScreen>{
  final uC=TextEditingController(); final pC=TextEditingController(); bool loading=false; bool _obscurePassword=true; String? err;
  @override void dispose(){ uC.dispose(); pC.dispose(); super.dispose(); }

  Future<void> _doLogin() async {
    final u=uC.text.trim();
    final p=pC.text.trim();
    if(u.isEmpty || p.isEmpty){ setState(()=> err="Enter username and password."); return; }
    setState((){ loading=true; err=null; });

    try {
      // FIX: Call checkAdminLogin ONCE only, with timeout. Old code called it twice.
      final isAdmin = await checkAdminLogin(u, p).timeout(const Duration(seconds: 5));
      if(isAdmin){
        // PRINCIPAL if username contains PRINCIPAL, else ADMIN
        if(u.toUpperCase().contains('PRINCIPAL')){
          isPrincipalLoggedIn = true;
          isAdminLoggedIn = false;
        } else {
          isAdminLoggedIn = true;
          isPrincipalLoggedIn = false;
        }
        currentTeacher = null;
        if(!mounted) return;
        setState(()=>loading=false);
        Navigator.pushReplacement(context, MaterialPageRoute(builder:(_)=>const HomeDashboard()));
        return;
      }

      // Try teacher - local list, no network, instant
      try{
        final found=schoolTeachers.firstWhere((t)=>t.username==u.toUpperCase() && t.password==p);
        currentTeacher=found;
        isAdminLoggedIn=false;
        isPrincipalLoggedIn=false;
        if(!mounted) return;
        setState(()=>loading=false);
        Navigator.pushReplacement(context, MaterialPageRoute(builder:(_)=>const HomeDashboard()));
        return;
      }catch(e){}

      if(!mounted) return;
      setState((){ loading=false; err="Wrong username or password."; });
    } on TimeoutException {
      if(!mounted) return;
      setState((){ loading=false; err="Network slow. Try offline login again."; });
    } catch(e){
      if(!mounted) return;
      setState((){ loading=false; err="Login failed. Try again."; });
    }
  }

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
              const Text("Attendance • Results • ID Cards • Reports • AI Suite", style:TextStyle(color:Colors.white70,fontSize:12)),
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
                        onPressed:loading?null:_doLogin,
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
  String get roleText => isAdminLoggedIn ? 'Admin' : (isPrincipalLoggedIn ? 'Principal' : 'Teacher');
  @override Widget build(BuildContext context){
    final pages = isAdminLoggedIn
        ? [const DashboardHome(), const StudentsScreen(), const AttendanceScreen(), const ResultsScreen(), const IdCardsScreen(), const AiSuiteScreen(), const AdminScreen()]
        : (isPrincipalLoggedIn
            ? [const DashboardHome(), const StudentsScreen(), const AttendanceScreen(), const ResultsScreen(), const IdCardsScreen(), const AiSuiteScreen()]
            : [const DashboardHome(), const StudentsScreen(), const AttendanceScreen(), const ResultsScreen(), const AiSuiteScreen()]);

    // Safety: if _idx out of range after role change, reset to 0
    if(_idx >= pages.length) _idx = 0;

    return Scaffold(
      appBar: AppBar(title: Text("FSTC Jalingo - $roleText"), backgroundColor: const Color(0xFF0F5B2E), actions:[ IconButton(icon:const Icon(Icons.logout), onPressed:(){ isAdminLoggedIn=false; isPrincipalLoggedIn=false; currentTeacher=null; Navigator.pushReplacement(context, MaterialPageRoute(builder:(_)=>const LoginScreen())); }) ]),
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
          const BottomNavigationBarItem(icon:Icon(Icons.psychology), label:"AI Suite"),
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
    final totalStudents = (isAdminLoggedIn || isPrincipalLoggedIn)
        ? schoolStudents.length
        : schoolStudents.where((s) => (currentTeacher?.assignedClasses ?? []).contains(s.studentClass)).length;
    final totalTeachers = schoolTeachers.length;
    final todayPresent = schoolStudents.where((s){ final k="${todayKey()}_${s.studentClass}"; return (attendanceMap[k]??[]).contains(s.admissionNo); }).length;

    String rawName = (isAdminLoggedIn || isPrincipalLoggedIn) ? (currentAdminName ?? (isPrincipalLoggedIn ? 'Principal' : 'Admin')) : (currentTeacher?.name ?? 'Teacher');
    String formattedWelcomeName = (isAdminLoggedIn || isPrincipalLoggedIn)
        ? rawName
        : (rawName.startsWith('Mr.') || rawName.startsWith('Mrs.') || rawName.startsWith('Miss') ? rawName : 'Mr. $rawName');

    return ListView(padding:const EdgeInsets.all(16), children:[
      Container(padding:const EdgeInsets.all(18), decoration:BoxDecoration(color:const Color(0xFF0F5B2E), borderRadius:BorderRadius.circular(16)), child:Column(crossAxisAlignment:CrossAxisAlignment.start, children:[
        Text("Welcome, $formattedWelcomeName", style:const TextStyle(color:Colors.white,fontSize:20,fontWeight:FontWeight.bold)),
        Text(isAdminLoggedIn ? "Admin Dashboard" : (isPrincipalLoggedIn ? "Principal Dashboard" : "Teacher Dashboard"), style:const TextStyle(color:Colors.white70)),
        const SizedBox(height:10),
        Row(children:[
          Expanded(child:_statBox("$totalStudents", (isAdminLoggedIn || isPrincipalLoggedIn) ? "Students" : "My Students")),
          if(isAdminLoggedIn || isPrincipalLoggedIn) ...[
            const SizedBox(width:8),
            Expanded(child:_statBox("$totalTeachers","Teachers")),
          ],
          const SizedBox(width:8),
          Expanded(child:_statBox("$todayPresent", (isAdminLoggedIn || isPrincipalLoggedIn) ? "Present Today" : "Present Today (My Class)")),
        ]),
      ])),
      const SizedBox(height:16),
      Row(children:[
        Expanded(child:ListTile(tileColor:Colors.white, shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(12)), leading:const Icon(Icons.calendar_today,color:Color(0xFF0F5B2E)), title:Text(currentTerm, style:const TextStyle(fontWeight:FontWeight.bold)), subtitle:Text(currentSession))),
        const SizedBox(width:8),
        Expanded(child:ListTile(tileColor:Colors.white, shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(12)), leading:const Icon(Icons.class_,color:Colors.blue), title:Text((isAdminLoggedIn || isPrincipalLoggedIn) ? "All Classes" : (currentTeacher?.assignedClasses.join(", ") ?? ""), style:const TextStyle(fontWeight:FontWeight.bold)), subtitle:Text((isAdminLoggedIn || isPrincipalLoggedIn) ? "${schoolClasses.length} Classes" : "${(currentTeacher?.assignedSubjects ?? []).length} Subjects Assigned")))
      ]),
      const SizedBox(height:16),
      const Text("Quick Actions", style:TextStyle(fontSize:16,fontWeight:FontWeight.bold)),
      const SizedBox(height:8),
      Wrap(spacing:8, runSpacing:8, children:[
        _action(context, "Attendance", Icons.check_circle, ()=>Navigator.push(context, MaterialPageRoute(builder:(_)=>const AttendanceScreen()))),
        _action(context, "Results", Icons.bar_chart, ()=>Navigator.push(context, MaterialPageRoute(builder:(_)=>const ResultsScreen()))),
        _action(context, "AI Lesson Plan", Icons.auto_stories, ()=>Navigator.push(context, MaterialPageRoute(builder:(_)=>const AiSuiteScreen()))),
        if(isAdminLoggedIn || isPrincipalLoggedIn)
          _action(context, "ID Cards", Icons.badge, ()=>Navigator.push(context, MaterialPageRoute(builder:(_)=>const IdCardsScreen()))),
        if(isAdminLoggedIn)
          _action(context, "Add Student", Icons.person_add, ()=>Navigator.push(context, MaterialPageRoute(builder:(_)=>const StudentsScreen()))),
      ]),
      const SizedBox(height:16),
      const Text("Recent Students", style:TextStyle(fontSize:16,fontWeight:FontWeight.bold)),
      const SizedBox(height:8),
      for(var s in schoolStudents.take(5)) ListTile(
        tileColor:Colors.white,
        shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(10)),
        leading: studentAvatar(s),
        title:Text(s.name, style:const TextStyle(fontWeight:FontWeight.bold)),
        subtitle:Text("${s.admissionNo} • ${s.studentClass}"),
        trailing:Text(resultScores.containsKey(s.admissionNo) ? "${totalForStudent(s.admissionNo)} pts" : "No result yet")
      ),
    ]);
  }
  Widget _statBox(String v, String l)=>Container(padding:const EdgeInsets.all(10), decoration:BoxDecoration(color:Colors.white.withOpacity(0.15), borderRadius:BorderRadius.circular(10)), child:Column(children:[Text(v, style:const TextStyle(color:Colors.white,fontSize:18,fontWeight:FontWeight.bold)), Text(l, style:const TextStyle(color:Colors.white70,fontSize:11))]));
  Widget _action(BuildContext ctx, String label, IconData icon, VoidCallback onTap)=>GestureDetector(onTap:onTap, child:Container(width:110, padding:const EdgeInsets.all(12), decoration:BoxDecoration(color:Colors.white, borderRadius:BorderRadius.circular(12), border:Border.all(color:Colors.grey.shade200)), child:Column(children:[Icon(icon,color:const Color(0xFF0F5B2E)), const SizedBox(height:6), Text(label, textAlign:TextAlign.center, style:const TextStyle(fontSize:11,fontWeight:FontWeight.bold))])) );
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
              leading: studentAvatar(s),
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
                    await FirebaseFirestore.instance.collection('school_students').doc(s.admissionNo.replaceAll('/', '_')).delete().timeout(const Duration(seconds: 3));
                  } catch (e) {}
                  await saveSchoolDataOffline();
                }
              }, itemBuilder:(_)=>[
                if (isAdminLoggedIn) ...[
                  const PopupMenuItem(value:'report', child:Text("Print Report")),
                  const PopupMenuItem(value:'share', child:Text("Share Report PDF")),
                  const PopupMenuItem(value:'id', child:Text("Print ID Card")),
                  const PopupMenuItem(value:'whatsapp', child:Text("Send to Parent WhatsApp")),
                  const PopupMenuItem(value:'edit', child:Text("Edit Student")),
                  const PopupMenuItem(value:'delete', child:Text("Delete Student")),
                ] else if (isPrincipalLoggedIn) ...[
                  const PopupMenuItem(value:'report', child:Text("Print Report")),
                  const PopupMenuItem(value:'share', child:Text("Share Report PDF")),
                  const PopupMenuItem(value:'id', child:Text("Print ID Card")),
                  const PopupMenuItem(value:'whatsapp', child:Text("Send to Parent WhatsApp")),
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
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text("Error: Admission number already exists!")));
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
          child: CircleAvatar(radius: 30, backgroundImage: pickedPhoto != null ? FileImage(File(pickedPhoto!)) : null, child: pickedPhoto == null ? const Icon(Icons.camera_alt) : null),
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
  String selectedClass=''; String dateKey=''; bool showScanner=false; bool _isScanning=false;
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
            Padding(padding:const EdgeInsets.all(12), child:Row(children:[ Expanded(child:DropdownButtonFormField<String>(value: classes.contains(selectedClass) ? selectedClass : (classes.isNotEmpty ? classes.first : null), items:classes.map((e)=>DropdownMenuItem(value:e, child:Text(e))).toList(), onChanged:(v)=>setState(()=>selectedClass=v!))), const SizedBox(width:8), Expanded(child:ElevatedButton.icon(style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0F5B2E)), icon:const Icon(Icons.qr_code_scanner, color: Colors.white), label:const Text("SCAN ID", style: TextStyle(color: Colors.white)), onPressed:()=>setState(()=>showScanner=true))) ])),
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
              if(isAdminLoggedIn || isPrincipalLoggedIn) TextButton(onPressed:() async { final f=await exportAttendanceToExcel(dateKey, selectedClass); await Share.shareXFiles([XFile(f.path)]); }, child:const Text("Export Excel")),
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
                                } else if(!list.contains(s.admissionNo)){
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
                            try { await syncAttendanceToFirebase().timeout(const Duration(seconds: 3)); } catch(e){}
                          },
                        ),
                      ],
                    ),
                  ),
                );
              },
            )),
            Padding(padding:const EdgeInsets.all(12), child:SizedBox(width:double.infinity, child:ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0F5B2E)), onPressed:() async { final n=await syncAttendanceToFirebase().timeout(const Duration(seconds: 4), onTimeout: ()=>0); if (!mounted) return; ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(n==0?"Saved & Synced":"Synced $n"))); }, child:const Text("SAVE & SYNC", style: TextStyle(color: Colors.white))))),
          ],
        ),
      ),
    );
  }
  Widget _buildScanner(){
    return Scaffold(
      appBar:AppBar(title:const Text("Scan Student ID"), leading:IconButton(icon:const Icon(Icons.close), onPressed:()=>setState(()=>showScanner=false))),
      body:MobileScanner(onDetect:(cap){
        if(_isScanning) return;
        final code=cap.barcodes.firstOrNull?.rawValue;
        if(code==null) return;
        _isScanning = true;
        final key="${dateKey}_$selectedClass";
        final student=schoolStudents.firstWhere((s)=>s.admissionNo==code, orElse:()=>Student(name:'', admissionNo:'', studentClass:''));
        if(student.admissionNo.isEmpty){
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text("Not found: $code")));
          Future.delayed(const Duration(seconds: 1), ()=> _isScanning = false);
          return;
        }
        if(student.studentClass!=selectedClass){
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text("${student.name} is in ${student.studentClass}, not $selectedClass")));
          Future.delayed(const Duration(seconds: 1), ()=> _isScanning = false);
          return;
        }
        setState((){
          showScanner=false;
          _isScanning = false;
          final list = attendanceMap.putIfAbsent(key, () => []) as List;
          if(!list.contains(student.admissionNo)) list.add(student.admissionNo);
        });
        saveAttendanceOffline();
        try { syncAttendanceToFirebase(); } catch(e){}
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text("${student.name} marked Present")));
      })
    );
  }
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
              if (isAdminLoggedIn || isPrincipalLoggedIn) ...[
                const SizedBox(width:8),
                ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0F5B2E)), onPressed:() async { await printAllStudentsInClass(selectedClass); }, child:const Text("Print All", style: TextStyle(color: Colors.white))),
                const SizedBox(width:6),
                ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: Colors.blue[800]), onPressed:() async { final f=await exportResultsToExcel(selectedClass); await Share.shareXFiles([XFile(f.path)]); }, child:const Text("Excel", style: TextStyle(color: Colors.white)))
              ]
            ])),
            Expanded(child:ListView.builder(itemCount:students.length, itemBuilder:(ctx,i){
              final s=students[i];
              final existing=(resultScores[s.admissionNo]??{})[selectedSubject];
              final hasScores = (resultScores[s.admissionNo] ?? {}).isNotEmpty;
              return Card(margin:const EdgeInsets.symmetric(horizontal:12,vertical:4), child:ExpansionTile(
                leading: studentAvatar(s),
                title:Text(s.name, style:const TextStyle(fontWeight:FontWeight.bold)), subtitle:Column(crossAxisAlignment:CrossAxisAlignment.start, children:[ Text(s.admissionNo), scoreText(existing), Text("Total: ${hasScores ? totalForStudent(s.admissionNo) : '-'} • Avg: ${hasScores ? avgForStudent(s.admissionNo).toStringAsFixed(1) : '-'} • Pos: ${hasScores ? positionSuffix(positionForStudent(s)) : '-'}", style:const TextStyle(fontSize:11)) ]), children:[
              Padding(padding:const EdgeInsets.all(12), child:Column(children:[
                if(isAdminLoggedIn)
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
                if (isAdminLoggedIn || isPrincipalLoggedIn) ...[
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
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text("CA max 40, Exam max 60")));
          return;
        }
        setState((){
          resultScores.putIfAbsent(s.admissionNo, () => {})[subj] = [ca, ex];
        });
        await saveSchoolDataOffline();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text("Saved ${s.name} - $subj: ${ca+ex}")));
      }, child:const Text("Save", style: TextStyle(color: Colors.white))),
    ]);
  }
}

class IdCardsScreen extends StatefulWidget { const IdCardsScreen({super.key}); @override State<IdCardsScreen> createState()=>_IdCardsScreenState(); }
class _IdCardsScreenState extends State<IdCardsScreen>{
  String filterClass='All';
  @override Widget build(BuildContext context){
    final classes=allowedClassesForCurrentUser();
    final list=schoolStudents.where((s)=> filterClass=='All' || s.studentClass==filterClass).toList();
    return SafeArea(
      child: Scaffold(
        backgroundColor: Colors.white,
        body: Column(
          children:[
            Padding(padding:const EdgeInsets.all(12), child:Row(children:[ Expanded(child:DropdownButtonFormField<String>(value:filterClass, items:[const DropdownMenuItem(value: 'All', child: Text('All')), ...classes.map((e)=>DropdownMenuItem(value:e, child:Text(e)))].toList(), onChanged:(v)=>setState(()=>filterClass=v!))), const SizedBox(width:8), ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0F5B2E)), onPressed:() async { await printAllIdCardsInClass(filterClass); }, child:const Text("Print All", style: TextStyle(color: Colors.white))), const SizedBox(width:6), ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: Colors.blue[800]), onPressed:() async { await shareAllIdCardsPdf(filterClass); }, child:const Text("Share PDF", style: TextStyle(color: Colors.white)))])),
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
            Expanded(child:ListView.builder(itemCount:list.length, itemBuilder:(ctx,i){ final s=list[i]; return Card(margin:const EdgeInsets.symmetric(horizontal:12,vertical:4), child:ListTile(leading: studentAvatar(s), title:Text(s.name, style:const TextStyle(fontWeight:FontWeight.bold)), subtitle:Text("${s.admissionNo} • ${s.studentClass} • Valid Till $idCardValidTill"), trailing:Row(mainAxisSize:MainAxisSize.min, children:[ IconButton(icon:const Icon(Icons.print, color:Color(0xFF0F5B2E)), onPressed:()=>printOneIdCard(s)), IconButton(icon:const Icon(Icons.share, color:Colors.blue), onPressed:()=>shareOneIdCardPdf(s)) ]))); })),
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
          ListTile(leading:const Icon(Icons.calendar_today, color:Color(0xFF0F5B2E)), title:Text("Term: $currentTerm", style:const TextStyle(fontWeight:FontWeight.bold)), subtitle:Text("Session: $currentSession"), trailing:const Icon(Icons.edit, color:Colors.blue), onTap:() async {
            String term = currentTerm; final sessC = TextEditingController(text: currentSession);
            final ok = await showDialog<bool>(context:context, builder:(ctx)=>AlertDialog(title:const Text("Change Term & Session"), content:Column(mainAxisSize:MainAxisSize.min, children:[DropdownButtonFormField<String>(value:term, items:['1st Term','2nd Term','3rd Term'].map((e)=>DropdownMenuItem(value:e, child:Text(e))).toList(), onChanged:(v)=>term=v!), const SizedBox(height:12), TextField(controller:sessC, decoration:const InputDecoration(labelText:"Session e.g 2025/2026"))]), actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false), child:const Text("Cancel")), ElevatedButton(onPressed:()=>Navigator.pop(ctx,true), child:const Text("Save"))]));
            if(ok==true){
              // FIX: Actually update global vars - old code did nothing here
              currentTerm = term;
              currentSession = sessC.text.trim();
              setState((){});
              await saveSchoolDataOffline();
            }
          }),
          const Divider(),
          const Padding(padding:EdgeInsets.all(16), child:Text("Classes", style:TextStyle(fontSize:18, fontWeight:FontWeight.bold))),
          for(var cl in List.from(schoolClasses)) ListTile(leading:const Icon(Icons.class_, color:Colors.blue), title:Text(cl, style:const TextStyle(fontWeight:FontWeight.bold)), trailing:IconButton(icon:const Icon(Icons.delete, color:Colors.red), onPressed:() async { setState(()=> schoolClasses.remove(cl)); await saveSchoolDataOffline(); })),
          Padding(padding:const EdgeInsets.symmetric(horizontal:16), child:SizedBox(width:double.infinity, child:OutlinedButton.icon(icon:const Icon(Icons.add), label:const Text("ADD NEW CLASS"), onPressed:() async {
            final c = TextEditingController(); final ok = await showDialog<bool>(context:context, builder:(ctx)=>AlertDialog(title:const Text("Add New Class"), content:TextField(controller:c, textCapitalization:TextCapitalization.characters, decoration:const InputDecoration(labelText:"e.g SS3B / JSS1A")), actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false), child:const Text("Cancel")), ElevatedButton(onPressed:()=>Navigator.pop(ctx,true), child:const Text("Save"))]));
            if(ok==true && c.text.trim().isNotEmpty){ final v=c.text.trim().toUpperCase(); if(!schoolClasses.contains(v)){ setState(()=> schoolClasses.add(v)); await saveSchoolDataOffline(); } }
          }))),
          const SizedBox(height:16),
          const Padding(padding:EdgeInsets.all(16), child:Text("Subjects", style:TextStyle(fontSize:18, fontWeight:FontWeight.bold))),
          for(var sb in List.from(schoolSubjects)) ListTile(leading:const Icon(Icons.book, color:Colors.purple), title:Text(sb, style:const TextStyle(fontWeight:FontWeight.bold)), trailing:IconButton(icon:const Icon(Icons.delete, color:Colors.red), onPressed:() async { setState(()=> schoolSubjects.remove(sb)); await saveSchoolDataOffline(); })),
          Padding(padding:const EdgeInsets.symmetric(horizontal:16), child:SizedBox(width:double.infinity, child:OutlinedButton.icon(icon:const Icon(Icons.add), label:const Text("ADD NEW SUBJECT"), onPressed:() async {
            final c = TextEditingController(); final ok = await showDialog<bool>(context:context, builder:(ctx)=>AlertDialog(title:const Text("Add New Subject"), content:TextField(controller:c, textCapitalization:TextCapitalization.words, decoration:const InputDecoration(labelText:"e.g Further Maths")), actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false), child:const Text("Cancel")), ElevatedButton(onPressed:()=>Navigator.pop(ctx,true), child:const Text("Save"))]));
            if(ok==true && c.text.trim().isNotEmpty){ final v=c.text.trim(); if(!schoolSubjects.contains(v)){ setState(()=> schoolSubjects.add(v)); await saveSchoolDataOffline(); } }
          }))),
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
              if (!mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("ID Card Style set to ${schoolIdCardStyle.name.toUpperCase()}")));
            },
          ),
          ListTile(leading:const Icon(Icons.badge, color:Colors.teal), title:Text("Valid Till: $idCardValidTill", style:const TextStyle(fontWeight:FontWeight.bold)), subtitle:const Text("Tap to change - Applies to all ID Cards"), trailing:const Icon(Icons.edit, color:Colors.blue), onTap:() async {
            final c = TextEditingController(text:idCardValidTill); final ok = await showDialog<bool>(context:context, builder:(ctx)=>AlertDialog(title:const Text("Set ID Card Valid Till"), content:TextField(controller:c, decoration:const InputDecoration(labelText:"e.g June 2028 / July 2029")), actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false), child:const Text("Cancel")), ElevatedButton(onPressed:()=>Navigator.pop(ctx,true), child:const Text("Save"))]));
            if(ok==true && c.text.isNotEmpty){ setState(()=> idCardValidTill=c.text.trim()); await saveSchoolDataOffline(); }
          }),
          ListTile(
            leading: const Icon(Icons.emergency, color: Colors.red),
            title: Text("Emergency Number: $schoolEmergencyNumber", style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: const Text("This number prints on BACK of every ID Card"),
            trailing: const Icon(Icons.edit, color: Colors.blue),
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
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Emergency updated to $schoolEmergencyNumber - Reprint ID Cards to see it")));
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
                IconButton(icon: const Icon(Icons.edit, color: Colors.blue), onPressed: () => _editTeacher(t)),
                IconButton(
                  icon: const Icon(Icons.delete, color: Colors.red),
                  onPressed: () async {
                    final username = t.username;
                    setState(() => schoolTeachers.remove(t));
                    await saveTeachersOffline();
                    try {
                      await FirebaseFirestore.instance.collection('school_teachers').doc(username).delete().timeout(const Duration(seconds: 3));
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
            SizedBox(width:double.infinity, child:OutlinedButton.icon(icon:const Icon(Icons.admin_panel_settings), label:const Text("ADD NEW ADMIN / PRINCIPAL"), onPressed:()=>_addAdmin())),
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
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: const [
                  Text("About App", style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF0F5B2E))),
                  SizedBox(height: 8),
                  Text("FSTC Jalingo School App v1.0", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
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

    if(ok==true){
      setState((){
        t.name=nameC.text;
        t.password=passC.text;
        t.assignedClasses=classes;
        t.assignedSubjects=subjects;
        t.isClassTeacher=isCT;
      });
      await saveTeachersOffline();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text("Teacher updated successfully")));
    }
  }
  void _changePass() async { final oldC=TextEditingController(); final newC=TextEditingController(); final ok=await showDialog<bool>(context:context, builder:(c)=>AlertDialog(title:const Text("Change My Password"), content:Column(mainAxisSize:MainAxisSize.min, children:[TextField(controller:oldC, decoration:const InputDecoration(labelText:"Old Password")), TextField(controller:newC, decoration:const InputDecoration(labelText:"New Password"))]), actions:[TextButton(onPressed:()=>Navigator.pop(c,false), child:const Text("Cancel")), ElevatedButton(onPressed:()=>Navigator.pop(c,true), child:const Text("Save"))])); if(ok==true){ final done=await changeAdminPassword(oldC.text, newC.text); if (!mounted) return; ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(done?"Password changed":"Failed"))); } }
  void _addAdmin() async { final nameC=TextEditingController(); final userC=TextEditingController(); final passC=TextEditingController(); final ok=await showDialog<bool>(context:context, builder:(c)=>AlertDialog(title:const Text("Add New Admin / Principal"), content:Column(mainAxisSize:MainAxisSize.min, children:[TextField(controller:nameC, decoration:const InputDecoration(labelText:"Full Name - For Principal use: Principal - Name")), TextField(controller:userC, decoration:const InputDecoration(labelText:"Username - For Principal use: PRINCIPAL")), TextField(controller:passC, decoration:const InputDecoration(labelText:"Password"))]), actions:[TextButton(onPressed:()=>Navigator.pop(c,false), child:const Text("Cancel")), ElevatedButton(onPressed:()=>Navigator.pop(c,true), child:const Text("Save"))])); if(ok==true){ await saveNewAdminToFirebase(userC.text, passC.text, nameC.text); if (!mounted) return; ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text("Admin / Principal added - Saves immediately"))); } }
}
