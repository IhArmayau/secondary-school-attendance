import 'dart:async';
import 'dart:io';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../models/student.dart';
import '../main.dart';

// ================= CLEAN AI TEXT - REMOVE ** AND # =================
String cleanAiText(String text) {
  return text
      .replaceAll("**", "")
      .replaceAll("___", "")
      .replaceAll("### ", "")
      .replaceAll("## ", "")
      .replaceAll("# ", "")
      .replaceAll("`", "")
      .trim();
}

// ================= NEW: TOPIC-SUBJECT VALIDATION =================
// Returns null if OK, or returns the correct subject name if mismatch.
String? validateTopicSubject(String topic, String selectedSubject) {
  final t = topic.toLowerCase().trim();
  final s = selectedSubject.toLowerCase().trim();

  // Map: keyword in topic -> correct subject
  final Map<String, String> topicToSubject = {
    // Mathematics
    'quadratic': 'Mathematics',
    'algebra': 'Mathematics',
    'trigonometry': 'Mathematics',
    'simultaneous equation': 'Mathematics',
    'linear equation': 'Mathematics',
    'geometry': 'Mathematics',
    'indices': 'Mathematics',
    'logarithm': 'Mathematics',
    'probability': 'Mathematics',
    'statistics': 'Mathematics',
    'bearing': 'Mathematics',
    'circle theorem': 'Mathematics',
    'surd': 'Mathematics',
    'sequence': 'Mathematics',
    'set theory': 'Mathematics',
    // English
    'noun': 'English',
    'verb': 'English',
    'adjective': 'English',
    'adverb': 'English',
    'pronoun': 'English',
    'preposition': 'English',
    'conjunction': 'English',
    'comprehension': 'English',
    'summary writing': 'English',
    'essay writing': 'English',
    'letter writing': 'English',
    'oral english': 'English',
    'vowel sound': 'English',
    'consonant': 'English',
    'parts of speech': 'English',
    'tenses': 'English',
    'clause': 'English',
    'phrase': 'English',
    // Biology
    'photosynthesis': 'Biology',
    'cell': 'Biology',
    'ecosystem': 'Biology',
    'reproduction': 'Biology',
    'digestive system': 'Biology',
    // Chemistry
    'chemical': 'Chemistry',
    'atom': 'Chemistry',
    'periodic table': 'Chemistry',
    'acid': 'Chemistry',
    'oxidation': 'Chemistry',
    // Physics
    'motion': 'Physics',
    'force': 'Physics',
    'electricity': 'Physics',
    'light': 'Physics',
    'wave': 'Physics',
    'energy': 'Physics',
    // Further Maths
    'differentiation': 'Further Mathematics',
    'integration': 'Further Mathematics',
    // Economics
    'demand': 'Economics',
    'supply': 'Economics',
    'inflation': 'Economics',
    // Government
    'democracy': 'Government',
    'constitution': 'Government',
    'federalism': 'Government',
    // CRS / IRS
    'jesus': 'Christian Religious Studies',
    'bible': 'Christian Religious Studies',
    // Geography
    'climate': 'Geography',
    'map': 'Geography',
    'erosion': 'Geography',
    // Computer
    'computer': 'Computer Science',
    'database': 'Computer Science',
    'programming': 'Computer Science',
  };

  for (final entry in topicToSubject.entries) {
    if (t.contains(entry.key)) {
      final correctSubject = entry.value.toLowerCase();
      // Allow close matches: e.g. Further Mathematics contains Mathematics, etc.
      // We check exact subject name or if selected subject contains correct subject
      if (s == correctSubject) return null;
      // Special case: Mathematics topics should not be allowed in English, etc.
      // If topic keyword matches but selected subject is different, it's a mismatch
      if (!s.contains(correctSubject) && !correctSubject.contains(s)) {
        return entry.value;
      }
      // If subject is "Mathematics" and correct is "Further Mathematics", allow it - return null
      if (s == 'mathematics' && correctSubject == 'further mathematics') return null;
      return null;
    }
  }
  return null;
}

String mismatchMessage(String topic, String selectedSubject, String correctSubject) {
  return """MISMATCH DETECTED - PLEASE CORRECT

You selected:
Subject: $selectedSubject
Topic: $topic

This topic is NOT a $selectedSubject topic.

$topic belongs to $correctSubject.

Please do ONE of these:
1. Change Subject to $correctSubject and generate again, OR
2. Change Topic to a $selectedSubject topic.

No note was generated because the Topic and Subject do not match.""";
}

// ================= PROFESSIONAL AI BADGE =================
Widget aiActivatedBadge() {
  return Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(color: const Color(0xFFE8F5E9), borderRadius: BorderRadius.circular(8), border: Border.all(color: Colors.green.shade200)),
    child: const Row(children: [
      Icon(Icons.check_circle, color: Colors.green, size: 18),
      SizedBox(width: 8),
      Expanded(child: Text("AI ACTIVATED  •  Ready to Generate", style: TextStyle(color: Color(0xFF1B5E20), fontWeight: FontWeight.bold, fontSize: 13))),
      Icon(Icons.verified, color: Colors.green, size: 18),
    ]),
  );
}

// ================= SLIDES HELPER =================
List<String> splitIntoSlides(String text) {
  final rawLines = text.split('\n');
  List<String> slides = [];
  String current = "";
  for (var line in rawLines) {
    final t = line.trim();
    bool isHeading = RegExp(r'^(\d+\.|[A-Z][A-Z ]+:|===|#|Step \d)').hasMatch(t) && t.length < 80;
    if (isHeading && current.trim().isNotEmpty && current.length > 150) {
      slides.add(current.trim());
      current = line + "\n";
    } else {
      current += line + "\n";
    }
    if (current.length > 450) {
      slides.add(current.trim());
      current = "";
    }
  }
  if (current.trim().isNotEmpty) slides.add(current.trim());
  if (slides.isEmpty) slides.add(text);
  return slides;
}

