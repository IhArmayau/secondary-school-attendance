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
  final TextEditingController _topicController = TextEditingController();
  File? _image;
  String _extractedText = '';
  String _generatedLessonPlan = '';
  bool _isLoading = false;

  @override
  void dispose() {
    _topicController.dispose();
    super.dispose();
  }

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

    final manualTopic = _topicController.text.trim();
    if (manualTopic.isEmpty && _extractedText.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a topic OR snap a textbook page first.')),
      );
      return;
    }

    setState(() => _isLoading = true);

    const url = 'https://openrouter.ai/api/v1/chat/completions';

    // Build prompt dynamically based on whether OCR text, manual topic, or both are provided
    String sourceContext = '';
    if (_extractedText.isNotEmpty && manualTopic.isNotEmpty) {
      sourceContext = 'Topic: $manualTopic\n\nTextbook Reference Excerpt:\n$_extractedText';
    } else if (_extractedText.isNotEmpty) {
      sourceContext = 'Textbook Reference Excerpt:\n$_extractedText';
    } else {
      sourceContext = 'Topic / Subject Theme: $manualTopic (Align with standard Nigerian secondary school curriculum)';
    }

    final prompt = '''
You are an expert curriculum developer at FSTC Jalingo.
Create a formal, structured 45-minute lesson plan based on the following input:

$sourceContext

Include:
1. Topic & Learning Objectives
2. Introduction & Starter Activity (5 Mins)
3. Step-by-Step Teacher & Student Activities (25 Mins)
4. Evaluation Questions (10 Mins)
5. Take-Home Assignment (5 Mins)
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
        const Text('AI Lesson Plan Generator', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        const SizedBox(height: 6),
        const Text('Type a lesson topic directly OR snap a textbook page via OCR to generate an institutional 45-minute lesson plan.'),
        const SizedBox(height: 16),

        // Option A: Direct Topic Input
        TextField(
          controller: _topicController,
          decoration: const InputDecoration(
            labelText: 'Enter Lesson Topic (Optional if scanning)',
            hintText: 'e.g., SS2 Biology - Photosynthesis',
            border: OutlineInputBorder(),
            prefixIcon: Icon(Icons.edit_note),
          ),
        ),
        const SizedBox(height: 12),

        // Option B: Camera / Gallery OCR Scan
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF0F5B2E),
            padding: const EdgeInsets.symmetric(vertical: 12),
          ),
          icon: const Icon(Icons.camera_alt, color: Colors.white),
          label: const Text('Or Snap / Pick Textbook Page (OCR)', style: TextStyle(color: Colors.white)),
          onPressed: _pickAndOcrImage,
        ),

        if (_image != null) ...[
          const SizedBox(height: 12),
          Image.file(_image!, height: 160, fit: BoxFit.cover),
        ],

        if (_extractedText.isNotEmpty) ...[
          const SizedBox(height: 12),
          const Text('Extracted OCR Text:', style: TextStyle(fontWeight: FontWeight.bold)),
          Container(
            padding: const EdgeInsets.all(8),
            color: Colors.grey.shade200,
            child: Text(_extractedText, style: const TextStyle(fontSize: 12)),
          ),
        ],

        const SizedBox(height: 16),

        // Generate Action Button
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFFD4AF37),
            padding: const EdgeInsets.symmetric(vertical: 14),
          ),
          icon: const Icon(Icons.auto_awesome, color: Colors.black),
          label: _isLoading
              ? const SizedBox(
                  height: 20,
                  width: 20,
                  child: CircularProgressIndicator(color: Colors.black, strokeWidth: 2),
                )
              : const Text('Generate 45-Min Lesson Plan', style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold)),
          onPressed: _isLoading ? null : _generateAiPlan,
        ),

        if (_generatedLessonPlan.isNotEmpty) ...[
          const SizedBox(height: 20),
          const Text('Generated Lesson Plan:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: const Color(0xFF0F5B2E)),
              borderRadius: BorderRadius.circular(8),
            ),
            child: SelectableText(_generatedLessonPlan, style: const TextStyle(height: 1.4)),
          ),
        ],
      ],
    );
  }
}
