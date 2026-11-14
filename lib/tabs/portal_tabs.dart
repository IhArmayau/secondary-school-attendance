import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:url_launcher/url_launcher.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/student.dart';

// ==========================================
// 1. STUDENTS MANAGEMENT TAB
// ==========================================
class StudentsTab extends StatelessWidget {
  final String userRole;
  final String apiKey;
  StudentsTab({super.key, required this.userRole, required this.apiKey});

  final List<Student> _mockStudents = [
    Student(id: '1', admissionNo: 'FSTC/2026/001', name: 'Amina Sani', studentClass: 'SS 2', gender: 'Female', parentPhone: '08031234567'),
    Student(id: '2', admissionNo: 'FSTC/2026/002', name: 'Ibrahim Danladi', studentClass: 'SS 2', gender: 'Male', parentPhone: '08098765432'),
    Student(id: '3', admissionNo: 'FSTC/2026/003', name: 'Chidera Okafor', studentClass: 'SS 1', gender: 'Male', parentPhone: '08055544332'),
  ];

  void _showAiInsightDialog(BuildContext context, Student student) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text("🤖 AI Student Diagnostic: ${student.name}"),
        content: SizedBox(
          width: 500,
          height: 400,
          child: FutureBuilder<String>(
            future: _fetchStudentAiInsight(student, apiKey),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator(color: Color(0xFF0F5B2E)));
              }
              if (snapshot.hasError || !snapshot.hasData) {
                return const Text("Could not generate AI diagnostic report at this time.");
              }
              return SingleChildScrollView(
                child: Text(snapshot.data!, style: const TextStyle(fontSize: 13, height: 1.5)),
              );
            },
          ),
        ),
        actions: [
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0F5B2E)),
            onPressed: () => Navigator.pop(ctx),
            child: const Text("Close", style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Future<String> _fetchStudentAiInsight(Student s, String key) async {
    if (key.isEmpty) return "⚠️ OpenRouter API Key is missing. Configure it in Admin Settings.";

    const url = 'https://openrouter.ai/api/v1/chat/completions';
    final prompt = '''
You are an expert school counselor at FSTC Jalingo. Provide a diagnostic report for:
- Name: ${s.name} (${s.admissionNo})
- Class: ${s.studentClass}
- Gender: ${s.gender}
- Parent Phone: ${s.parentPhone}

Structure into:
1. Academic Standing & Overview
2. Cognitive & Behavioral Strengths
3. Recommendations for Teachers & Parents
''';

    try {
      final response = await http.post(
        Uri.parse(url),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $key',
          'HTTP-Referer': 'https://fstcjalingo.edu.ng',
          'X-Title': 'FSTC Jalingo Portal',
        },
        body: jsonEncode({
          'model': 'openrouter/free',
          'messages': [{'role': 'user', 'content': prompt}]
        }),
      );
      if (response.statusCode == 200) {
        return jsonDecode(response.body)['choices'][0]['message']['content'] ?? 'No data.';
      }
      return 'Failed to fetch AI insight (HTTP ${response.statusCode}).';
    } catch (e) {
      return 'Error: $e';
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: _mockStudents.length,
      itemBuilder: (context, index) {
        final s = _mockStudents[index];
        return Card(
          margin: const EdgeInsets.symmetric(vertical: 6),
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: const Color(0xFF0F5B2E),
              child: Text(s.name[0], style: const TextStyle(color: Colors.white)),
            ),
            title: Text(s.name, style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text('${s.admissionNo} • Class: ${s.studentClass}\nParent: ${s.parentPhone}'),
            isThreeLine: true,
            trailing: IconButton(
              icon: const Icon(Icons.psychology, color: Color(0xFF0F5B2E)),
              tooltip: "AI Student Diagnostic",
              onPressed: () => _showAiInsightDialog(context, s),
            ),
          ),
        );
      },
    );
  }
}

// ==========================================
// 2. ATTENDANCE & QR SCANNER TAB
// ==========================================
class AttendanceTab extends StatefulWidget {
  const AttendanceTab({super.key});

  @override
  State<AttendanceTab> createState() => _AttendanceTabState();
}

