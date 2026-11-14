import 'package:flutter/material.dart';
import 'dart:io';
import 'package:image_picker/image_picker.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';

class AiLessonPlanTab extends StatefulWidget {
  final String apiKey;
  const AiLessonPlanTab({super.key, required this.apiKey});

  @override
  State<AiLessonPlanTab> createState() => _AiLessonPlanTabState();
}

class _AiLessonPlanTabState extends State<AiLessonPlanTab> {
  File? _image;
  String _extractedText = '';
  String _generatedLessonPlan = '';
  bool _isLoading = false;

  Future<void> _pickAndOcrImage() async {
    final pickedFile = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (pickedFile == null) return;

    setState(() {
      _image = File(pickedFile.path);
      _isLoading = true;
      _extractedText = "Scanning textbook via Google ML Kit OCR...";
    });

    final inputImage = InputImage.fromFilePath(_image!.path);
    final textRecognizer = TextRecognizer(script: TextRecognitionScript.latin);
    final RecognizedText recognizedText = await textRecognizer.processImage(inputImage);
    await textRecognizer.close();

    setState(() {
      _extractedText = recognizedText.text;
      _isLoading = false;
    });
  }

  Future<void> _generateAiPlan() async {
    if (widget.apiKey.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please configure your OpenRouter API Key in Admin Settings first.')),
      );
      return;
    }

    setState(() => _isLoading = true);

    const url = 'https://openrouter.ai/api/v1/chat/completions';
    final prompt = '''
You are an expert curriculum developer at FSTC Jalingo.
Create a formal, structured 45-minute lesson plan based strictly on the following scanned textbook excerpt:

$_extractedText

Include:
1. Topic & Objectives
2. Introduction & Starter Activity
3. Step-by-Step Teacher/Student Activities
4. Evaluation Questions
5. Assignment
''';

    try {
      final response = await http.post(
        Uri.parse(url),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer ${widget.apiKey}',
          'HTTP-Referer': 'https://fstcjalingo.edu.ng',
          'X-Title': 'FSTC Jalingo Portal',
        },
        body: jsonEncode({
          'model': 'openrouter/free',
          'messages': [{'role': 'user', 'content': prompt}],
        }),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        setState(() {
          _generatedLessonPlan = data['choices'][0]['message']['content'] ?? 'No plan generated.';
        });
      } else {
        setState(() {
          _generatedLessonPlan = 'Failed to generate plan (HTTP ${response.statusCode}).';
        });
      }
    } catch (e) {
      setState(() {
        _generatedLessonPlan = 'Error: ${e.toString()}';
      });
    } finally {
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text('AI Lesson Plan Generator & Textbook OCR', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        const Text('Snap a textbook page to extract text via OCR, then use OpenRouter free routing to generate an institutional lesson plan.'),
        const SizedBox(height: 16),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0F5B2E)),
          icon: const Icon(Icons.camera_alt, color: Colors.white),
          label: const Text('Snap / Pick Textbook Page', style: TextStyle(color: Colors.white)),
          onPressed: _pickAndOcrImage,
        ),
        if (_image != null) ...[
          const SizedBox(height: 12),
          Image.file(_image!, height: 180, fit: BoxFit.cover),
        ],
        const SizedBox(height: 16),
        if (_extractedText.isNotEmpty) ...[
          const Text('Extracted OCR Text:', style: TextStyle(fontWeight: FontWeight.bold)),
          Container(
            padding: const EdgeInsets.all(8),
            color: Colors.grey.shade200,
            child: Text(_extractedText, style: const TextStyle(fontSize: 12)),
          ),
          const SizedBox(height: 16),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFD4AF37)),
            onPressed: _isLoading ? null : _generateAiPlan,
            child: _isLoading
                ? const CircularProgressIndicator(color: Colors.white)
                : const Text('Generate Lesson Plan via OpenRouter', style: TextStyle(color: Colors.black)),
          ),
        ],
        if (_generatedLessonPlan.isNotEmpty) ...[
          const SizedBox(height: 20),
          const Text('Generated Lesson Plan Result:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(border: Border.all(color: const Color(0xFF0F5B2E)), borderRadius: BorderRadius.circular(8)),
            child: Text(_generatedLessonPlan),
          ),
        ],
      ],
    );
  }
}
