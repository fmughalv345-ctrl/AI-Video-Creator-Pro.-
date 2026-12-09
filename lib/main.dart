
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:file_saver/file_saver.dart';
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
  Widget build(BuildContext context) => MaterialApp(
        title: 'AI Video Creator Pro',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF4657D8)),
          useMaterial3: true,
        ),
        home: const HomePage(),
      );
}

class StockAsset {
  final int id;
  final String kind;
  final String url;
  StockAsset(this.id, this.kind, this.url);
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

  final Map<String, String> languages = const {
    'English': 'en-US',
    'اردو': 'ur-PK',
    'हिन्दी': 'hi-IN',
    'العربية': 'ar-SA',
  };

  String language = 'English';
  String videoSource = 'gallery';
  String scriptSource = 'analysis';
  String searchKind = 'video';
  String status = 'اپنا کام شروع کریں۔';

  File? analysisVideo;
  File? selectedVisual;
  File? musicFile;
  File? exportedVideo;
  List<StockAsset> stockAssets = [];

  bool analyzing = false;
  bool searching = false;
  bool downloading = false;
  bool rendering = false;
  bool speaking = false;

  @override
  void initState() {
    super.initState();
    _setupTts();
    loadSettings();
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
        if (mounted) setState(() {
          speaking = false;
          status = 'TTS مسئلہ: $message';
        });
      });
    } catch (_) {}
  }

  Future<void> loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted) apiController.text = prefs.getString('pixabay_api_key') ?? '';
  }

  Future<void> saveSettings() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('pixabay_api_key', apiController.text.trim());
    if (mounted) setState(() => status = 'Pixabay API Key محفوظ ہوگئی۔');
  }

  Future<File?> pickFile(FileType type, String message) async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: type,
        allowMultiple: false,
        withData: false,
      );
      if (result == null || result.files.single.path == null) return null;
      final file = File(result.files.single.path!);
      if (!await file.exists()) throw Exception('فائل دستیاب نہیں۔');
      if (mounted) setState(() => status = message);
      return file;
    } catch (e) {
      if (mounted) setState(() => status = 'فائل منتخب کرنے میں مسئلہ: $e');
      return null;
    }
  }

  Future<void> chooseAnalysisVideo() async {
    final f = await pickFile(FileType.video, 'تجزیے کے لیے ویڈیو منتخب ہوگئی۔');
    if (f != null && mounted) setState(() => analysisVideo = f);
  }

  Future<void> chooseGalleryVisual() async {
    final f = await pickFile(FileType.media, 'Gallery کی تصویر یا ویڈیو منتخب ہوگئی۔');
    if (f != null && mounted) setState(() => selectedVisual = f);
  }

  Future<void> chooseMusic() async {
    final f = await pickFile(FileType.audio, 'بیک گراؤنڈ میوزک منتخب ہوگیا۔');
    if (f != null && mounted) setState(() => musicFile = f);
  }

  Future<void> searchPixabay() async {
    final key = apiController.text.trim();
    final query = searchController.text.trim();
    if (key.isEmpty) {
      setState(() => status = 'AI Source کے لیے Pixabay API Key درج کریں۔ Gallery کے لیے Key ضروری نہیں۔');
      return;
    }
    if (query.isEmpty) {
      setState(() => status = 'تلاش کا موضوع لکھیں۔');
      return;
    }

    setState(() {
      searching = true;
      stockAssets.clear();
      status = 'Pixabay پر تلاش ہو رہی ہے۔۔۔';
    });

    try {
      final isVideo = searchKind == 'video';
      final uri = Uri.https('pixabay.com', isVideo ? '/api/videos/' : '/api/', {
        'key': key,
        'q': query,
        'safesearch': 'true',
        'per_page': '12',
        if (!isVideo) 'image_type': 'photo',
      });
      final response = await http.get(uri).timeout(const Duration(seconds: 30));
      if (response.statusCode != 200) throw Exception('Pixabay error: ${response.statusCode}');
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final hits = (data['hits'] as List?) ?? [];
      final results = <StockAsset>[];

      for (final raw in hits) {
        final hit = raw as Map<String, dynamic>;
        if (isVideo) {
          final videos = hit['videos'] as Map<String, dynamic>?;
          final item = videos?['medium'] ?? videos?['small'] ?? videos?['tiny'];
          if (item != null && item['url'] != null) {
            results.add(StockAsset(hit['id'] as int, 'video', item['url'] as String));
          }
        } else {
          final url = hit['largeImageURL'] ?? hit['webformatURL'];
          if (url != null) results.add(StockAsset(hit['id'] as int, 'image', url as String));
        }
      }
      if (mounted) setState(() {
        stockAssets = results;
        status = results.isEmpty ? 'کوئی نتیجہ نہیں ملا۔' : '${results.length} نتائج مل گئے۔';
      });
    } catch (e) {
      if (mounted) setState(() => status = 'تلاش میں مسئلہ: $e');
    } finally {
      if (mounted) setState(() => searching = false);
    }
  }

  Future<void> downloadStock(StockAsset asset) async {
    setState(() {
      downloading = true;
      status = 'فوٹیج ڈاؤن لوڈ ہو رہی ہے۔۔۔';
    });
    try {
      final response = await http.get(Uri.parse(asset.url)).timeout(const Duration(seconds: 90));
      if (response.statusCode != 200) throw Exception('Download failed: ${response.statusCode}');
      final dir = await getApplicationDocumentsDirectory();
      final ext = asset.kind == 'image' ? 'jpg' : 'mp4';
      final file = File('${dir.path}/pixabay_${asset.id}.$ext');
      await file.writeAsBytes(response.bodyBytes, flush: true);
      if (mounted) setState(() {
        selectedVisual = file;
        videoSource = 'ai';
        status = 'Pixabay فوٹیج منتخب ہوگئی۔';
      });
    } catch (e) {
      if (mounted) setState(() => status = 'ڈاؤن لوڈ میں مسئلہ: $e');
    } finally {
      if (mounted) setState(() => downloading = false);
    }
  }

  Future<void> analyzeVideo() async {
    if (analysisVideo == null) {
      setState(() => status = 'پہلے تجزیے کے لیے Gallery سے ویڈیو منتخب کریں۔');
      return;
    }
    if (analyzing) return;
    setState(() {
      analyzing = true;
      scriptController.clear();
      status = 'Gemini ویڈیو کا تجزیہ کر رہا ہے۔۔۔';
    });
    try {
      if (await analysisVideo!.length() > 14 * 1024 * 1024) {
        throw Exception('تجزیے کے لیے ویڈیو 14 MB سے چھوٹی رکھیں۔');
      }
      final bytes = await analysisVideo!.readAsBytes();
      final p = analysisVideo!.path.toLowerCase();
      final mime = p.endsWith('.mov')
          ? 'video/quicktime'
          : p.endsWith('.webm')
              ? 'video/webm'
              : 'video/mp4';

      final model = FirebaseAI.googleAI().generativeModel(model: 'gemini-3.5-flash-lite');
      final prompt = '''
Analyze this video and write a completely original voice-over narration.
Selected language: $language
Do not copy the original narration or dialogue. Make a fresh, engaging narration
of about 60 to 90 seconds. Return only narration text, no headings or notes.
''';
      final response = await model.generateContent([
        Content.multi([TextPart(prompt), InlineDataPart(mime, bytes)]),
      ]).timeout(const Duration(seconds: 120));
      final generated = response.text?.trim() ?? '';
      if (generated.isEmpty) throw Exception('Gemini نے اسکرپٹ نہیں بنایا۔');
      if (mounted) setState(() {
        scriptController.text = generated;
        scriptSource = 'analysis';
        status = 'ویڈیو کا تجزیہ مکمل، اسکرپٹ تیار ہے۔';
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
      setState(() => status = 'پہلے اسکرپٹ لکھیں یا تیار کروائیں۔');
      return;
    }
    try {
      await tts.stop();
      await tts.setLanguage(languages[language]!);
      await tts.setSpeechRate(0.48);
      await tts.speak(text);
      if (mounted) setState(() => status = 'اسکرپٹ کی آواز چلائی جا رہی ہے۔');
    } catch (e) {
      if (mounted) setState(() => status = 'آواز سنانے میں مسئلہ: $e');
    }
  }

  String quotePath(String path) => '"${path.replaceAll('"', r'\"')}"';

  Future<File> makeVoiceFile(String narration, String path) async {
    await tts.stop();
    await tts.setLanguage(languages[language]!);
    await tts.setSpeechRate(0.48);
    await tts.setVolume(1.0);
    await tts.awaitSynthCompletion(true);

    final file = File(path);
    if (await file.exists()) await file.delete();

    final result = await tts.synthesizeToFile(narration, path, true);
    if (result == false) throw Exception('TTS انجن نے آڈیو فائل بنانے سے انکار کیا۔');

    int lastSize = -1;
    int stable = 0;
    for (int i = 0; i < 40; i++) {
      await Future.delayed(const Duration(milliseconds: 500));
      if (await file.exists()) {
        final size = await file.length();
        if (size > 1000 && size == lastSize) {
          stable++;
          if (stable >= 3) return file;
        } else {
          stable = 0;
        }
        lastSize = size;
      }
    }
    if (!await file.exists() || await file.length() <= 1000) {
      throw Exception('TTS فائل نہیں بنی۔ فون میں Text-to-Speech settings سے منتخب زبان کی آواز انسٹال کریں، پھر دوبارہ کوشش کریں۔');
    }
    return file;
  }

  Future<void> createVideo() async {
    if (rendering) return;
    final narration = scriptController.text.trim();
    if (narration.isEmpty) {
      setState(() => status = 'پہلے اسکرپٹ لکھیں یا AI سے تیار کروائیں۔');
      return;
    }
    if (selectedVisual == null) {
      setState(() => status = videoSource == 'ai'
          ? 'AI Source میں Pixabay سے فوٹیج تلاش کرکے منتخب کریں۔'
          : 'Gallery سے تصویر یا ویڈیو منتخب کریں۔');
      return;
    }

    setState(() {
      rendering = true;
      exportedVideo = null;
      status = 'وائس اوور اور ویڈیو تیار ہو رہی ہے۔۔۔';
    });
    try {
      final dir = await getExternalStorageDirectory();
      if (dir == null) throw Exception('فون کی اسٹوریج دستیاب نہیں۔');
      final folder = Directory('${dir.path}/AI-Video-Creator-Pro');
      await folder.create(recursive: true);
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final audioPath = '${folder.path}/voice_$stamp.wav';
      final outputPath = '${folder.path}/video_$stamp.mp4';

      final audio = await makeVoiceFile(narration, audioPath);
      final p = selectedVisual!.path.toLowerCase();
      final isImage = p.endsWith('.jpg') || p.endsWith('.jpeg') ||
          p.endsWith('.png') || p.endsWith('.webp');

      final cmd = StringBuffer();
      if (isImage) {
        cmd.write('-loop 1 -framerate 30 -i ${quotePath(selectedVisual!.path)} ');
      } else {
        cmd.write('-stream_loop -1 -i ${quotePath(selectedVisual!.path)} ');
      }
      cmd.write('-i ${quotePath(audio.path)} ');

      if (musicFile != null) {
        cmd.write('-stream_loop -1 -i ${quotePath(musicFile!.path)} ');
        cmd.write(
          '-filter_complex "[1:a]volume=1.0[narr];[2:a]volume=0.15[music];'
          '[narr][music]amix=inputs=2:duration=first:dropout_transition=2[aout]" '
          '-map 0:v -map "[aout]" ',
        );
      } else {
        cmd.write('-map 0:v -map 1:a ');
      }
      cmd.write(
        '-vf "scale=1920:1080:force_original_aspect_ratio=decrease,'
        'pad=1920:1080:(ow-iw)/2:(oh-ih)/2,setsar=1" '
        '-r 30 -c:v mpeg4 -q:v 3 -pix_fmt yuv420p '
        '-c:a aac -b:a 192k -shortest -movflags +faststart ${quotePath(outputPath)}',
      );

      final session = await FFmpegKit.execute(cmd.toString());
      final code = await session.getReturnCode();
      if (!ReturnCode.isSuccess(code)) {
        final logs = await session.getLogs();
        final details = logs.map((x) => x.getMessage()).whereType<String>().join('\n');
        throw Exception('FFmpeg ویڈیو نہیں بنا سکا: $details');
      }
      final output = File(outputPath);
      if (!await output.exists() || await output.length() == 0) {
        throw Exception('MP4 فائل نہیں بنی۔');
      try {
  await FileSaver.instance.saveToGallery(
    name: 'AI_Video_$stamp',
    file: output,
    fileExtension: 'mp4',
    mimeType: MimeType.mp4,
    album: 'AI Video Creator Pro',
  );
  if (mounted) {
    setState(() => status = 'ویڈیو Gallery میں محفوظ ہوگئی!');
  }
} catch (e) {
  if (mounted) {
    setState(() => status = 'ویڈیو بنی، مگر Gallery میں محفوظ نہیں ہوئی: $e');
  }
}
      }
      if (mounted) setState(() {
        exportedVideo = output;
        status = 'ویڈیو کامیابی سے تیار ہوگئی!';
      });
    } catch (e) {
      if (mounted) setState(() => status = 'ویڈیو بنانے میں مسئلہ: $e');
    } finally {
      if (mounted) setState(() => rendering = false);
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

  Widget button(String label, VoidCallback? onPressed, {bool loading = false}) {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        onPressed: loading ? null : onPressed,
        icon: loading
            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
            : const Icon(Icons.play_arrow),
        label: Text(label),
      ),
    );
  }

  Widget heading(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(text, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('AI Video Creator Pro'), centerTitle: true),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          heading('1. Pixabay Settings (اختیاری)'),
          TextField(
            controller: apiController,
            obscureText: true,
            decoration: const InputDecoration(
              labelText: 'Pixabay API Key — صرف AI Source کے لیے',
              border: OutlineInputBorder(),
            ),
          ),
          button('API Key محفوظ کریں', saveSettings),
          const Divider(height: 32),

          heading('2. Video Source منتخب کریں'),
          RadioListTile<String>(
            contentPadding: EdgeInsets.zero,
            title: const Text('AI Source — انٹرنیٹ سے فوٹیج'),
            subtitle: const Text('Pixabay سے تصاویر یا ویڈیوز تلاش کریں'),
            value: 'ai',
            groupValue: videoSource,
            onChanged: (v) => setState(() {
              videoSource = v!;
              selectedVisual = null;
              stockAssets.clear();
            }),
          ),
          RadioListTile<String>(
            contentPadding: EdgeInsets.zero,
            title: const Text('Gallery — موبائل سے فوٹیج'),
            subtitle: const Text('اپنی Gallery سے تصویر یا ویڈیو منتخب کریں'),
            value: 'gallery',
            groupValue: videoSource,
            onChanged: (v) => setState(() {
              videoSource = v!;
              selectedVisual = null;
              stockAssets.clear();
            }),
          ),
          if (videoSource == 'ai') ...[
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'video', label: Text('ویڈیوز'), icon: Icon(Icons.video_library)),
                ButtonSegment(value: 'image', label: Text('تصاویر'), icon: Icon(Icons.image)),
              ],
              selected: {searchKind},
              onSelectionChanged: (v) => setState(() {
                searchKind = v.first;
                stockAssets.clear();
              }),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: searchController,
              decoration: const InputDecoration(
                labelText: 'موضوع لکھیں، مثلاً Nature, News, Technology',
                border: OutlineInputBorder(),
              ),
            ),
            button('انٹرنیٹ پر تلاش کریں', searchPixabay, loading: searching),
            if (stockAssets.isNotEmpty)
              ...stockAssets.map((asset) => Card(
                    child: ListTile(
                      leading: Icon(asset.kind == 'image' ? Icons.image : Icons.video_file),
                      title: Text('Pixabay ${asset.kind == 'image' ? 'Image' : 'Video'} ${asset.id}'),
                      subtitle: const Text('منتخب کرنے کے لیے Download دبائیں'),
                      trailing: IconButton(
                        icon: const Icon(Icons.download),
                        onPressed: downloading ? null : () => downloadStock(asset),
                      ),
                    ),
                  )),
            if (downloading) const LinearProgressIndicator(),
          ] else ...[
            button('Gallery سے تصویر یا ویڈیو منتخب کریں', chooseGalleryVisual),
          ],
          if (selectedVisual != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('منتخب فوٹیج: ${selectedVisual!.path.split('/').last}'),
            ),

          const Divider(height: 32),
          heading('3. Script Source منتخب کریں'),
          RadioListTile<String>(
            contentPadding: EdgeInsets.zero,
            title: const Text('AI Analysis — ویڈیو کا تجزیہ کرکے اسکرپٹ'),
            subtitle: const Text('Gallery سے ویڈیو منتخب کریں، Gemini اسکرپٹ بنائے گا'),
            value: 'analysis',
            groupValue: scriptSource,
            onChanged: (v) => setState(() {
              scriptSource = v!;
              scriptController.clear();
            }),
          ),
          RadioListTile<String>(
            contentPadding: EdgeInsets.zero,
            title: const Text('Manual Script — اپنی اسکرپٹ خود لکھیں'),
            subtitle: const Text('بغیر تجزیے کے اپنی تحریر سے ویڈیو بنائیں'),
            value: 'manual',
            groupValue: scriptSource,
            onChanged: (v) => setState(() {
              scriptSource = v!;
              scriptController.clear();
            }),
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            value: language,
            decoration: const InputDecoration(labelText: 'ویڈیو کی زبان', border: OutlineInputBorder()),
            items: languages.keys.map((n) => DropdownMenuItem(value: n, child: Text(n))).toList(),
            onChanged: (v) {
              if (v != null) setState(() => language = v);
            },
          ),
          if (scriptSource == 'analysis') ...[
            const SizedBox(height: 10),
            button('تجزیے کے لیے Gallery سے ویڈیو منتخب کریں', chooseAnalysisVideo),
            if (analysisVideo != null)
              Text('تجزیے کی ویڈیو: ${analysisVideo!.path.split('/').last}'),
            button('Gemini سے تجزیہ اور اسکرپٹ بنائیں', analyzeVideo, loading: analyzing),
          ],
          const Divider(height: 32),

          heading('4. وائس اوور اسکرپٹ'),
          TextField(
            controller: scriptController,
            minLines: 5,
            maxLines: 12,
            decoration: const InputDecoration(
              hintText: 'AI اسکرپٹ یہاں آئے گی، یا اپنی اسکرپٹ لکھیں/پیسٹ کریں',
              border: OutlineInputBorder(),
            ),
          ),
          button('آواز سنیں', previewVoice, loading: speaking),
          const Divider(height: 32),

          heading('5. Background Music'),
          button('موبائل سے میوزک منتخب کریں', chooseMusic),
          Text(musicFile == null ? 'میوزک اختیاری ہے' : 'منتخب: ${musicFile!.path.split('/').last}'),
          const Divider(height: 32),

          heading('6. ویڈیو بنائیں'),
          button('1080p MP4 ویڈیو تیار کریں', createVideo, loading: rendering),
          if (exportedVideo != null) ...[
            const SizedBox(height: 12),
            const Icon(Icons.check_circle, color: Colors.green, size: 36),
            const Text('آپ کی ویڈیو تیار ہے۔', textAlign: TextAlign.center),
            SelectableText(exportedVideo!.path),
          ],
          const SizedBox(height: 20),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Text('اسٹیٹس:\n$status', style: const TextStyle(fontSize: 15)),
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            'نوٹ: AI Analysis کے لیے Firebase AI اور انٹرنیٹ ضروری ہیں۔ AI Source کے لیے Pixabay API Key درکار ہے۔ Gallery اور Manual Script کے لیے Pixabay Key یا Gemini ضروری نہیں۔ چاروں زبانوں کی آواز فون کے TTS انجن میں دستیاب ہونے پر کام کرے گی۔',
            style: TextStyle(color: Colors.grey),
          ),
        ],
      ),
    );
  }
}
