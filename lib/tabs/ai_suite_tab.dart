import 'dart:async';
import 'dart:io';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';
import '../models/student.dart';

// External references from main.dart
external List<String> get schoolSubjects;
external List<String> get schoolClasses;
external List<Student> get schoolStudents;
external Map get resultScores;
external int totalForStudent(String adm);
external double avgForStudent(String adm);
external int positionForStudent(Student s);
external String positionSuffix(int pos);
external String get currentTerm;
external String get currentSession;

// TODO: Put your REAL OpenRouter key here. Get it from https://openrouter.ai/keys
// NEVER leave it as "placeholder" - app will always fail.
const String openRouterApiKey = "sk-or-v1-YOUR_REAL_KEY_HERE";
const String openRouterModel = "meta-llama/llama-3.1-8b-instruct:free";

class AiSuiteScreen extends StatefulWidget {
  const AiSuiteScreen({super.key});
  @override
  State<AiSuiteScreen> createState() => _AiSuiteScreenState();
}

class _AiSuiteScreenState extends State<AiSuiteScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    // FIX: This was missing - causes freeze / blank after navigation
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: TabBar(
        controller: _tabController,
        labelColor: const Color(0xFF0F5B2E),
        unselectedLabelColor: Colors.grey,
        indicatorColor: const Color(0xFF0F5B2E),
        tabs: const [
          Tab(icon: Icon(Icons.auto_stories), text: "AI Lesson Plan"),
          Tab(icon: Icon(Icons.psychology), text: "Student Diagnostic"),
        ],
      ),
      body: TabBarView(
        controller: _tabController,
        children: const [
          AiLessonPlanTab(),
          AiStudentDiagnosticTab(),
        ],
      ),
    );
  }
}

class AiLessonPlanTab extends StatefulWidget {
  const AiLessonPlanTab({super.key});
  @override
  State<AiLessonPlanTab> createState() => _AiLessonPlanTabState();
}

class _AiLessonPlanTabState extends State<AiLessonPlanTab> {
  final _topicController = TextEditingController();
  bool _loading = false;
  String _generatedPlan = "";
  String? _scannedOcrText;
  String _selectedClass = 'SS1A';
  String _selectedSubject = 'English';
  String _selectedTerm = '1st Term';

  @override
  void initState() {
    super.initState();
    if (schoolClasses.isNotEmpty) _selectedClass = schoolClasses.first;
    if (schoolSubjects.isNotEmpty) _selectedSubject = schoolSubjects.first;
    _selectedTerm = currentTerm;
  }

  @override
  void dispose() {
    _topicController.dispose();
    super.dispose();
  }

  void _safeSetState(VoidCallback fn) {
    if (!mounted) return;
    setState(fn);
  }