Widget _schoolLogoSmall({double size = 36}) {
  return ClipOval(
    child: Image.asset(appLogo, width: size, height: size, fit: BoxFit.cover,
      errorBuilder: (c, e, s) => Container(width: size, height: size, decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white), child: const Center(child: Text("FSTC", style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Color(0xFF0F5B2E)))))),
  );
}

// ================= NEW: REAL SLIDES PDF - LANDSCAPE, 1 SLIDE = 1 PAGE =================
Future<pw.MemoryImage?> _loadLogoForSlidesPdf() async {
  try {
    final data = await rootBundle.load(appLogo);
    return pw.MemoryImage(data.buffer.asUint8List());
  } catch (e) { return null; }
}

String _slideTitle(String slideText, int index) {
  final lines = slideText.split('\n').where((l) => l.trim().isNotEmpty).toList();
  if (lines.isEmpty) return "Slide ${index + 1}";
  String first = lines.first.trim();
  if (first.length > 70) first = first.substring(0, 70);
  return first;
}

String _slideBody(String slideText) {
  final lines = slideText.split('\n').where((l) => l.trim().isNotEmpty).toList();
  if (lines.length <= 1) return slideText;
  return lines.sublist(1).join('\n');
}

Future<File> makeSlidesPdfFile(String title, List<String> slides) async {
  final logo = await _loadLogoForSlidesPdf();
  final pdf = pw.Document();
  final cleanTitle = cleanAiText(title).replaceAll(RegExp(r'[^A-Za-z0-9 ]'), '').trim();
  for (int i = 0; i < slides.length; i++) {
    final slideText = cleanAiText(slides[i]);
    final sTitle = _slideTitle(slideText, i);
    final sBody = _slideBody(slideText);
    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4.landscape,
        margin: const pw.EdgeInsets.all(28),
        build: (ctx) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              // Header
              pw.Row(
                children: [
                  if (logo != null)
                    pw.Container(width: 42, height: 42, decoration: pw.BoxDecoration(shape: pw.BoxShape.circle, border: pw.Border.all(color: PdfColors.green900, width: 1)), child: pw.ClipOval(child: pw.Image(logo, width: 42, height: 42, fit: pw.BoxFit.cover)))
                  else
                    pw.Container(width: 42, height: 42, decoration: pw.BoxDecoration(shape: pw.BoxShape.circle, border: pw.Border.all(color: PdfColors.green900)), child: pw.Center(child: pw.Text("FSTC", style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: PdfColors.green900)))),
                  pw.SizedBox(width: 10),
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text("FEDERAL SCIENCE AND TECHNICAL COLLEGE, JALINGO", style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold, color: PdfColors.green900)),
                        pw.Text(cleanAiText(title), style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
                      ],
                    ),
                  ),
                  pw.Container(padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 6), decoration: pw.BoxDecoration(color: PdfColors.green900, borderRadius: pw.BorderRadius.circular(12)), child: pw.Text("SLIDE ${i + 1} / ${slides.length}", style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: PdfColors.white))),
                ],
              ),
              pw.Divider(thickness: 2, color: PdfColors.green900),
              pw.SizedBox(height: 14),
              // Slide Title - BIG
              pw.Text(sTitle, style: pw.TextStyle(fontSize: 28, fontWeight: pw.FontWeight.bold, color: PdfColors.green900)),
              pw.SizedBox(height: 12),
              // Slide Body - BIG, readable in class
              pw.Expanded(child: pw.Text(sBody, style: const pw.TextStyle(fontSize: 18, height: 1.5))),
              pw.Divider(color: PdfColors.grey300),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text("FSTC JALINGO  •  Excellence in Science & Technology", style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700, fontWeight: pw.FontWeight.bold)),
                  pw.Text("Slide ${i + 1} of ${slides.length}", style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
  final bytes = await pdf.save();
  final dir = await getTemporaryDirectory();
  final safeName = cleanTitle.isEmpty ? "Slides" : cleanTitle.replaceAll(' ', '_');
  final f = File('${dir.path}/SLIDES_${safeName}_${DateTime.now().millisecondsSinceEpoch}.pdf');
  await f.writeAsBytes(bytes);
  return f;
}

Future<void> shareSlidesAsPdf(BuildContext context, String title, String fullText) async {
  try {
    final slides = splitIntoSlides(cleanAiText(fullText));
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Creating Slides PDF... Please wait")));
    final file = await makeSlidesPdfFile(title, slides);
    await Share.shareXFiles([XFile(file.path)], text: "FSTC JALINGO - SLIDES\n$title\nTotal Slides: ${slides.length}", subject: "Slides - $title");
  } catch (e) {
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Could not create Slides PDF: $e")));
  }
}

Future<void> printSlidesAsPdf(String title, String fullText) async {
  final slides = splitIntoSlides(cleanAiText(fullText));
  final file = await makeSlidesPdfFile(title, slides);
  final bytes = await file.readAsBytes();
  await Printing.layoutPdf(onLayout: (format) async => bytes, name: "SLIDES - $title", format: PdfPageFormat.a4.landscape);
}

