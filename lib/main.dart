
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_ai/firebase_ai.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'package:flutter_tts/flutter_tts.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();
  runApp(const CreatorApp());
}

class CreatorApp extends StatelessWidget {
  const CreatorApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AI Video Creator Pro',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF4657D8),
        ),
        useMaterial3: true,
      ),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  PlatformFile? selected;
  VideoPlayerController? controller;

  final FlutterTts flutterTts = FlutterTts();
  final TextEditingController voiceTextController =
      TextEditingController();

  String selectedLanguage = 'English';
  String status = 'اپنی ویڈیو منتخب کریں۔';
  String analysis = '';
  String voiceStatus = 'اسکرپٹ تیار ہونے کے بعد آواز بنائیں۔';

  bool analyzing = false;
  bool speaking = false;

  final Map<String, String> languages = {
    'English': 'English',
    'اردو': 'Urdu',
    'हिन्दी': 'Hindi',
    'العربية': 'Arabic',
  };

  @override
  void initState() {
    super.initState();

    flutterTts.setStartHandler(() {
      if (mounted) {
        setState(() {
          speaking = true;
          voiceStatus = 'آواز چل رہی ہے۔';
        });
      }
    });

    flutterTts.setCompletionHandler(() {
      if (mounted) {
        setState(() {
          speaking = false;
          voiceStatus = 'آواز مکمل ہو گئی۔';
        });
      }
    });

    flutterTts.setErrorHandler((message) {
      if (mounted) {
        setState(() {
          speaking = false;
          voiceStatus = 'Voice Error: $message';
        });
      }
    });
  }

  Future<void> chooseVideo() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.video,
        withData: false,
      );

      if (result == null || result.files.isEmpty) return;

      final file = result.files.single;

      if (file.path == null) {
        setState(() {
          status = 'ویڈیو فائل تک رسائی نہیں ہو سکی۔';
        });
        return;
      }

      await controller?.dispose();

      final next = VideoPlayerController.file(
        File(file.path!),
      );

      await next.initialize();

      if (!mounted) {
        await next.dispose();
        return;
      }

      setState(() {
        selected = file;
        controller = next;
        analysis = '';
        voiceTextController.clear();
        voiceStatus = 'اسکرپٹ تیار ہونے کے بعد آواز بنائیں۔';
        status = 'ویڈیو منتخب ہو گئی۔ زبان منتخب کریں۔';
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          status = 'ویڈیو کھولنے میں مسئلہ: $e';
        });
      }
    }
  }

  String getMimeType(String path) {
    final ext = path.split('.').last.toLowerCase();

    switch (ext) {
      case 'mp4':
        return 'video/mp4';
      case 'mov':
        return 'video/quicktime';
      case 'webm':
        return 'video/webm';
      case 'mpeg':
        return 'video/mpeg';
      case 'mpg':
        return 'video/mpg';
      case 'wmv':
        return 'video/wmv';
      case 'flv':
        return 'video/x-flv';
      case '3gp':
        return 'video/3gpp';
      default:
        throw Exception(
          'یہ ویڈیو فارمیٹ سپورٹ نہیں ہوتا۔ MP4 ویڈیو استعمال کریں۔',
        );
    }
  }

  String formatBytes(int bytes) {
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }

    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  Future<void> analyze() async {
    if (selected == null || controller == null) {
      setState(() {
        status = 'پہلے ویڈیو منتخب کریں۔';
      });
      return;
    }

    if (analyzing) return;

    await stopVoice();

    setState(() {
      analyzing = true;
      analysis = '';
      voiceTextController.clear();
      status = 'Gemini AI ویڈیو کا تجزیہ کر رہا ہے...';
    });

    try {
      final path = selected!.path!;
      final file = File(path);

      final fileSize = await file.length();

      if (fileSize > 14 * 1024 * 1024) {
        throw Exception(
          'ویڈیو 14 MB سے بڑی ہے۔ چھوٹی ویڈیو منتخب کریں۔',
        );
      }

      final mimeType = getMimeType(path);
      final videoBytes = await file.readAsBytes();

      final model = FirebaseAI.googleAI().generativeModel(
        model: 'gemini-4-hydrogen',
      );

      final prompt = '''
You are an expert original video creator.

Analyze the uploaded video carefully.

The user's selected output language is:
${languages[selectedLanguage]}

Write ALL analysis and the new script in this selected language.

Your tasks:

1. Identify the main topic and purpose of the video.
2. Describe its important scenes and events.
3. Estimate its structure and storytelling style.
4. Create a completely NEW and original script
   based on the same general topic.
5. Do not copy dialogue or reproduce copyrighted
   narration from the source.
6. Make the script suitable for voice-over narration.
7. Divide the script into clear scenes.
8. For every scene provide:
   - Scene number
   - Visual description
   - Voice-over narration
   - Suggested duration
9. Include an opening hook and a strong ending.
10. Keep the script suitable for the approximate
    duration of the uploaded video.

Use this output structure in the selected language:

VIDEO ANALYSIS

MAIN TOPIC

SCENE ANALYSIS

NEW ORIGINAL VIDEO TITLE

FULL VOICE-OVER SCRIPT

SCENE-BY-SCENE PLAN

SUGGESTED VISUALS

FINAL PRODUCTION NOTES

Use natural, fluent language.
Do not mix the four languages.
Do not claim that an actual video or audio file
has been generated.
''';

      final videoPart = InlineDataPart(
        mimeType,
        videoBytes,
      );

      final response = await model.generateContent([
        Content.multi([
          videoPart,
          TextPart(prompt),
        ]),
      ]);

      final result = response.text;

      if (result == null || result.trim().isEmpty) {
        throw Exception('AI کی طرف سے خالی جواب موصول ہوا۔');
      }

      if (!mounted) return;

      setState(() {
        analysis = result;
        voiceTextController.text = result;
        status = 'AI تجزیہ اور نئی اسکرپٹ مکمل ہو گئی۔';
        voiceStatus = 'اسکرپٹ تیار ہے۔ آواز بنانے کے لیے Generate Voice دبائیں۔';
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        status = 'AI Error: $e';
      });
    } finally {
      if (mounted) {
        setState(() {
          analyzing = false;
        });
      }
    }
  }

  Future<void> generateVoice() async {
    final text = voiceTextController.text.trim();

    if (text.isEmpty) {
      setState(() {
        voiceStatus = 'پہلے اسکرپٹ لکھیں یا پیسٹ کریں۔';
      });
      return;
    }

    try {
      await flutterTts.stop();

      final locale = switch (selectedLanguage) {
        'English' => 'en-US',
        'اردو' => 'ur-PK',
        'हिन्दी' => 'hi-IN',
        'العربية' => 'ar-SA',
        _ => 'en-US',
      };

      await flutterTts.setLanguage(locale);
      await flutterTts.setSpeechRate(0.45);
      await flutterTts.setPitch(1.0);
      await flutterTts.setVolume(1.0);

      await flutterTts.speak(text);

      if (mounted) {
        setState(() {
          voiceStatus = 'آواز شروع ہو رہی ہے۔';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          voiceStatus = 'Voice Error: $e';
          speaking = false;
        });
      }
    }
  }

  Future<void> stopVoice() async {
    await flutterTts.stop();

    if (mounted) {
      setState(() {
        speaking = false;
        voiceStatus = 'آواز بند ہو گئی۔';
      });
    }
  }

  @override
  void dispose() {
    controller?.dispose();
    voiceTextController.dispose();
    flutterTts.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = controller;

    return Scaffold(
      appBar: AppBar(
        title: const Text('AI Video Creator Pro'),
        centerTitle: true,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(
                    Icons.video_library_outlined,
                    size: 58,
                  ),
                  const SizedBox(height: 10),

                  const Text(
                    'AI Video Creator Pro',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 23,
                      fontWeight: FontWeight.bold,
                    ),
                  ),

                  const SizedBox(height: 8),

                  const Text(
                    'Upload Video • AI Analysis • Original Script',
                    textAlign: TextAlign.center,
                  ),

                  const SizedBox(height: 20),

                  FilledButton.icon(
                    onPressed: analyzing ? null : chooseVideo,
                    icon: const Icon(Icons.upload_file),
                    label: const Text('ویڈیو منتخب کریں'),
                  ),

                  const SizedBox(height: 18),

                  const Text(
                    'Select Video Language',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                    ),
                  ),

                  const SizedBox(height: 8),

                  DropdownButtonFormField<String>(
                    value: selectedLanguage,
                    decoration: const InputDecoration(
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.language),
                    ),
                    items: languages.keys.map((language) {
                      return DropdownMenuItem<String>(
                        value: language,
                        child: Text(language),
                      );
                    }).toList(),
                    onChanged: analyzing
                        ? null
                        : (value) {
                            if (value == null) return;

                            setState(() {
                              selectedLanguage = value;
                              analysis = '';
                              voiceTextController.clear();
                              status = 'زبان منتخب ہو گئی۔';
                              voiceStatus = 'نئی اسکرپٹ تیار کریں۔';
                            });
                          },
                  ),

                  const SizedBox(height: 18),

                  FilledButton.icon(
                    onPressed: analyzing ? null : analyze,
                    icon: analyzing
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                            ),
                          )
                        : const Icon(Icons.auto_awesome),
                    label: Text(
                      analyzing
                          ? 'AI کام کر رہا ہے...'
                          : 'Analyze Video & Create Script',
                    ),
                  ),
                ],
              ),
            ),
          ),

          if (c != null && c.value.isInitialized) ...[
            const SizedBox(height: 16),

            AspectRatio(
              aspectRatio: c.value.aspectRatio,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: VideoPlayer(c),
              ),
            ),

            TextButton.icon(
              onPressed: () {
                setState(() {
                  if (c.value.isPlaying) {
                    c.pause();
                  } else {
                    c.play();
                  }
                });
              },
              icon: Icon(
                c.value.isPlaying
                    ? Icons.pause
                    : Icons.play_arrow,
              ),
              label: Text(
                c.value.isPlaying ? 'Pause' : 'Play',
              ),
            ),
          ],

          const SizedBox(height: 12),

          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Status',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                    ),
                  ),

                  const SizedBox(height: 8),

                  Text(status),

                  if (selected != null) ...[
                    const Divider(),
                    Text('Video: ${selected!.name}'),
                    Text('Size: ${formatBytes(selected!.size)}'),
                    Text('Language: $selectedLanguage'),
                  ],
                ],
              ),
            ),
          ),

          if (analysis.isNotEmpty) ...[
            const SizedBox(height: 14),

            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'AI Analysis & Original Script',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),

                    const Divider(),

                    SelectableText(analysis),
                  ],
                ),
              ),
            ),
          ],

          const SizedBox(height: 14),

          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'AI Voice Over Generator',
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.bold,
                    ),
                  ),

                  const SizedBox(height: 8),

                  const Text(
                    'اپنی اسکرپٹ یہاں دیکھیں، تبدیل کریں یا پیسٹ کریں۔',
                  ),

                  const SizedBox(height: 12),

                  TextField(
                    controller: voiceTextController,
                    maxLines: 10,
                    decoration: const InputDecoration(
                      hintText: 'Voice-over Script یہاں لکھیں',
                      border: OutlineInputBorder(),
                      alignLabelWithHint: true,
                    ),
                  ),

                  const SizedBox(height: 12),

                  FilledButton.icon(
                    onPressed: speaking ? null : generateVoice,
                    icon: const Icon(Icons.record_voice_over),
                    label: const Text('Generate Voice'),
                  ),

                  OutlinedButton.icon(
                    onPressed: stopVoice,
                    icon: const Icon(Icons.stop),
                    label: const Text('Stop Voice'),
                  ),

                  const SizedBox(height: 8),

                  Text(voiceStatus),
                ],
              ),
            ),
          ),

          const SizedBox(height: 20),

          const Text(
            'Next production stages: Voice File Export, '
            'licensed video scenes, background music '
            'and 1080p MP4 rendering.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              color: Colors.grey,
            ),
          ),
        ],
      ),
    );
  }
}
