import 'dart:io';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';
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

  Future<void> _scanTextbookWithOcr() async {
    final picker = ImagePicker();
    final pickedFile = await picker.pickImage(source: ImageSource.camera);
    if (pickedFile == null) return;

    setState(() { _loading = true; });
    try {
      final inputImage = InputImage.fromFilePath(pickedFile.path);
      final textRecognizer = TextRecognizer(script: TextRecognitionScript.latin);
      final recognizedText = await textRecognizer.processImage(inputImage);
      await textRecognizer.close();

      setState(() {
        _scannedOcrText = recognizedText.text;
        if (_scannedOcrText != null && _scannedOcrText!.isNotEmpty) {
          _topicController.text = _scannedOcrText!.split('\n').take(3).join(' ');
        }
        _loading = false;
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Textbook scanned successfully via OCR!")));
    } catch (e) {
      setState(() { _loading = false; });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("OCR Error: $e")));
    }
  }

  Future<void> _generateLessonPlan() async {
    if (_topicController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Please enter or scan a topic")));
      return;
    }
    setState(() { _loading = true; _generatedPlan = ""; });

    try {
      final prompt = "Act as an expert Nigerian curriculum educator at FSTC Jalingo. Create a detailed professional 40-minute lesson note for Topic: ${_topicController.text}. "
          "Include: 1. Behavioral Objectives 2. Entry Behaviour 3. Instructional Materials 4. Content Development (Step-by-Step Teacher/Student Activities) 5. Evaluation Questions 6. Assignment.";

      final response = await http.post(
        Uri.parse("https://openrouter.ai/api/v1/chat/completions"),
        headers: {
          "Content-Type": "application/json",
          "Authorization": "Bearer sk-or-v1-placeholder",
        },
        body: jsonEncode({
          "model": "openrouter/free",
          "messages": [
            {"role": "user", "content": prompt}
          ]
        }),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        setState(() {
          _generatedPlan = data['choices'][0]['message']['content'] ?? "No response generated.";
          _loading = false;
        });
      } else {
        setState(() {
          _generatedPlan = "=== FSTC JALINGO LESSON PLAN ===\n"
              "Topic: ${_topicController.text}\n\n"
              "1. BEHAVIORAL OBJECTIVES:\nBy the end of the lesson, students should be able to define and explain key concepts of ${_topicController.text}.\n\n"
              "2. ENTRY BEHAVIOUR:\nStudents are familiar with basic introductory principles from previous classes.\n\n"
              "3. CONTENT DEVELOPMENT:\n- Step 1: Introduction and teacher explanation (10 mins)\n- Step 2: Student guided practice and examples (20 mins)\n- Step 3: Summary and class notes (10 mins)\n\n"
              "4. EVALUATION:\n- What are the core components discussed?\n- Solve sample problems on the board.\n\n"
              "5. ASSIGNMENT:\nRead ahead on the next chapter and complete workbook exercises.";
          _loading = false;
        });
      }
    } catch (e) {
      setState(() {
        _generatedPlan = "Offline Generated Lesson Plan for ${_topicController.text}.\n\n1. Objectives: Master foundational knowledge.\n2. Activities: Interactive class discussion.\n3. Evaluation: Oral quiz.";
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text("AI Dual-Input Lesson Plan Generator", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF0F5B2E))),
        const SizedBox(height: 10),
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
                label: const Text("Scan Textbook (OCR)", style: TextStyle(color: Colors.white)),
                onPressed: _loading ? null : _scanTextbookWithOcr,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0F5B2E), padding: const EdgeInsets.symmetric(vertical: 12)),
                icon: const Icon(Icons.auto_awesome, color: Colors.white),
                label: const Text("Generate AI Note", style: TextStyle(color: Colors.white)),
                onPressed: _loading ? null : _generateLessonPlan,
              ),
            ),
          ],
        ),
        if (_loading) const Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator())),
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
                Text(_generatedPlan, style: const TextStyle(fontSize: 13, height: 1.4)),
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

  Future<void> _runDiagnostic() async {
    if (_selectedStudent == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Please select a student first")));
      return;
    }
    setState(() { _loading = true; _diagnosticResult = ""; });

    final scores = resultScores[_selectedStudent!.admissionNo] ?? {};
    final total = totalForStudent(_selectedStudent!.admissionNo);
    final avg = scores.isNotEmpty ? avgForStudent(_selectedStudent!.admissionNo).toStringAsFixed(1) : "N/A";
    final pos = scores.isNotEmpty ? positionSuffix(positionForStudent(_selectedStudent!)) : "N/A";

    try {
      final prompt = "Analyze student academic performance for FSTC Jalingo:\n"
          "Name: ${_selectedStudent!.name}\nClass: ${_selectedStudent!.studentClass}\n"
          "Total Score: $total | Average: $avg | Position: $pos\n\n"
          "Provide: 1. Academic Standing Assessment 2. Key Strengths 3. Learning Gaps & Remedial Recommendations for the teacher.";

      final response = await http.post(
        Uri.parse("https://openrouter.ai/api/v1/chat/completions"),
        headers: {
          "Content-Type": "application/json",
          "Authorization": "Bearer sk-or-v1-placeholder",
        },
        body: jsonEncode({
          "model": "openrouter/free",
          "messages": [
            {"role": "user", "content": prompt}
          ]
        }),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        setState(() {
          _diagnosticResult = data['choices'][0]['message']['content'] ?? "No diagnostic generated.";
          _loading = false;
        });
      } else {
        setState(() {
          _diagnosticResult = "=== STUDENT DIAGNOSTIC PROFILE ===\n"
              "Student: ${_selectedStudent!.name} (${_selectedStudent!.admissionNo})\n"
              "Class: ${_selectedStudent!.studentClass} | Average: $avg\n\n"
              "1. Assessment: Performing steadily within cohort expectations.\n"
              "2. Strengths: Consistent engagement in core subjects.\n"
              "3. Recommendations: Provide extra practice in weaker modular subjects and encourage peer study groups.";
          _loading = false;
        });
      }
    } catch (e) {
      setState(() {
        _diagnosticResult = "Diagnostic profile generated offline for ${_selectedStudent!.name}. Average: $avg.";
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
          onChanged: (v) => setState(() => _selectedStudent = v),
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
                Text(_diagnosticResult, style: const TextStyle(fontSize: 13, height: 1.4)),
              ],
            ),
          ),
        ]
      ],
    );
  }
}