void showSlidesViewer(BuildContext context, String title, String fullText) {
  final slides = splitIntoSlides(cleanAiText(fullText));
  final pageController = PageController();
  int currentPage = 0;
  showDialog(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => StatefulBuilder(
      builder: (context, setDialogState) {
        return AlertDialog(
          insetPadding: const EdgeInsets.all(10),
          contentPadding: EdgeInsets.zero,
          content: SizedBox(
            width: double.maxFinite,
            height: MediaQuery.of(context).size.height * 0.78,
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: const BoxDecoration(color: Color(0xFF0F5B2E), borderRadius: BorderRadius.vertical(top: Radius.circular(4))),
                  child: Row(children: [
                    _schoolLogoSmall(size: 42),
                    const SizedBox(width: 10),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text("FEDERAL SCIENCE AND TECHNICAL COLLEGE", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                      const Text("JALINGO", style: TextStyle(color: Color(0xFFFFC107), fontWeight: FontWeight.bold, fontSize: 12, letterSpacing: 2)),
                      Text(title, style: const TextStyle(color: Colors.white70, fontSize: 10), maxLines: 1, overflow: TextOverflow.ellipsis),
                    ])),
                    IconButton(icon: const Icon(Icons.close, color: Colors.white), onPressed: () => Navigator.pop(ctx)),
                  ]),
                ),
                Container(padding: const EdgeInsets.symmetric(vertical: 8), color: Colors.grey[100], child: Text("Slide ${currentPage + 1} of ${slides.length} - Swipe left / right", style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold))),
                Expanded(
                  child: PageView.builder(
                    controller: pageController,
                    itemCount: slides.length,
                    onPageChanged: (i) => setDialogState(() => currentPage = i),
                    itemBuilder: (c, i) {
                      return Container(
                        margin: const EdgeInsets.all(16),
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFF0F5B2E), width: 2)),
                        child: SingleChildScrollView(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(children: [
                                _schoolLogoSmall(size: 34),
                                const SizedBox(width: 8),
                                const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text("FSTC JALINGO", style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF0F5B2E))),
                                  Text("Federal Science & Technical College", style: TextStyle(fontSize: 9, color: Colors.grey)),
                                ])),
                                Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3), decoration: BoxDecoration(color: const Color(0xFF0F5B2E), borderRadius: BorderRadius.circular(10)), child: Text("SLIDE ${i + 1}", style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold))),
                              ]),
                              const Divider(color: Color(0xFF0F5B2E), thickness: 1.5),
                              const SizedBox(height: 8),
                              SelectableText(slides[i], style: const TextStyle(fontSize: 19, height: 1.5, fontWeight: FontWeight.w500)),
                              const SizedBox(height: 20),
                              const Divider(),
                              Row(children: [
                                _schoolLogoSmall(size: 20),
                                const SizedBox(width: 6),
                                const Text("FSTC JALINGO  •  Excellence in Science & Technology", style: TextStyle(fontSize: 9, color: Colors.grey, fontWeight: FontWeight.bold)),
                              ]),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(10),
                  child: Row(children: [
                    Expanded(child: OutlinedButton.icon(icon: const Icon(Icons.arrow_back), label: const Text("Prev"), onPressed: currentPage == 0 ? null : () { pageController.previousPage(duration: const Duration(milliseconds: 300), curve: Curves.easeInOut); })),
                    const SizedBox(width: 8),
                    Expanded(child: OutlinedButton.icon(icon: const Icon(Icons.arrow_forward), label: const Text("Next"), onPressed: currentPage == slides.length - 1 ? null : () { pageController.nextPage(duration: const Duration(milliseconds: 300), curve: Curves.easeInOut); })),
                  ]),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
                  child: Column(
                    children: [
                      Row(children: [
                        Expanded(child: OutlinedButton.icon(icon: const Icon(Icons.copy), label: const Text("Copy All"), onPressed: () { Clipboard.setData(ClipboardData(text: fullText)); ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Copied!"))); })),
                        const SizedBox(width: 8),
                        Expanded(child: OutlinedButton.icon(icon: const Icon(Icons.print), label: const Text("Print Slides"), onPressed: () async { await printSlidesAsPdf(title, fullText); })),
                      ]),
                      const SizedBox(height: 8),
                      // FIXED: Now shares REAL Slide PDF, not text note
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF25D366), padding: const EdgeInsets.symmetric(vertical: 13)),
                          icon: const Icon(Icons.picture_as_pdf, color: Colors.white),
                          label: const Text("SHARE SLIDES AS PDF TO WHATSAPP", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                          onPressed: () async { await shareSlidesAsPdf(context, title, fullText); },
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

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
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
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
        isScrollable: true,
        tabs: const [
          Tab(icon: Icon(Icons.auto_stories), text: "Lesson Plan"),
          Tab(icon: Icon(Icons.note_alt), text: "Lesson Note"),
          Tab(icon: Icon(Icons.psychology), text: "Student Diagnostic"),
        ],
      ),
      body: TabBarView(
        controller: _tabController,
        children: const [
          AiLessonPlanTab(),
          AiLessonNoteTab(),
          AiStudentDiagnosticTab(),
        ],
      ),
    );
  }
}

