
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_ai/firebase_ai.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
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
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF4657D8),
        ),
        useMaterial3: true,
      ),
      home: const HomePage(),
    );
  }
}

class StockVideo {
  final int id;
  final String preview;
  final String download;

  StockVideo({
    required this.id,
    required this.preview,
    required this.download,
  });
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final FlutterTts tts = FlutterTts();

  final apiController = TextEditingController();
  final searchController = TextEditingController();
  final scriptController = TextEditingController();

  final languages = <String, String>{
    'English': 'en-US',
    'اردو': 'ur-PK',
    'हिन्दी': 'hi-IN',
    'العربية': 'ar-SA',
  };

  String language = 'English';
  String status = 'اپنا کام شروع کریں۔';

  File? sourceVideo;
  File? selectedVisual;
  File? musicFile;
  File? exportedVideo;

  List<StockVideo> stockVideos = [];

  bool analyzing = false;
  bool searching = false;
  bool downloading = false;
  bool rendering = false;
  bool speaking = false;

  @override
  void initState() {
    super.initState();
    loadSettings();
  }

  Future<void> loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    apiController.text = prefs.getString('pixabay_api_key') ?? '';
  }

  Future<void> saveSettings() async {
    final key = apiController.text.trim();

    if (key.isEmpty) {
      setState(() => status = 'Pixabay API Key درج کریں۔');
      return;
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('pixabay_api_key', key);

    setState(() => status = 'Pixabay API Key محفوظ ہوگئی۔');
  }

  Future<void> chooseSourceVideo() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.video,
      allowMultiple: false,
    );

    if (result == null || result.files.single.path == null) return;

    setState(() {
      sourceVideo = File(result.files.single.path!);
      status = 'تجزیے کے لیے ویڈیو منتخب ہوگئی۔';
    });
  }

  Future<void> chooseVisual() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.media,
      allowMultiple: false,
    );

    if (result == null || result.files.single.path == null) return;

    setState(() {
      selectedVisual = File(result.files.single.path!);
      status = 'موبائل کی فوٹیج منتخب ہوگئی۔';
    });
  }

  Future<void> chooseMusic() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.audio,
      allowMultiple: false,
    );

    if (result == null || result.files.single.path == null) return;

    setState(() {
      musicFile = File(result.files.single.path!);
      status = 'بیک گراؤنڈ میوزک منتخب ہوگیا۔';
    });
  }

  Future<void> searchPixabay() async {
    final key = apiController.text.trim();
    final query = searchController.text.trim();

    if (key.isEmpty || query.isEmpty) {
      setState(() => status = 'API Key اور تلاش کا موضوع درج کریں۔');
      return;
    }

    setState(() {
      searching = true;
      stockVideos.clear();
      status = 'Pixabay پر فوٹیج تلاش ہو رہی ہے۔۔۔';
    });

    try {
      final uri = Uri.https(
        'pixabay.com',
        '/api/videos/',
        {
          'key': key,
          'q': query,
          'safesearch': 'true',
          'per_page': '10',
        },
      );

      final response = await http.get(uri);

      if (response.statusCode != 200) {
        throw Exception('Pixabay error: ${response.statusCode}');
      }

      final data = jsonDecode(response.body);
      final hits = data['hits'] as List;

      final results = <StockVideo>[];

      for (final hit in hits) {
        final videos = hit['videos'];
        final video = videos['medium'] ?? videos['small'];

        if (video == null || video['url'] == null) continue;

        results.add(
          StockVideo(
            id: hit['id'],
            preview: video['thumbnail'] ?? '',
            download: video['url'],
          ),
        );
      }

      setState(() {
        stockVideos = results;
        status = results.isEmpty
            ? 'کوئی ویڈیو نہیں ملی۔ دوسرا لفظ آزمائیں۔'
            : '${results.length} ویڈیوز مل گئیں۔';
      });
    } catch (e) {
      setState(() => status = 'تلاش میں مسئلہ: $e');
    } finally {
      setState(() => searching = false);
    }
  }

  Future<void> downloadStock(StockVideo video) async {
    setState(() {
      downloading = true;
      status = 'Pixabay ویڈیو ڈاؤن لوڈ ہو رہی ہے۔۔۔';
    });

    try {
      final response = await http.get(Uri.parse(video.download));

      if (response.statusCode != 200) {
        throw Exception('Download failed: ${response.statusCode}');
      }

      final directory = await getApplicationDocumentsDirectory();
      final file = File(
        '${directory.path}/pixabay_${video.id}.mp4',
      );

      await file.writeAsBytes(response.bodyBytes);

      setState(() {
        selectedVisual = file;
        status = 'Pixabay ویڈیو منتخب ہوگئی۔';
      });
    } catch (e) {
      setState(() => status = 'ڈاؤن لوڈ میں مسئلہ: $e');
    } finally {
      setState(() => downloading = false);
    }
  }

  Future<void> analyzeVideo() async {
    if (sourceVideo == null) {
      setState(() => status = 'پہلے تجزیے کے لیے ویڈیو منتخب کریں۔');
      return;
    }

    if (analyzing) return;

    setState(() {
      analyzing = true;
      status = 'Gemini ویڈیو کا تجزیہ کر رہا ہے۔۔۔';
      scriptController.clear();
    });

    try {
      final fileSize = await sourceVideo!.length();

      if (fileSize > 14 * 1024 * 1024) {
        throw Exception(
          'تجزیے کے لیے ویڈیو 14 MB سے چھوٹی رکھیں۔',
        );
      }

      final bytes = await sourceVideo!.readAsBytes();
      final extension = sourceVideo!.path.toLowerCase();

      String mime = 'video/mp4';

      if (extension.endsWith('.mov')) {
        mime = 'video/quicktime';
      } else if (extension.endsWith('.webm')) {
        mime = 'video/webm';
      }

      final model = FirebaseAI.googleAI().generativeModel(
        model: 'gemini-4-hydrogen',
      );

      final prompt = '''
Analyze the supplied video and create a completely original
voice-over narration about its general topic.

Selected language: $language

Rules:
- Write the narration only in the selected language.
- Do not copy the original narration or dialogue.
- Do not reproduce copyrighted text.
- Make a fresh, informative and engaging script.
- Target approximately 60 to 90 seconds.
- Do not include markdown, headings or production notes.
- Return only the narration text.
''';

      final response = await model.generateContent([
        Content.multi([
          TextPart(prompt),
          InlineDataPart(mime, bytes),
        ]),
      ]);

      final text = response.text?.trim() ?? '';

      if (text.isEmpty) {
        throw Exception('Gemini نے اسکرپٹ نہیں بنایا۔');
      }

      setState(() {
        scriptController.text = text;
        status = 'نئی اسکرپٹ تیار ہوگئی۔ آپ اسے ایڈٹ بھی کر سکتے ہیں۔';
      });
    } catch (e) {
      setState(() => status = 'اسکرپٹ میں مسئلہ: $e');
    } finally {
      setState(() => analyzing = false);
    }
  }

  Future<void> previewVoice() async {
    final text = scriptController.text.trim();

    if (text.isEmpty) {
      setState(() => status = 'پہلے اسکرپٹ تیار کریں۔');
      return;
    }

    try {
      await tts.stop();
      await tts.setLanguage(languages[language]!);
      await tts.setSpeechRate(0.48);
      await tts.setVolume(1.0);
      await tts.speak(text);

      setState(() => status = 'آواز چلائی جا رہی ہے۔');
    } catch (e) {
      setState(() => status = 'آواز میں مسئلہ: $e');
    }
  }

  String quotePath(String path) {
    return '"${path.replaceAll('"', '\\"')}"';
  }

  Future<void> createVideo() async {
    if (rendering) return;

    final narration = scriptController.text.trim();

    if (narration.isEmpty) {
      setState(() => status = 'پہلے اسکرپٹ تیار کریں۔');
      return;
    }

    if (selectedVisual == null && sourceVideo == null) {
      setState(() => status = 'موبائل یا Pixabay سے فوٹیج منتخب کریں۔');
      return;
    }

    setState(() {
      rendering = true;
      status = 'وائس اوور اور ویڈیو تیار ہو رہی ہے۔۔۔';
      exportedVideo = null;
    });

    try {
      final directory = await getExternalStorageDirectory();

      if (directory == null) {
        throw Exception('فون کی اسٹوریج دستیاب نہیں۔');
      }

      final outputFolder = Directory(
        '${directory.path}/AI-Video-Creator-Pro',
      );

      await outputFolder.create(recursive: true);

      final timestamp = DateTime.now().millisecondsSinceEpoch;

      final audioPath = '${outputFolder.path}/voice_$timestamp.wav';
      final outputPath = '${outputFolder.path}/video_$timestamp.mp4';

      final visual = selectedVisual ?? sourceVideo!;
      final extension = visual.path.toLowerCase();

      final isImage = extension.endsWith('.jpg') ||
          extension.endsWith('.jpeg') ||
          extension.endsWith('.png') ||
          extension.endsWith('.webp');

      await tts.stop();
      await tts.setLanguage(languages[language]!);
      await tts.setSpeechRate(0.48);

      await tts.synthesizeToFile(
        narration,
        audioPath,
        true,
      );

      final audioFile = File(audioPath);

      if (!await audioFile.exists() || await audioFile.length() == 0) {
        throw Exception(
          'آواز کی فائل نہیں بنی۔ فون میں TTS زبان انسٹال کریں۔',
        );
      }

      final command = StringBuffer();

      if (isImage) {
        command.write(
          '-loop 1 -framerate 30 -i ${quotePath(visual.path)} ',
        );
      } else {
        command.write(
          '-stream_loop -1 -i ${quotePath(visual.path)} ',
        );
      }

      command.write('-i ${quotePath(audioPath)} ');

      if (musicFile != null) {
        command.write(
          '-stream_loop -1 -i ${quotePath(musicFile!.path)} ',
        );

        command.write(
          '-filter_complex '
          '"[1:a]volume=1.0[narr];'
          '[2:a]volume=0.15[music];'
          '[narr][music]amix=inputs=2:duration=first:'
          'dropout_transition=2[aout]" '
          '-map 0:v -map "[aout]" ',
        );
      } else {
        command.write('-map 0:v -map 1:a ');
      }

      command.write(
        '-vf "scale=1920:1080:force_original_aspect_ratio=decrease,'
        'pad=1920:1080:(ow-iw)/2:(oh-ih)/2,setsar=1" '
        '-r 30 -c:v mpeg4 -q:v 3 -pix_fmt yuv420p '
        '-c:a aac -b:a 192k -shortest '
        '-movflags +faststart ${quotePath(outputPath)}',
      );

      final session = await FFmpegKit.execute(command.toString());
      final returnCode = await session.getReturnCode();

      if (!ReturnCode.isSuccess(returnCode)) {
        final logs = await session.getLogs();
        throw Exception(
          'ویڈیو نہیں بن سکی۔ FFmpeg: '
          '${logs.map((e) => e.getMessage()).join('\n')}',
        );
      }

      final output = File(outputPath);

      if (!await output.exists() || await output.length() == 0) {
        throw Exception('MP4 فائل نہیں بنی۔');
      }

      setState(() {
        exportedVideo = output;
        status = 'ویڈیو کامیابی سے تیار ہوگئی!';
      });
    } catch (e) {
      setState(() => status = 'ویڈیو بنانے میں مسئلہ: $e');
    } finally {
      setState(() => rendering = false);
    }
  }

  @override
  void dispose() {
    tts.stop();
    apiController.dispose();
    searchController.dispose();
    scriptController.dispose();
    super.dispose();
  }

  Widget actionButton(
    String text,
    VoidCallback? action, {
    bool loading = false,
  }) {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        onPressed: loading ? null : action,
        icon: loading
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.play_arrow),
        label: Text(text),
      ),
    );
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
          const Text(
            '1. Pixabay Settings',
            style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: apiController,
            obscureText: true,
            decoration: const InputDecoration(
              labelText: 'اپنی Pixabay API Key درج کریں',
              border: OutlineInputBorder(),
            ),
          ),
          actionButton('API Key محفوظ کریں', saveSettings),

          const Divider(height: 32),

          const Text(
            '2. انٹرنیٹ سے فوٹیج تلاش کریں',
            style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: searchController,
            decoration: const InputDecoration(
              labelText: 'مثلاً Nature, Technology, News',
              border: OutlineInputBorder(),
            ),
          ),
          actionButton(
            'Pixabay پر ویڈیو تلاش کریں',
            searchPixabay,
            loading: searching,
          ),
          if (stockVideos.isNotEmpty)
            ...stockVideos.map(
              (video) => Card(
                child: ListTile(
                  leading: const Icon(Icons.video_library),
                  title: Text('Pixabay Video ${video.id}'),
                  subtitle: const Text('مفت فوٹیج - لائسنس کی شرائط دیکھیں'),
                  trailing: IconButton(
                    icon: const Icon(Icons.download),
                    onPressed: downloading
                        ? null
                        : () => downloadStock(video),
                  ),
                ),
              ),
            ),

          const Divider(height: 32),

          const Text(
            '3. موبائل سے اپنی فوٹیج منتخب کریں',
            style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
          ),
          actionButton('موبائل کی ویڈیو یا تصویر منتخب کریں', chooseVisual),
          Text(
            selectedVisual == null
                ? 'ابھی کوئی فوٹیج منتخب نہیں'
                : 'منتخب: ${selectedVisual!.path.split('/').last}',
          ),

          const Divider(height: 32),

          const Text(
            '4. اصل ویڈیو کا تجزیہ',
            style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
          ),
          actionButton('تجزیے کے لیے ویڈیو منتخب کریں', chooseSourceVideo),
          Text(
            sourceVideo == null
                ? 'ابھی کوئی ویڈیو منتخب نہیں'
                : 'منتخب: ${sourceVideo!.path.split('/').last}',
          ),
          const SizedBox(height: 10),

          DropdownButtonFormField<String>(
            value: language,
            decoration: const InputDecoration(
              labelText: 'ویڈیو کی زبان',
              border: OutlineInputBorder(),
            ),
            items: languages.keys.map((name) {
              return DropdownMenuItem(
                value: name,
                child: Text(name),
              );
            }).toList(),
            onChanged: (value) {
              if (value != null) {
                setState(() => language = value);
              }
            },
          ),
          actionButton(
            'Gemini سے نئی اسکرپٹ بنائیں',
            analyzeVideo,
            loading: analyzing,
          ),

          const Divider(height: 32),

          const Text(
            '5. وائس اوور اسکرپٹ',
            style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
          ),
          TextField(
            controller: scriptController,
            minLines: 5,
            maxLines: 12,
            decoration: const InputDecoration(
              hintText: 'یہاں اپنی اسکرپٹ دیکھیں یا تبدیل کریں',
              border: OutlineInputBorder(),
            ),
          ),
          actionButton('آواز سنیں', previewVoice),

          const Divider(height: 32),

          const Text(
            '6. بیک گراؤنڈ میوزک',
            style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
          ),
          actionButton('موبائل سے میوزک منتخب کریں', chooseMusic),
          Text(
            musicFile == null
                ? 'میوزک اختیاری ہے'
                : 'منتخب: ${musicFile!.path.split('/').last}',
          ),

          const Divider(height: 32),

          const Text(
            '7. ویڈیو بنائیں',
            style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
          ),
          actionButton(
            '1080p MP4 ویڈیو تیار کریں',
            createVideo,
            loading: rendering,
          ),

          if (exportedVideo != null) ...[
            const SizedBox(height: 12),
            const Icon(Icons.check_circle, color: Colors.green, size: 36),
            const Text(
              'آپ کی ویڈیو تیار ہے۔',
              textAlign: TextAlign.center,
            ),
            SelectableText(exportedVideo!.path),
          ],

          const SizedBox(height: 20),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Text(
                'اسٹیٹس:\n$status',
                style: const TextStyle(fontSize: 15),
              ),
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            'نوٹ: Gemini اور Pixabay کی مفت استعمال کی حدود لاگو ہوں گی۔ '
            'آواز فون کے نصب شدہ TTS انجن سے بنتی ہے۔ '
            'ویڈیو فون کی اپنی اسٹوریج میں محفوظ ہوتی ہے۔',
            style: TextStyle(color: Colors.grey),
          ),
        ],
      ),
    );
  }
}