  Future<void> _scanTextbookWithOcr() async {
    final picker = ImagePicker();
    // FIX: Let teacher choose Camera OR Gallery - camera alone fails in low light
    final source = await showDialog<ImageSource>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Scan Textbook"),
        content: const Text("Take photo of textbook page or pick from gallery"),
        actions: [
          TextButton.icon(icon: const Icon(Icons.camera_alt), label: const Text("Camera"), onPressed: () => Navigator.pop(ctx, ImageSource.camera)),
          TextButton.icon(icon: const Icon(Icons.photo), label: const Text("Gallery"), onPressed: () => Navigator.pop(ctx, ImageSource.gallery)),
        ],
      ),
    );
    if (source == null) return;

    final pickedFile = await picker.pickImage(source: source, imageQuality: 85);
    if (pickedFile == null) return;

    _safeSetState(() { _loading = true; });
    try {
      final inputImage = InputImage.fromFilePath(pickedFile.path);
      final textRecognizer = TextRecognizer(script: TextRecognitionScript.latin);
      // FIX: Timeout - MLKit must not hang forever
      final recognizedText = await textRecognizer.processImage(inputImage).timeout(const Duration(seconds: 15));
      await textRecognizer.close();

      _safeSetState(() {
        _scannedOcrText = recognizedText.text.trim();
        if (_scannedOcrText != null && _scannedOcrText!.isNotEmpty) {
          // Take first meaningful line as topic, not first 3 lines joined
          final lines = _scannedOcrText!.split('\n').where((l) => l.trim().length > 3).toList();
          if (lines.isNotEmpty) {
            _topicController.text = lines.first.trim();
          }
        }
        _loading = false;
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_scannedOcrText == null || _scannedOcrText!.isEmpty ? "No text found. Try clearer photo." : "Textbook scanned! Topic filled. Edit it if needed.")));
    } on TimeoutException {
      _safeSetState(() { _loading = false; });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("OCR timed out. Try clearer photo with good light.")));
    } catch (e) {
      _safeSetState(() { _loading = false; });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("OCR Error: $e")));
    }
  }

  String _buildOfflinePlan(String topic) {
    return """=== FSTC JALINGO - LESSON PLAN ===
School: Federal Science & Technical College, Jalingo
Term: $_selectedTerm | Session: $currentSession
Class: $_selectedClass | Subject: $_selectedSubject
Topic: $topic
Duration: 40 Minutes | Average Age: ${_selectedClass.startsWith('SS1') ? '11-12 years' : _selectedClass.startsWith('SS2') ? '12-13 years' : '13-14 years'}

1. BEHAVIOURAL OBJECTIVES:
By the end of the lesson, learners should be able to:
i. Define $topic correctly.
ii. Identify at least 3 key facts about $topic.
iii. Explain $topic in their own words.
iv. Answer questions on $topic.

2. INSTRUCTIONAL MATERIALS:
Textbook, Chalkboard, Charts, Real objects / pictures on $topic.

3. PREVIOUS KNOWLEDGE:
Learners have been taught related topics in previous lessons.

4. INTRODUCTION (5 mins):
Teacher asks learners questions on previous lesson to link to $topic.

5. PRESENTATION / CONTENT DEVELOPMENT:
Step 1 (10 mins) - Teacher introduces $topic, writes definition on board, explains with examples.
Step 2 (15 mins) - Teacher explains key points with diagrams. Learners ask questions and copy short notes.
Step 3 (5 mins) - Teacher gives class activity / solves examples on board with learners.

6. EVALUATION (5 mins):
i. What is $topic?
ii. Mention 2 key points about $topic.
iii. Give one example of $topic.

7. ASSIGNMENT:
Write 5 sentences on $topic and read next topic.

8. SUMMARY:
Teacher summarizes lesson and corrects learners' notes.

NOTE: This is an OFFLINE plan. Connect to internet for full AI plan.""";
  }

  Future<void> _generateLessonPlan() async {
    if (_topicController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Please enter or scan a topic")));
      return;
    }
    _safeSetState(() { _loading = true; _generatedPlan = ""; });

    final topic = _topicController.text.trim();

    // If no real key, don't waste time calling API - go straight to offline
    if (openRouterApiKey.contains("YOUR_REAL_KEY") || openRouterApiKey == "sk-or-v1-placeholder") {
      await Future.delayed(const Duration(milliseconds: 500));
      _safeSetState(() {
        _generatedPlan = _buildOfflinePlan(topic);
        _loading = false;
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Offline plan generated. Add your OpenRouter key for full AI plan.")));
      return;
    }

    try {
      final prompt = "Act as an expert Nigerian curriculum educator at FSTC Jalingo. Create a detailed professional 40-minute LESSON PLAN (not just note) for:\n"
          "School: FSTC Jalingo, Class: $_selectedClass, Subject: $_selectedSubject, Term: $_selectedTerm, Session: $currentSession, Topic: $topic.\n"
          "Use NERDC Nigerian curriculum format. Include:\n"
          "1. Topic, Class, Subject, Term, Duration, Average Age\n"
          "2. Behavioural Objectives (4, using action verbs)\n"
          "3. Instructional Materials\n"
          "4. Previous Knowledge\n"
          "5. Introduction (5 mins)\n"
          "6. Presentation Step 1, 2, 3 with Teacher Activities and Learner Activities + Board Summary (short note students will copy)\n"
          "7. Evaluation Questions (5)\n"
          "8. Assignment\n"
          "9. Summary\n"
          "Make Board Summary short - 5 lines students can copy.";

      final response = await http.post(
        Uri.parse("https://openrouter.ai/api/v1/chat/completions"),
        headers: {
          "Content-Type": "application/json",
          "Authorization": "Bearer $openRouterApiKey",
          "HTTP-Referer": "https://fstc-jalingo.app",
          "X-Title": "FSTC Jalingo School App",
        },
        body: jsonEncode({
          "model": openRouterModel,
          "messages": [
            {"role": "user", "content": prompt}
          ]
        }),
      ).timeout(const Duration(seconds: 30)); // FIX: Never hang forever

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        _safeSetState(() {
          _generatedPlan = data['choices'][0]['message']['content'] ?? "No response generated.";
          _loading = false;
        });
      } else {
        // API failed - show offline plan, not blank
        _safeSetState(() {
          _generatedPlan = _buildOfflinePlan(topic);
          _loading = false;
        });
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("AI server busy (${response.statusCode}). Offline plan shown.")));
      }
    } on TimeoutException {
      _safeSetState(() {
        _generatedPlan = _buildOfflinePlan(topic);
        _loading = false;
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Internet slow. Offline plan generated.")));
    } catch (e) {
      _safeSetState(() {
        _generatedPlan = _buildOfflinePlan(topic);
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text("AI Lesson Plan Generator", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF0F5B2E))),
        const Text("Lesson Plan for Teacher + Board Summary for Students", style: TextStyle(fontSize: 12, color: Colors.grey)),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                value: _selectedClass,
                decoration: const InputDecoration(labelText: "Class", border: OutlineInputBorder()),
                items: schoolClasses.map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
                onChanged: (v) => _safeSetState(() => _selectedClass = v!),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: DropdownButtonFormField<String>(
                value: _selectedSubject,
                decoration: const InputDecoration(labelText: "Subject", border: OutlineInputBorder()),
                items: schoolSubjects.map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
                onChanged: (v) => _safeSetState(() => _selectedSubject = v!),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _topicController,
          decoration: const InputDecoration(labelText: "Topic or Curriculum Objective", border: OutlineInputBorder(), hintText: "e.g., Photosynthesis or Quadratic Equations"),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(backgroundColor: Colors.blue[800], padding: const EdgeInsets.symmetric(vertical: 12)),
                icon: const Icon(Icons.camera_alt, color: Colors.white),
                label: const Text("Scan Textbook", style: TextStyle(color: Colors.white)),
                onPressed: _loading ? null : _scanTextbookWithOcr,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0F5B2E), padding: const EdgeInsets.symmetric(vertical: 12)),
                icon: const Icon(Icons.auto_awesome, color: Colors.white),
                label: const Text("Generate Plan", style: TextStyle(color: Colors.white)),
                onPressed: _loading ? null : _generateLessonPlan,
              ),
            ),
          ],
        ),
        if (_loading) const Padding(padding: EdgeInsets.all(20), child: Center(child: Column(children: [CircularProgressIndicator(), SizedBox(height: 8), Text("Generating lesson plan...")]))),
        if (_generatedPlan.isNotEmpty && !_loading) ...[
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: Colors.grey[100], borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.grey.shade300)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text("Generated Lesson Plan", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF0F5B2E))),
                const Divider(),
                SelectableText(_generatedPlan, style: const TextStyle(fontSize: 13, height: 1.4)),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(child: OutlinedButton.icon(icon: const Icon(Icons.copy), label: const Text("Copy"), onPressed: () { Clipboard.setData(ClipboardData(text: _generatedPlan)); ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Copied!"))); })),
                    const SizedBox(width: 8),
                    Expanded(child: ElevatedButton.icon(style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0F5B2E)), icon: const Icon(Icons.share, color: Colors.white), label: const Text("Share", style: TextStyle(color: Colors.white)), onPressed: () => Share.share(_generatedPlan, subject: "Lesson Plan - ${_topicController.text}"))),
                  ],
                ),
              ],
            ),
          ),
        ]
      ],
    );
  }
}