// ================= LESSON PLAN TAB =================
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
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Scan Textbook"),
        content: const Text("How many pages do you want to scan?"),
        actions: [
          TextButton.icon(icon: const Icon(Icons.camera_alt), label: const Text("Camera - 1 Page"), onPressed: () => Navigator.pop(ctx, "camera")),
          TextButton.icon(icon: const Icon(Icons.photo), label: const Text("Gallery - 1 Page"), onPressed: () => Navigator.pop(ctx, "gallery1")),
          TextButton.icon(icon: const Icon(Icons.collections), label: const Text("Gallery - Many Pages"), onPressed: () => Navigator.pop(ctx, "galleryMany")),
        ],
      ),
    );
    if (choice == null) return;
    List<XFile> files = [];
    try {
      if (choice == "camera") {
        final f = await picker.pickImage(source: ImageSource.camera, imageQuality: 85);
        if (f != null) files = [f];
      } else if (choice == "gallery1") {
        final f = await picker.pickImage(source: ImageSource.gallery, imageQuality: 85);
        if (f != null) files = [f];
      } else {
        files = await picker.pickMultiImage(imageQuality: 85);
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Pick error: $e")));
      return;
    }
    if (files.isEmpty) return;
    _safeSetState(() { _loading = true; });
    try {
      final textRecognizer = TextRecognizer(script: TextRecognitionScript.latin);
      final buf = StringBuffer();
      for (int i = 0; i < files.length; i++) {
        final inputImage = InputImage.fromFilePath(files[i].path);
        final recognized = await textRecognizer.processImage(inputImage).timeout(const Duration(seconds: 15));
        final t = recognized.text.trim();
        if (t.isNotEmpty) {
          buf.writeln("\n--- PAGE ${i + 1} ---");
          buf.writeln(t);
        }
      }
      await textRecognizer.close();
      final allText = buf.toString().trim();
      _safeSetState(() {
        _scannedOcrText = allText;
        if (allText.isNotEmpty) {
          final lines = allText.split('\n').where((l) => l.trim().length > 3 && !l.contains("--- PAGE")).toList();
          if (lines.isNotEmpty) _topicController.text = lines.first.trim();
        }
        _loading = false;
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(allText.isEmpty ? "No text found. Try clearer photo." : "Scanned ${files.length} page(s)! Topic filled. Edit if needed.")));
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
    return """FSTC JALINGO - LESSON PLAN
School: Federal Science & Technical College, Jalingo
Term: $_selectedTerm | Session: $currentSession
Class: $_selectedClass | Subject: $_selectedSubject
Topic: $topic
Duration: 40 Minutes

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
Teacher summarizes lesson and corrects learners' notes.""";
  }

  Future<void> _generateLessonPlan() async {
    if (_topicController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Please enter or scan a topic")));
      return;
    }
    // NEW: Validate Topic vs Subject BEFORE generating
    final topic = _topicController.text.trim();
    final correctSubj = validateTopicSubject(topic, _selectedSubject);
    if (correctSubj != null) {
      _safeSetState(() { _loading = false; _generatedPlan = mismatchMessage(topic, _selectedSubject, correctSubj); });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Mismatch: $topic is NOT $_selectedSubject, it is $correctSubj")));
      return;
    }
    _safeSetState(() { _loading = true; _generatedPlan = ""; });
    if (openRouterApiKey.isEmpty || openRouterApiKey.contains("YOUR_REAL_KEY")) {
      await Future.delayed(const Duration(milliseconds: 500));
      _safeSetState(() { _generatedPlan = cleanAiText(_buildOfflinePlan(topic)); _loading = false; });
      return;
    }
    try {
      final scannedPart = (_scannedOcrText != null && _scannedOcrText!.isNotEmpty) ? "\nTextbook Content Scanned (use this as source, do not copy word for word):\n$_scannedOcrText\n" : "";
      final prompt = "Act as an expert Nigerian curriculum educator at FSTC Jalingo. Create a detailed professional 40-minute LESSON PLAN (not just note) for:\n"
          "School: FSTC Jalingo, Class: $_selectedClass, Subject: $_selectedSubject, Term: $_selectedTerm, Session: $currentSession, Topic: $topic.\n"
          "$scannedPart"
          "CRITICAL VALIDATION - DO THIS FIRST: Check if Topic '$topic' really belongs to Subject '$_selectedSubject' under NERDC Nigerian curriculum. If it does NOT belong, do NOT generate a lesson plan. Instead return ONLY this: 'MISMATCH: $topic is NOT a $_selectedSubject topic. It belongs to [Correct Subject]. Please change Subject to [Correct Subject] or change Topic.' Do NOT continue.\n"
          "IMPORTANT FORMATTING: Do NOT use ** or # or markdown symbols. Use plain text only with clear headings. No asterisks.\n"
          "Use NERDC Nigerian curriculum format. Average Age: SS1 is 16 years, SS2 is 17 years, SS3 is 18 years, JSS1 is 12 years, JSS2 is 13 years, JSS3 is 14 years. Use correct age for this class.\n"
          "Include:\n"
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
        headers: { "Content-Type": "application/json", "Authorization": "Bearer $openRouterApiKey", "HTTP-Referer": "https://fstc-jalingo.app", "X-Title": "FSTC Jalingo School App", },
        body: jsonEncode({ "model": "openai/gpt-4o-mini", "messages": [ {"role": "user", "content": prompt} ] }),
      ).timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        _safeSetState(() { _generatedPlan = cleanAiText(data['choices'][0]['message']['content'] ?? "No response generated."); _loading = false; });
      } else {
        _safeSetState(() { _generatedPlan = cleanAiText(_buildOfflinePlan(topic)); _loading = false; });
      }
    } on TimeoutException {
      _safeSetState(() { _generatedPlan = cleanAiText(_buildOfflinePlan(topic)); _loading = false; });
    } catch (e) {
      _safeSetState(() { _generatedPlan = cleanAiText(_buildOfflinePlan(topic)); _loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text("AI Lesson Plan Generator", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF0F5B2E))),
        const Text("For Teacher + Inspection - Objectives, Activities, Evaluation", style: TextStyle(fontSize: 12, color: Colors.grey)),
        const SizedBox(height: 8),
        aiActivatedBadge(),
        const SizedBox(height: 12),
        Row(children: [ Expanded(child: DropdownButtonFormField<String>(value: _selectedClass, decoration: const InputDecoration(labelText: "Class", border: OutlineInputBorder()), items: schoolClasses.map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(), onChanged: (v) => _safeSetState(() => _selectedClass = v!))), const SizedBox(width: 8), Expanded(child: DropdownButtonFormField<String>(value: _selectedSubject, decoration: const InputDecoration(labelText: "Subject", border: OutlineInputBorder()), items: schoolSubjects.map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(), onChanged: (v) => _safeSetState(() => _selectedSubject = v!))), ]),
        const SizedBox(height: 12),
        TextField(controller: _topicController, decoration: const InputDecoration(labelText: "Topic or Curriculum Objective", border: OutlineInputBorder(), hintText: "e.g., Photosynthesis or Quadratic Equations")),
        const SizedBox(height: 12),
        Row(children: [ Expanded(child: ElevatedButton.icon(style: ElevatedButton.styleFrom(backgroundColor: Colors.blue[800], padding: const EdgeInsets.symmetric(vertical: 12)), icon: const Icon(Icons.camera_alt, color: Colors.white), label: const Text("Scan Textbook", style: TextStyle(color: Colors.white)), onPressed: _loading ? null : _scanTextbookWithOcr)), const SizedBox(width: 8), Expanded(child: ElevatedButton.icon(style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0F5B2E), padding: const EdgeInsets.symmetric(vertical: 12)), icon: const Icon(Icons.auto_awesome, color: Colors.white), label: const Text("Generate Plan", style: TextStyle(color: Colors.white)), onPressed: _loading ? null : _generateLessonPlan)), ]),
        if (_loading) const Padding(padding: EdgeInsets.all(20), child: Center(child: Column(children: [CircularProgressIndicator(), SizedBox(height: 8), Text("Generating lesson plan...")]))),
        if (_generatedPlan.isNotEmpty && !_loading) ...[
          const SizedBox(height: 16),
          Container(padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: Colors.grey[100], borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.grey.shade300)), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [ const Text("Generated Lesson Plan", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF0F5B2E))), const Divider(), SelectableText(cleanAiText(_generatedPlan), style: const TextStyle(fontSize: 13, height: 1.4)), const SizedBox(height: 12),
            SizedBox(width: double.infinity, child: ElevatedButton.icon(style: ElevatedButton.styleFrom(backgroundColor: Colors.purple[700], padding: const EdgeInsets.symmetric(vertical: 13)), icon: const Icon(Icons.slideshow, color: Colors.white), label: const Text("VIEW AS SLIDES / PRINT SLIDES", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)), onPressed: () => showSlidesViewer(context, "LESSON PLAN - ${_topicController.text} | $_selectedClass | $_selectedSubject", _generatedPlan))),
            const SizedBox(height: 8),
            Row(children: [ Expanded(child: OutlinedButton.icon(icon: const Icon(Icons.copy), label: const Text("Copy"), onPressed: () { Clipboard.setData(ClipboardData(text: cleanAiText(_generatedPlan))); ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Copied!"))); })), const SizedBox(width: 8), Expanded(child: ElevatedButton.icon(style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0F5B2E)), icon: const Icon(Icons.share, color: Colors.white), label: const Text("Share", style: TextStyle(color: Colors.white)), onPressed: () => Share.share(cleanAiText(_generatedPlan), subject: "Lesson Plan - ${_topicController.text}"))), ]),
          ])),
        ]
      ],
    );
  }
}