class _AttendanceTabState extends State<AttendanceTab> {
  final Map<String, bool> _attendanceMap = {
    'Amina Sani (FSTC/2026/001)': true,
    'Ibrahim Danladi (FSTC/2026/002)': false,
    'Chidera Okafor (FSTC/2026/003)': true,
  };

  void _openScanner(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => Scaffold(
          appBar: AppBar(title: const Text("Scan Student QR ID"), backgroundColor: const Color(0xFF0F5B2E)),
          body: MobileScanner(
            onDetect: (capture) {
              for (final barcode in capture.barcodes) {
                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Attendance Marked for ID: ${barcode.rawValue ?? "Unknown"}'), backgroundColor: Colors.green),
                );
                break;
              }
            },
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12.0),
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0F5B2E), minimumSize: const Size.fromHeight(45)),
            icon: const Icon(Icons.qr_code_scanner, color: Colors.white),
            label: const Text("Scan Student QR for Attendance", style: TextStyle(color: Colors.white)),
            onPressed: () => _openScanner(context),
          ),
        ),
        Expanded(
          child: ListView(
            children: _attendanceMap.keys.map((studentKey) {
              bool isPresent = _attendanceMap[studentKey]!;
              return CheckboxListTile(
                title: Text(studentKey),
                subtitle: Text(isPresent ? "Status: Present" : "Status: Absent"),
                value: isPresent,
                activeColor: const Color(0xFF0F5B2E),
                onChanged: (val) => setState(() => _attendanceMap[studentKey] = val ?? false),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }
}

// ==========================================
// 3. RESULTS & PDF REPORT SHEET TAB
// ==========================================
class ResultsReportTab extends StatelessWidget {
  const ResultsReportTab({super.key});

  Future<void> _generateAndPrintReport(BuildContext context) async {
    final pdf = pw.Document();
    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        build: (pw.Context context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Center(
                child: pw.Column(
                  children: [
                    pw.Text('FEDERAL SCIENCE AND TECHNICAL COLLEGE, JALINGO', style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
                    pw.Text('TARABA STATE - NIGERIA', style: pw.TextStyle(fontSize: 10)),
                    pw.SizedBox(height: 4),
                    pw.Text('OFFICIAL TERMINAL ACADEMIC REPORT SHEET', style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
                  ],
                ),
              ),
              pw.SizedBox(height: 20),
              pw.Text('Student Name: Amina Sani'),
              pw.Text('Admission No: FSTC/2026/001'),
              pw.Text('Class: SS 2 Science'),
              pw.SizedBox(height: 15),
              pw.Table.fromTextArray(
                headers: ['Subject', 'CA (40)', 'Exam (60)', 'Total (100)', 'Grade'],
                data: [
                  ['Mathematics', '35', '52', '87', 'A'],
                  ['English Language', '30', '48', '78', 'A'],
                  ['Data Processing', '38', '55', '93', 'A'],
                ],
              ),
            ],
          );
        },
      ),
    );
    await Printing.layoutPdf(
      onLayout: (PdfPageFormat format) async => pdf.save(),
    );
  }

  void _sendWhatsApp(BuildContext context) async {
    final url = Uri.parse("https://wa.me/2348031234567?text=Hello%20Parent,%20Amina%20Sani%20scored%20an%20average%20of%2085%%20(A)%20this%20term.");
    if (await canLaunchUrl(url)) {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    } else {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not launch WhatsApp')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Academic Term Results & Report Generation', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 10),
          const Text('Preview student scores, print official PDF report cards, and dispatch instant updates to parents via WhatsApp.'),
          const Spacer(),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0F5B2E), padding: const EdgeInsets.all(14)),
            icon: const Icon(Icons.picture_as_pdf, color: Colors.white),
            label: const Text('Preview & Print PDF Report Sheet', style: TextStyle(color: Colors.white)),
            onPressed: () => _generateAndPrintReport(context),
          ),
          const SizedBox(height: 12),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.green, padding: const EdgeInsets.all(14)),
            icon: const Icon(Icons.chat, color: Colors.white),
            label: const Text('Send Report to Parent via WhatsApp', style: TextStyle(color: Colors.white)),
            onPressed: () => _sendWhatsApp(context),
          ),
          const Spacer(),
        ],
      ),
    );
  }
}