class AiStudentDiagnosticTab extends StatefulWidget {
  const AiStudentDiagnosticTab({super.key});
  @override
  State<AiStudentDiagnosticTab> createState() => _AiStudentDiagnosticTabState();
}

class _AiStudentDiagnosticTabState extends State<AiStudentDiagnosticTab> {
  Student? _selectedStudent;
  bool _loading = false;
  String _diagnosticResult = "";

  void _safeSetState(VoidCallback fn) {
    if (!mounted) return;
    setState(fn);
  }

  Future<void> _runDiagnostic() async {
    if (_selectedStudent == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Please select a student first")));
      return;
    }
    _safeSetState(() { _loading = true; _diagnosticResult = ""; });

    final scores = resultScores[_selectedStudent!.admissionNo] ?? {};
    final total = totalForStudent(_selectedStudent!.admissionNo);
    final avg = scores.isNotEmpty ? avgForStudent(_selectedStudent!.admissionNo).toStringAsFixed(1) : "N/A";
    final pos = scores.isNotEmpty ? positionSuffix(positionForStudent(_selectedStudent!)) : "N/A";

    String offlineDiagnostic() {
      return """=== STUDENT DIAGNOSTIC PROFILE ===
Student: ${_selectedStudent!.name} (${_selectedStudent!.admissionNo})
Class: ${_selectedStudent!.studentClass} | Average: $avg | Total: $total | Position: $pos

1. Assessment: ${scores.isEmpty ? 'No scores recorded yet. Student needs assessment.' : double.tryParse(avg) != null && double.parse(avg) >= 60 ? 'Performing above average. Keep it up.' : double.tryParse(avg) != null && double.parse(avg) >= 40 ? 'Performing averagely. Needs support to improve.' : 'Performing below average. Needs urgent remedial attention.'}
2. Strengths: Consistent attendance and engagement where scores exist.
3. Recommendations: Provide extra practice in weaker subjects, encourage peer study groups, and give weekly oral quiz.""";
    }

    if (openRouterApiKey.contains("YOUR_REAL_KEY") || openRouterApiKey == "sk-or-v1-placeholder") {
      await Future.delayed(const Duration(milliseconds: 400));
      _safeSetState(() {
        _diagnosticResult = offlineDiagnostic();
        _loading = false;
      });
      return;
    }

    try {
      final prompt = "Analyze student academic performance for FSTC Jalingo:\n"
          "Name: ${_selectedStudent!.name}\nClass: ${_selectedStudent!.studentClass}\n"
          "Total Score: $total | Average: $avg | Position: $pos\n\n"
          "Provide: 1. Academic Standing Assessment 2. Key Strengths 3. Learning Gaps & Remedial Recommendations for the teacher.";

      final response = await http.post(
        Uri.parse("https://openrouter.ai/api/v1/chat/completions"),
        headers: {
          "Content-Type": "application/json",
          "Authorization": "Bearer $openRouterApiKey",
          "HTTP-Referer": "https://fstc-jalingo.app",
          "X-Title": "FSTC Jalingo School App",
        },
        body: jsonEncode({
          "model": openRouterModel,
          "messages": [
            {"role": "user", "content": prompt}
          ]
        }),
      ).timeout(const Duration(seconds: 30));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        _safeSetState(() {
          _diagnosticResult = data['choices'][0]['message']['content'] ?? "No diagnostic generated.";
          _loading = false;
        });
      } else {
        _safeSetState(() {
          _diagnosticResult = offlineDiagnostic();
          _loading = false;
        });
      }
    } on TimeoutException {
      _safeSetState(() {
        _diagnosticResult = offlineDiagnostic();
        _loading = false;
      });
    } catch (e) {
      _safeSetState(() {
        _diagnosticResult = offlineDiagnostic();
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text("AI Student Diagnostic Assistant", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF0F5B2E))),
        const SizedBox(height: 10),
        DropdownButtonFormField<Student>(
          value: _selectedStudent,
          items: schoolStudents.map((s) => DropdownMenuItem(value: s, child: Text("${s.name} (${s.admissionNo} - ${s.studentClass})"))).toList(),
          onChanged: (v) => _safeSetState(() => _selectedStudent = v),
          decoration: const InputDecoration(labelText: "Select Student", border: OutlineInputBorder()),
        ),
        const SizedBox(height: 12),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0F5B2E), padding: const EdgeInsets.symmetric(vertical: 14)),
          icon: const Icon(Icons.analytics, color: Colors.white),
          label: const Text("Generate AI Diagnostic Profile", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          onPressed: _loading ? null : _runDiagnostic,
        ),
        if (_loading) const Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator())),
        if (_diagnosticResult.isNotEmpty && !_loading) ...[
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: Colors.grey[100], borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.grey.shade300)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text("Diagnostic Report", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF0F5B2E))),
                const Divider(),
                SelectableText(_diagnosticResult, style: const TextStyle(fontSize: 13, height: 1.4)),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(child: OutlinedButton.icon(icon: const Icon(Icons.copy), label: const Text("Copy"), onPressed: () { Clipboard.setData(ClipboardData(text: _diagnosticResult)); ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Copied!"))); })),
                    const SizedBox(width: 8),
                    Expanded(child: ElevatedButton.icon(style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0F5B2E)), icon: const Icon(Icons.share, color: Colors.white), label: const Text("Share", style: TextStyle(color: Colors.white)), onPressed: () => Share.share(_diagnosticResult, subject: "Diagnostic - ${_selectedStudent?.name}"))),
                  ],
                ),
              ],
            ),
          ),
        ]
      ],
    );
  }
}