// ================= LESSON NOTE TAB =================
class AiLessonNoteTab extends StatefulWidget {
  const AiLessonNoteTab({super.key});
  @override
  State<AiLessonNoteTab> createState() => _AiLessonNoteTabState();
}

class _AiLessonNoteTabState extends State<AiLessonNoteTab> {
  final _topicController = TextEditingController();
  bool _loading = false;
  String _generatedNote = "";
  String? _scannedOcrText;
  String _selectedClass = 'SS1A';
  String _selectedSubject = 'English';
  String _noteLength = 'Short Note';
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
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Scan Textbook"),
        content: const Text("How many pages do you want to scan?"),
        actions: [
          TextButton.icon(icon: const Icon(Icons.camera_alt), label: const Text("Camera - 1 Page"), onPressed: () => Navigator.pop(ctx, "camera")),
          TextButton.icon(icon: const Icon(Icons.photo), label: const Text("Gallery - 1 Page"), onPressed: () => Navigator.pop(ctx, "gallery1")),
          TextButton.icon(icon: const Icon(Icons.collections), label: const Text("Gallery - Many Pages"), onPressed: () => Navigator.pop(ctx, "galleryMany")),
        ],
      ),
    );
    if (choice == null) return;
    List<XFile> files = [];
    try {
      if (choice == "camera") {
        final f = await picker.pickImage(source: ImageSource.camera, imageQuality: 85);
        if (f != null) files = [f];
      } else if (choice == "gallery1") {
        final f = await picker.pickImage(source: ImageSource.gallery, imageQuality: 85);
        if (f != null) files = [f];
      } else {
        files = await picker.pickMultiImage(imageQuality: 85);
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Pick error: $e")));
      return;
    }
    if (files.isEmpty) return;
    _safeSetState(() { _loading = true; });
    try {
      final textRecognizer = TextRecognizer(script: TextRecognitionScript.latin);
      final buf = StringBuffer();
      for (int i = 0; i < files.length; i++) {
        final inputImage = InputImage.fromFilePath(files[i].path);
        final recognized = await textRecognizer.processImage(inputImage).timeout(const Duration(seconds: 15));
        final t = recognized.text.trim();
        if (t.isNotEmpty) {
          buf.writeln("\n--- PAGE ${i + 1} ---");
          buf.writeln(t);
        }
      }
      await textRecognizer.close();
      final allText = buf.toString().trim();
      _safeSetState(() {
        _scannedOcrText = allText;
        if (allText.isNotEmpty) {
          final lines = allText.split('\n').where((l) => l.trim().length > 3 && !l.contains("--- PAGE")).toList();
          if (lines.isNotEmpty) _topicController.text = lines.first.trim();
        }
        _loading = false;
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(allText.isEmpty ? "No text found. Try clearer photo." : "Scanned ${files.length} page(s)! Topic filled. Edit if needed.")));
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

  String _buildOfflineNote(String topic, {bool detailed = false}) {
    if (!detailed) {
      return """FSTC JALINGO - LESSON NOTE
School: Federal Science & Technical College, Jalingo
Class: $_selectedClass | Subject: $_selectedSubject
Term: $_selectedTerm | Session: $currentSession
Topic: $topic

NOTE TO COPY:

$topic is an important topic in $_selectedSubject.

DEFINITION:
$topic means - (Teacher to explain definition here in class).

KEY POINTS:
1. First important point about $topic.
2. Second important point about $topic.
3. Third important point about $topic.
4. Examples of $topic in our daily life.

EXAMPLES:
- Example 1:
- Example 2:
- Example 3:

SUMMARY:
In summary, $topic is very important. Students should read their textbook again at home and answer the questions below.

CLASSWORK:
1. What is $topic?
2. Mention 2 examples of $topic.
3. Explain one importance of $topic.""";
    }
    return """FSTC JALINGO - LESSON NOTE (DETAILED - 2 PAGES)
School: Federal Science & Technical College, Jalingo
Class: $_selectedClass | Subject: $_selectedSubject
Term: $_selectedTerm | Session: $currentSession
Topic: $topic

NOTE TO COPY - DETAILED VERSION:

INTRODUCTION:
$topic is a very important topic in $_selectedSubject. Every student in $_selectedClass must understand it well because it appears in tests, examinations and in our daily life. In this note, we are going to explain $topic step by step, with clear definition, types, examples and importance, so that you can copy and understand it easily.

DEFINITION:
$topic can be defined as the main idea or concept that we are studying in this lesson. A good definition helps us to know exactly what $topic means, how it works, and why it is important. When you are asked in an exam, "What is $topic?", you should be able to give a clear and simple definition in your own words. Do not cram without understanding. Read the definition, understand it, then write it in your own words.

DETAILED EXPLANATION - PART 1:
The first thing to understand about $topic is its meaning and background. In $_selectedSubject, $topic is used to explain how things work, why things happen, and how we can solve problems. Teachers teach $topic because it helps students to think, to reason, and to apply what they learn in real life. For example, when you go home, you will see examples of $topic in your house, in the market, on the farm, and in school. That is why you must pay attention in class and copy this note correctly.

DETAILED EXPLANATION - PART 2:
The second part of $topic is about its types or forms. There are different types of $topic, and each type has its own example. Type 1 is the common type we see every day. Type 2 is the type that needs careful study. Type 3 is the type that appears in examinations. You must know all the types, and you must be able to give one example for each type. When you study, draw a small table in your notebook: Type | Example | Importance. This will help you to remember.

TYPES / FORMS / EXAMPLES:
1. First Type of $topic: This is the simplest type. Example: A common example we see in Jalingo.
2. Second Type of $topic: This type is a little different. Example: An example from daily life in Nigeria.
3. Third Type of $topic: This type is used in examinations. Example: An example your teacher will explain in class.
4. Fourth Type of $topic: This type shows the importance of $topic in science and technology.

DIAGRAM DESCRIPTION:
Draw a clear diagram to show $topic. Label all the parts. Use a ruler for straight lines. Write the title of the diagram at the top: "Diagram of $topic". Your diagram should be neat and large enough for your teacher to see. After drawing, write 3 sentences under the diagram to explain what the diagram shows.

IMPORTANCE / USES OF $topic:
1. $topic helps us to understand $_selectedSubject better.
2. $topic helps us to pass our examinations.
3. $topic helps us in our daily life - at home, in school, and in the community.
4. $topic helps us to become good scientists, engineers, doctors, teachers and leaders in Nigeria.
5. $topic helps us to solve real problems in our environment.

COMMON MISTAKES STUDENTS MAKE:
1. Students confuse $topic with another topic. Read carefully.
2. Students do not copy the definition correctly. Always copy the definition word for word first, then explain in your own words.
3. Students do not give examples. Always give at least 3 examples in your answer.

SUMMARY:
In summary, $topic is very important in $_selectedSubject. We have learnt the definition of $topic, its types, its examples, its diagram, and its importance. You should read this note again at home, copy it neatly into your notebook, and try to answer the classwork below without looking at the note. If you can answer all the questions, it means you have understood $topic.

CLASSWORK:
1. What is $topic? Give a clear definition.
2. Mention 3 types of $topic.
3. Mention 2 examples of $topic.
4. Draw and label a diagram of $topic.
5. Explain 3 importance of $topic.

ASSIGNMENT:
1. Write 5 sentences on $topic in your own words.
2. Give 3 examples of $topic in your daily life in Jalingo.
3. Explain why $topic is important to a student of $_selectedSubject.""";
  }

  Future<void> _generateLessonNote() async {
    if (_topicController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Please enter a topic for the note")));
      return;
    }
    // NEW: Validate Topic vs Subject BEFORE generating
    final topic = _topicController.text.trim();
    final correctSubj = validateTopicSubject(topic, _selectedSubject);
    if (correctSubj != null) {
      _safeSetState(() { _loading = false; _generatedNote = mismatchMessage(topic, _selectedSubject, correctSubj); });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Mismatch: $topic is NOT $_selectedSubject, it is $correctSubj")));
      return;
    }
    _safeSetState(() { _loading = true; _generatedNote = ""; });
    final isShort = _noteLength == 'Short Note';
    if (openRouterApiKey.isEmpty || openRouterApiKey.contains("YOUR_REAL_KEY")) {
      await Future.delayed(const Duration(milliseconds: 500));
      _safeSetState(() { _generatedNote = cleanAiText(_buildOfflineNote(topic, detailed: !isShort)); _loading = false; });
      return;
    }
    try {
      final scannedPart = (_scannedOcrText != null && _scannedOcrText!.isNotEmpty) ? "\nTextbook Content Scanned (use this as source, do not copy word for word):\n$_scannedOcrText\n" : "";
      final prompt = "Act as an expert Nigerian secondary school teacher at FSTC Jalingo. Write a LESSON NOTE (not lesson plan) that students will copy into their notebooks.\n"
          "Class: $_selectedClass, Subject: $_selectedSubject, Term: $_selectedTerm, Session: $currentSession, Topic: $topic.\n"
          "$scannedPart"
          "CRITICAL VALIDATION - DO THIS FIRST: Check if Topic '$topic' really belongs to Subject '$_selectedSubject' under NERDC Nigerian curriculum. If it does NOT belong, do NOT generate a lesson note. Instead return ONLY this: 'MISMATCH: $topic is NOT a $_selectedSubject topic. It belongs to [Correct Subject]. Please change Subject to [Correct Subject] or change Topic.' Do NOT continue.\n"
          "IMPORTANT: Do NOT use ** or # or markdown symbols. Use plain text only. No asterisks.\n"
          "Use NERDC Nigerian curriculum, simple English that SS students can understand and copy.\n"
          "LENGTH RULE - YOU MUST FOLLOW THIS:\n"
          "${isShort ? 'SHORT NOTE: About 350-450 words only, 1 page, short and easy to copy. 3-4 paragraphs + short examples.' : 'DETAILED NOTE: About 900-1100 words, 2 to 3 FULL pages. MUST BE LONG AND DETAILED. Do NOT make it short. Write full explanation with many sub-headings, 5-6 examples, diagram description, importance, common mistakes, and summary. You must write at least 900 words.'}\n"
          "Structure:\n"
          "1. Title: Topic\n"
          "2. Definition - Clear definition in 2-3 sentences\n"
          "3. Explanation - ${isShort ? 'Short, 3-4 paragraphs only, easy to copy' : 'LONG DETAILED explanation in 4-5 parts, each part with its own heading, full details'}\n"
          "4. Types / Forms / Examples - With real Nigerian daily-life examples\n"
          "5. Diagram Description - Describe what diagram students should draw (if applicable)\n"
          "6. Importance / Uses\n"
          "7. ${isShort ? 'Summary - 4-5 lines' : 'Common Mistakes + Summary - Full summary'}\n"
          "8. Classwork - 5 questions\n"
          "9. Assignment - 3 questions\n"
          "Do NOT include Objectives, Teacher Activities, or Lesson Plan format. This is a NOTE for students to copy. Keep language simple, no big grammar. If Detailed, you MUST write at least 900 words. Do not stop early.";
      final response = await http.post(
        Uri.parse("https://openrouter.ai/api/v1/chat/completions"),
        headers: { "Content-Type": "application/json", "Authorization": "Bearer $openRouterApiKey", "HTTP-Referer": "https://fstc-jalingo.app", "X-Title": "FSTC Jalingo School App", },
        body: jsonEncode({ "model": "openai/gpt-4o-mini", "messages": [ {"role": "user", "content": prompt} ] }),
      ).timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        _safeSetState(() { _generatedNote = cleanAiText(data['choices'][0]['message']['content'] ?? "No note generated."); _loading = false; });
      } else {
        _safeSetState(() { _generatedNote = cleanAiText(_buildOfflineNote(topic, detailed: !isShort)); _loading = false; });
      }
    } on TimeoutException {
      _safeSetState(() { _generatedNote = cleanAiText(_buildOfflineNote(topic, detailed: !isShort)); _loading = false; });
    } catch (e) {
      _safeSetState(() { _generatedNote = cleanAiText(_buildOfflineNote(topic, detailed: !isShort)); _loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text("AI Lesson Note Generator", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF0F5B2E))),
        const Text("Note for Students to copy - Not Lesson Plan", style: TextStyle(fontSize: 12, color: Colors.grey)),
        const SizedBox(height: 8),
        aiActivatedBadge(),
        const SizedBox(height: 12),
        Row(children: [ Expanded(child: DropdownButtonFormField<String>(value: _selectedClass, decoration: const InputDecoration(labelText: "Class", border: OutlineInputBorder()), items: schoolClasses.map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(), onChanged: (v) => _safeSetState(() => _selectedClass = v!))), const SizedBox(width: 8), Expanded(child: DropdownButtonFormField<String>(value: _selectedSubject, decoration: const InputDecoration(labelText: "Subject", border: OutlineInputBorder()), items: schoolSubjects.map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(), onChanged: (v) => _safeSetState(() => _selectedSubject = v!))), ]),
        const SizedBox(height: 12),
        TextField(controller: _topicController, decoration: const InputDecoration(labelText: "Topic", border: OutlineInputBorder(), hintText: "e.g., Photosynthesis, Quadratic Equations, Parts of Speech")),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          value: _noteLength,
          isExpanded: true,
          decoration: const InputDecoration(labelText: "Note Length", border: OutlineInputBorder(), prefixIcon: Icon(Icons.format_align_left), contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 14)),
          items: const [ DropdownMenuItem(value: 'Short Note', child: Text("Short Note (1 page)", overflow: TextOverflow.ellipsis)), DropdownMenuItem(value: 'Detailed Note', child: Text("Detailed Note (2-3 pages)", overflow: TextOverflow.ellipsis)) ],
          onChanged: (v) => _safeSetState(() => _noteLength = v!),
        ),
        const SizedBox(height: 12),
        Row(children: [ Expanded(child: ElevatedButton.icon(style: ElevatedButton.styleFrom(backgroundColor: Colors.blue[800], padding: const EdgeInsets.symmetric(vertical: 12)), icon: const Icon(Icons.camera_alt, color: Colors.white), label: const Text("Scan Textbook", style: TextStyle(color: Colors.white)), onPressed: _loading ? null : _scanTextbookWithOcr)), const SizedBox(width: 8), Expanded(child: ElevatedButton.icon(style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0F5B2E), padding: const EdgeInsets.symmetric(vertical: 12)), icon: const Icon(Icons.note_alt, color: Colors.white), label: const Text("Generate Note", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)), onPressed: _loading ? null : _generateLessonNote)), ]),
        if (_loading) const Padding(padding: EdgeInsets.all(20), child: Center(child: Column(children: [CircularProgressIndicator(), SizedBox(height: 8), Text("Writing lesson note...")]))),
        if (_generatedNote.isNotEmpty && !_loading) ...[
          const SizedBox(height: 16),
          Container(padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: Colors.grey[100], borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.grey.shade300)), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [ const Text("Generated Lesson Note", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF0F5B2E))), const Text("Students can copy this into their notebooks", style: TextStyle(fontSize: 11, color: Colors.grey)), const Divider(), SelectableText(cleanAiText(_generatedNote), style: const TextStyle(fontSize: 13, height: 1.4)), const SizedBox(height: 12),
            SizedBox(width: double.infinity, child: ElevatedButton.icon(style: ElevatedButton.styleFrom(backgroundColor: Colors.purple[700], padding: const EdgeInsets.symmetric(vertical: 13)), icon: const Icon(Icons.slideshow, color: Colors.white), label: const Text("VIEW AS SLIDES / PRINT SLIDES", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)), onPressed: () => showSlidesViewer(context, "LESSON NOTE - ${_topicController.text} | $_selectedClass | $_selectedSubject", _generatedNote))),
            const SizedBox(height: 8),
            Row(children: [ Expanded(child: OutlinedButton.icon(icon: const Icon(Icons.copy), label: const Text("Copy"), onPressed: () { Clipboard.setData(ClipboardData(text: cleanAiText(_generatedNote))); ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Copied!"))); })), const SizedBox(width: 8), Expanded(child: ElevatedButton.icon(style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0F5B2E)), icon: const Icon(Icons.share, color: Colors.white), label: const Text("Share to Students", style: TextStyle(color: Colors.white)), onPressed: () => Share.share("FSTC JALINGO - LESSON NOTE\nClass: $_selectedClass | Subject: $_selectedSubject\n\n${cleanAiText(_generatedNote)}", subject: "Lesson Note - ${_topicController.text}"))), ]),
          ])),
        ]
      ],
    );
  }
}

