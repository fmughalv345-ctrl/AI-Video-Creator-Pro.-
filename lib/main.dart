import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:file_saver/file_saver.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_ai/firebase_ai.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:path_provider/path_provider.dart';
import 'package:ffmpeg_kit_flutter_new_full/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new_full/return_code.dart';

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
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF4657D8)),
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
  final FlutterTts tts = FlutterTts();
  final TextEditingController scriptController = TextEditingController();

  final Map<String, String> languages = const {
    'English': 'en-US',
    'اردو': 'ur-PK',
    'हिन्दी': 'hi-IN',
    'العربية': 'ar-SA',
  };

  String language = 'English';
  String status = 'سب سے پہلے Gallery سے اپنی ویڈیو منتخب کریں۔';

  File? selectedVideo;
  File? ownVoiceFile;
  File? exportedVideo;

  bool analyzing = false;
  bool rendering = false;
  bool speaking = false;
  bool useOwnVoice = false;

  @override
  void initState() {
    super.initState();
    _setupTts();
  }

  Future<void> _setupTts() async {
    try {
      await tts.awaitSynthCompletion(true);
      await tts.setSpeechRate(0.48);
      await tts.setVolume(1.0);
      tts.setStartHandler(() {
        if (mounted) setState(() => speaking = true);
      });
      tts.setCompletionHandler(() {
        if (mounted) setState(() => speaking = false);
      });
      tts.setErrorHandler((message) {
        if (mounted) {
          setState(() {
            speaking = false;
            status = 'TTS مسئلہ: $message';
          });
        }
      });
    } catch (_) {}
  }

  Future<File?> _pickFile(FileType type) async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: type,
        allowMultiple: false,
        withData: false,
      );
      if (result == null || result.files.isEmpty) return null;
      final path = result.files.single.path;
      if (path == null) throw Exception('فائل کا راستہ نہیں ملا۔');
      final file = File(path);
      if (!await file.exists()) throw Exception('منتخب فائل دستیاب نہیں۔');
      return file;
    } catch (e) {
      if (mounted) setState(() => status = 'فائل منتخب کرنے میں مسئلہ: $e');
      return null;
    }
  }

  Future<void> chooseVideo() async {
    final file = await _pickFile(FileType.video);
    if (file == null || !mounted) return;

    setState(() {
      selectedVideo = file;
      exportedVideo = null;
      scriptController.clear();
      status = 'نئی ویڈیو منتخب ہوگئی۔ اب AI Analysis دبائیں۔';
    });
  }

  Future<void> chooseOwnVoice() async {
    final file = await _pickFile(FileType.audio);
    if (file == null || !mounted) return;
    setState(() {
      ownVoiceFile = file;
      useOwnVoice = true;
      status = 'آپ کی اپنی آواز منتخب ہوگئی۔';
    });
  }

  Future<void> analyzeVideo() async {
    final video = selectedVideo;
    if (video == null) {
      setState(() => status = 'پہلے Gallery سے ویڈیو منتخب کریں۔');
      return;
    }
    if (analyzing) return;

    setState(() {
      analyzing = true;
      scriptController.clear();
      status = 'منتخب ویڈیو کا AI تجزیہ ہو رہا ہے۔۔۔';
    });

    try {
      if (!await video.exists()) {
        throw Exception('منتخب ویڈیو اب دستیاب نہیں۔ دوبارہ منتخب کریں۔');
      }

      final length = await video.length();
      if (length > 14 * 1024 * 1024) {
        throw Exception('Gemini کے اس طریقے کے لیے ویڈیو 14 MB سے چھوٹی رکھیں۔');
      }
      if (length == 0) throw Exception('ویڈیو فائل خالی ہے۔');

      final bytes = await video.readAsBytes();
      final path = video.path.toLowerCase();
      final mime = path.endsWith('.mov')
          ? 'video/quicktime'
          : path.endsWith('.webm')
              ? 'video/webm'
              : path.endsWith('.avi')
                  ? 'video/x-msvideo'
                  : 'video/mp4';

      final model = FirebaseAI.googleAI()
          .generativeModel(model: 'gemini-3.5-flash-lite');

      final prompt = '''
Watch and analyze the supplied video carefully.
Write a fresh, original narration based on what is visibly happening.
Language: $language.
Do not copy or transcribe the original audio or dialogue.
Describe the actual visible events; do not invent people, actions, places,
or facts that are not supported by the video.
Write a natural voice-over script suitable for this footage, around
45 to 75 seconds. Return only the script, without headings or explanations.
''';

      final response = await model.generateContent([
        Content.multi([
          TextPart(prompt),
          InlineDataPart(mime, bytes),
        ]),
      ]).timeout(const Duration(seconds: 150));

      final generated = response.text?.trim() ?? '';
      if (generated.isEmpty) {
        throw Exception('AI اسکرپٹ تیار نہیں کر سکا۔ دوبارہ کوشش کریں۔');
      }

      if (!mounted) return;
      setState(() {
        scriptController.text = generated;
        status = 'تجزیہ مکمل ہوگیا۔ اسکرپٹ نیچے موجود ہے؛ آپ اسے تبدیل کر سکتے ہیں۔';
      });
    } catch (e) {
      if (mounted) setState(() => status = 'تجزیے میں مسئلہ: $e');
    } finally {
      if (mounted) setState(() => analyzing = false);
    }
  }

  Future<void> previewVoice() async {
    final text = scriptController.text.trim();
    if (text.isEmpty) {
      setState(() => status = 'پہلے اسکرپٹ تیار کریں یا لکھیں۔');
      return;
    }
    try {
      await tts.stop();
      await tts.setLanguage(languages[language]!);
      await tts.setSpeechRate(0.48);
      await tts.speak(text);
      if (mounted) setState(() => status = 'اسکرپٹ کی آواز سنائی جا رہی ہے۔');
    } catch (e) {
      if (mounted) setState(() => status = 'آواز چلانے میں مسئلہ: $e');
    }
  }

  String _quotePath(String path) => '"${path.replaceAll('"', r'\"')}"';

  Future<File> _makeTtsFile(String narration, String path) async {
    await tts.stop();
    await tts.setLanguage(languages[language]!);
    await tts.setSpeechRate(0.48);
    await tts.setVolume(1.0);
    await tts.awaitSynthCompletion(true);

    final file = File(path);
    if (await file.exists()) await file.delete();

    final result = await tts.synthesizeToFile(narration, path, true);
    if (result == false) {
      throw Exception('فون کا TTS انجن آڈیو فائل نہیں بنا سکا۔');
    }

    int previousSize = -1;
    int stableCount = 0;
    for (int i = 0; i < 50; i++) {
      await Future.delayed(const Duration(milliseconds: 400));
      if (await file.exists()) {
        final size = await file.length();
        if (size > 1000 && size == previousSize) {
          stableCount++;
          if (stableCount >= 3) return file;
        } else {
          stableCount = 0;
        }
        previousSize = size;
      }
    }

    if (!await file.exists() || await file.length() <= 1000) {
      throw Exception(
        'آواز کی فائل نہیں بنی۔ فون کی Text-to-Speech settings میں منتخب زبان کی آواز انسٹال کریں۔',
      );
    }
    return file;
  }

  Future<void> createVideo() async {
    if (rendering) return;

    final video = selectedVideo;
    final narration = scriptController.text.trim();

    if (video == null) {
      setState(() => status = 'پہلے Gallery سے ویڈیو منتخب کریں۔');
      return;
    }
    if (narration.isEmpty) {
      setState(() => status = 'پہلے AI سے اسکرپٹ بنائیں یا خود لکھیں۔');
      return;
    }
    if (!await video.exists()) {
      setState(() => status = 'منتخب ویڈیو دستیاب نہیں۔ دوبارہ منتخب کریں۔');
      return;
    }
    if (useOwnVoice && (ownVoiceFile == null || !await ownVoiceFile!.exists())) {
      setState(() => status = 'اپنی آواز کی فائل دوبارہ منتخب کریں۔');
      return;
    }

    setState(() {
      rendering = true;
      exportedVideo = null;
      status = 'اسی منتخب ویڈیو پر وائس اوور لگائی جا رہی ہے۔۔۔';
    });

    try {
      final directory = await getExternalStorageDirectory();
      if (directory == null) throw Exception('فون کی اسٹوریج دستیاب نہیں۔');

      final outputFolder = Directory('${directory.path}/AI-Video-Creator-Pro');
      await outputFolder.create(recursive: true);

      final stamp = DateTime.now().millisecondsSinceEpoch;
      final audioFile = useOwnVoice
          ? ownVoiceFile!
          : await _makeTtsFile(
              narration,
              '${outputFolder.path}/voice_$stamp.wav',
            );

      final outputPath = '${outputFolder.path}/video_$stamp.mp4';

      // The same selected video object is used for analysis and final rendering.
      final command = StringBuffer();
      command.write('-y -stream_loop -1 -i ${_quotePath(video.path)} ');
      command.write('-i ${_quotePath(audioFile.path)} ');
      command.write(
        '-map 0:v:0 -map 1:a:0 '
        '-vf "scale=1920:1080:force_original_aspect_ratio=decrease,'
        'pad=1920:1080:(ow-iw)/2:(oh-ih)/2,setsar=1" '
        '-r 30 -c:v mpeg4 -q:v 3 -pix_fmt yuv420p '
        '-c:a aac -b:a 192k -shortest -movflags +faststart '
        '${_quotePath(outputPath)}',
      );

      final session = await FFmpegKit.execute(command.toString());
      final returnCode = await session.getReturnCode();

      if (!ReturnCode.isSuccess(returnCode)) {
        final logs = await session.getLogs();
        final details = logs
            .map((entry) => entry.getMessage())
            .whereType<String>()
            .join('\n');
        throw Exception('FFmpeg ویڈیو نہیں بنا سکا: $details');
      }

      final output = File(outputPath);
      if (!await output.exists() || await output.length() == 0) {
        throw Exception('MP4 فائل تیار نہیں ہوئی۔');
      }

      String galleryStatus;
      try {
        await FileSaver.instance.saveToGallery(
          name: 'AI_Video_$stamp',
          file: output,
          fileExtension: 'mp4',
          mimeType: MimeType.mp4Video,
          album: 'AI Video Creator Pro',
        );
        galleryStatus = 'ویڈیو Gallery میں بھی محفوظ ہوگئی۔';
      } catch (e) {
        galleryStatus = 'ویڈیو بنی ہے لیکن Gallery میں محفوظ کرنے میں مسئلہ: $e';
      }

      if (mounted) {
        setState(() {
          exportedVideo = output;
          status = 'ویڈیو کامیابی سے تیار ہوگئی۔ $galleryStatus';
        });
      }
    } catch (e) {
      if (mounted) setState(() => status = 'ویڈیو بنانے میں مسئلہ: $e');
    } finally {
      if (mounted) setState(() => rendering = false);
    }
  }

  Widget _actionButton(
    String label,
    VoidCallback? onPressed, {
    bool loading = false,
    IconData icon = Icons.play_arrow,
  }) {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        onPressed: loading ? null : onPressed,
        icon: loading
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Icon(icon),
        label: Text(label),
      ),
    );
  }

  Widget _heading(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        title,
        style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
      ),
    );
  }

  @override
  void dispose() {
    tts.stop();
    scriptController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('AI Video Creator Pro'),
        centerTitle: true,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _heading('1. اپنی ویڈیو منتخب کریں'),
          _actionButton(
            'Gallery سے ویڈیو منتخب کریں',
            chooseVideo,
            icon: Icons.video_library,
          ),
          if (selectedVideo != null) ...[
            const SizedBox(height: 8),
            Card(
              child: ListTile(
                leading: const Icon(Icons.video_file),
                title: Text(
                  selectedVideo!.path.split('/').last,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: const Text(
                  'یہی ویڈیو AI Analysis اور Final Video دونوں میں استعمال ہوگی۔',
                ),
                trailing: IconButton(
                  tooltip: 'دوسری ویڈیو منتخب کریں',
                  icon: const Icon(Icons.refresh),
                  onPressed: chooseVideo,
                ),
              ),
            ),
          ],
          const Divider(height: 30),
          _heading('2. AI سے ویڈیو کا تجزیہ اور اسکرپٹ'),
          _actionButton(
            'AI Analysis شروع کریں',
            analyzeVideo,
            loading: analyzing,
            icon: Icons.auto_awesome,
          ),
          const Divider(height: 30),
          _heading('3. ویڈیو کی زبان'),
          DropdownButtonFormField<String>(
            value: language,
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              labelText: 'اسکرپٹ اور AI آواز کی زبان',
            ),
            items: languages.keys
                .map((name) => DropdownMenuItem(
                      value: name,
                      child: Text(name),
                    ))
                .toList(),
            onChanged: (value) {
              if (value != null) setState(() => language = value);
            },
          ),
          const SizedBox(height: 20),
          _heading('4. اسکرپٹ — آپ اسے تبدیل بھی کر سکتے ہیں'),
          TextField(
            controller: scriptController,
            minLines: 6,
            maxLines: 14,
            decoration: const InputDecoration(
              hintText: 'AI کا تیار کردہ اسکرپٹ یہاں آئے گا۔۔۔',
              border: OutlineInputBorder(),
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 8),
          _actionButton(
            'اسکرپٹ کی آواز سنیں',
            previewVoice,
            loading: speaking,
            icon: Icons.volume_up,
          ),
          const Divider(height: 30),
          _heading('5. وائس اوور منتخب کریں'),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('اپنی ریکارڈ کی ہوئی آواز استعمال کریں'),
            subtitle: const Text(
              'بند رکھنے پر فون کی Text-to-Speech آواز استعمال ہوگی۔',
            ),
            value: useOwnVoice,
            onChanged: (value) => setState(() => useOwnVoice = value),
          ),
          if (useOwnVoice) ...[
            _actionButton(
              'اپنی آواز کی آڈیو فائل منتخب کریں',
              chooseOwnVoice,
              icon: Icons.audio_file,
            ),
            if (ownVoiceFile != null)
              Text('منتخب آواز: ${ownVoiceFile!.path.split('/').last}'),
          ],
          const Divider(height: 30),
          _heading('6. ویڈیو بنائیں اور Gallery میں محفوظ کریں'),
          _actionButton(
            'Final MP4 ویڈیو تیار کریں',
            createVideo,
            loading: rendering,
            icon: Icons.movie_creation,
          ),
          if (exportedVideo != null) ...[
            const SizedBox(height: 12),
            const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.check_circle, color: Colors.green),
                SizedBox(width: 8),
                Text('ویڈیو تیار ہوگئی۔'),
              ],
            ),
            SelectableText(exportedVideo!.path),
          ],
          const SizedBox(height: 20),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Text('اسٹیٹس:\n$status'),
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'اہم نوٹ: AI Analysis کے لیے انٹرنیٹ اور Firebase AI کی درست configuration ضروری ہے۔ '
            'اس ورژن میں منتخب ویڈیو ہی Final Video کا visual footage رہے گی؛ AI اسکرپٹ اور وائس اوور بنائے گا۔ '
            'یہ ورژن خود سے نئے مناظر یا کرداروں کی lip-sync ویڈیو generate نہیں کرتا۔ '
            'اپنی آواز استعمال کرنے پر منتخب آڈیو فائل ویڈیو میں لگے گی۔',
            style: TextStyle(color: Colors.grey, fontSize: 13),
          ),
        ],
      ),
    );
  }
}