// ================= DIAGNOSTIC TAB =================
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
    
    // UPDATED: Restructured offline diagnostic output to strictly use concise bullet points
    String offlineDiagnostic() {
      final standing = scores.isEmpty 
          ? '• **Academic Standing**: No scores recorded yet. Student needs initial assessment.' 
          : double.tryParse(avg) != null && double.parse(avg) >= 60 
              ? '• **Academic Standing**: Performing above cohort expectations (Avg: $avg).' 
              : double.tryParse(avg) != null && double.parse(avg) >= 40 
                  ? '• **Academic Standing**: Performing averagely within cohort expectations (Avg: $avg).' 
                  : '• **Academic Standing**: Performing below cohort expectations (Avg: $avg). Needs urgent support.';
      
      return """STUDENT DIAGNOSTIC PROFILE
Student: ${_selectedStudent!.name} (${_selectedStudent!.admissionNo})
Class: ${_selectedStudent!.studentClass} | Average: $avg | Total: $total | Position: $pos

$standing
• **Core Strengths**: Consistent baseline engagement and participation during instructional sessions.
• **Observed Gaps**: Needs targeted concept reinforcement in weaker modular subject components.
• **Actionable Remedial Recommendation**: Assign peer study collaboration and provide weekly practice quizzes.""";
    }

    if (openRouterApiKey.isEmpty || openRouterApiKey.contains("YOUR_REAL_KEY")) {
      await Future.delayed(const Duration(milliseconds: 400));
      _safeSetState(() { _diagnosticResult = cleanAiText(offlineDiagnostic()); _loading = false; });
      return;
    }
    try {
      // UPDATED: Prompt modified to strictly require concise bullet points only
      final prompt = "Analyze student academic performance for FSTC Jalingo concisely using strict bullet points only:\n"
          "Name: ${_selectedStudent!.name}\nClass: ${_selectedStudent!.studentClass}\n"
          "Total Score: $total | Average: $avg | Position: $pos\n\n"
          "IMPORTANT: Do NOT use ** or # or markdown. Plain text bullet points only.\n"
          "Provide only key bullet points covering:\n"
          "• Academic Standing\n"
          "• Core Strengths\n"
          "• Observed Gaps\n"
          "• Actionable Remedial Recommendation";

      final response = await http.post(
        Uri.parse("https://openrouter.ai/api/v1/chat/completions"),
        headers: { "Content-Type": "application/json", "Authorization": "Bearer $openRouterApiKey", "HTTP-Referer": "https://fstc-jalingo.app", "X-Title": "FSTC Jalingo School App", },
        body: jsonEncode({ "model": "openai/gpt-4o-mini", "messages": [ {"role": "user", "content": prompt} ] }),
      ).timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        _safeSetState(() { _diagnosticResult = cleanAiText(data['choices'][0]['message']['content'] ?? "No diagnostic generated."); _loading = false; });
      } else {
        _safeSetState(() { _diagnosticResult = cleanAiText(offlineDiagnostic()); _loading = false; });
      }
    } on TimeoutException {
      _safeSetState(() { _diagnosticResult = cleanAiText(offlineDiagnostic()); _loading = false; });
    } catch (e) {
      _safeSetState(() { _diagnosticResult = cleanAiText(offlineDiagnostic()); _loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text("AI Student Diagnostic Assistant", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF0F5B2E))),
        const SizedBox(height: 8),
        aiActivatedBadge(),
        const SizedBox(height: 12),
        DropdownButtonFormField<Student>(value: _selectedStudent, items: schoolStudents.map((s) => DropdownMenuItem(value: s, child: Text("${s.name} (${s.admissionNo} - ${s.studentClass})"))).toList(), onChanged: (v) => _safeSetState(() => _selectedStudent = v), decoration: const InputDecoration(labelText: "Select Student", border: OutlineInputBorder())),
        const SizedBox(height: 12),
        ElevatedButton.icon(style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0F5B2E), padding: const EdgeInsets.symmetric(vertical: 14)), icon: const Icon(Icons.analytics, color: Colors.white), label: const Text("Generate AI Diagnostic Profile", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)), onPressed: _loading ? null : _runDiagnostic),
        if (_loading) const Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator())),
        if (_diagnosticResult.isNotEmpty && !_loading) ...[
          const SizedBox(height: 16),
          Container(padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: Colors.grey[100], borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.grey.shade300)), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [ const Text("Diagnostic Report", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF0F5B2E))), const Divider(), SelectableText(cleanAiText(_diagnosticResult), style: const TextStyle(fontSize: 13, height: 1.4)), const SizedBox(height: 12),
            SizedBox(width: double.infinity, child: ElevatedButton.icon(style: ElevatedButton.styleFrom(backgroundColor: Colors.purple[700], padding: const EdgeInsets.symmetric(vertical: 13)), icon: const Icon(Icons.slideshow, color: Colors.white), label: const Text("VIEW AS SLIDES", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)), onPressed: () => showSlidesViewer(context, "DIAGNOSTIC - ${_selectedStudent?.name}", _diagnosticResult))),
            const SizedBox(height: 8),
            Row(children: [ Expanded(child: OutlinedButton.icon(icon: const Icon(Icons.copy), label: const Text("Copy"), onPressed: () { Clipboard.setData(ClipboardData(text: cleanAiText(_diagnosticResult))); ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Copied!"))); })), const SizedBox(width: 8), Expanded(child: ElevatedButton.icon(style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0F5B2E)), icon: const Icon(Icons.share, color: Colors.white), label: const Text("Share", style: TextStyle(color: Colors.white)), onPressed: () => Share.share(cleanAiText(_diagnosticResult), subject: "Diagnostic - ${_selectedStudent?.name}"))), ]),
          ])),
        ]
      ],
    );
  }
}
