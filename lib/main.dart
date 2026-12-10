import 'dart:async';
import 'dart:convert';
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
  try {
    await Firebase.initializeApp();
  } catch (_) {}
  runApp(const VideoCreatorApp());
}

class VideoCreatorApp extends StatelessWidget {
  const VideoCreatorApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'AI Video Creator Pro',
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
          useMaterial3: true,
        ),
        home: const CreatorHomePage(),
      );
}

class DialogueLine {
  final String speaker;
  final String text;
  const DialogueLine({required this.speaker, required this.text});

  factory DialogueLine.fromJson(Map<String, dynamic> json) => DialogueLine(
        speaker: (json['speaker'] ?? 'راوی').toString(),
        text: (json['text'] ?? '').toString(),
      );
}

class CreatorHomePage extends StatefulWidget {
  const CreatorHomePage({super.key});
  @override
  State<CreatorHomePage> createState() => _CreatorHomePageState();
}

class _CreatorHomePageState extends State<CreatorHomePage> {
  final FlutterTts _tts = FlutterTts();
  final TextEditingController _scriptController = TextEditingController();

  File? _selectedVideo;
  List<dynamic> _availableVoices = [];
  Map<String, dynamic>? _maleVoice;
  Map<String, dynamic>? _femaleVoice;
  Map<String, dynamic>? _narratorVoice;

  bool _busy = false;
  bool _firebaseReady = false;
  String _status = 'سب سے پہلے گیلری سے ویڈیو منتخب کریں۔';

  @override
  void initState() {
    super.initState();
    _initializeServices();
  }

  Future<void> _initializeServices() async {
    try {
      await _tts.setSpeechRate(0.48);
      await _tts.setPitch(1.0);
      await _tts.setVolume(1.0);
      final voices = await _tts.getVoices;
      if (voices is List) {
        _availableVoices = voices;
        _chooseDefaultVoices();
      }
    } catch (_) {}
    try {
      _firebaseReady = Firebase.apps.isNotEmpty;
    } catch (_) {
      _firebaseReady = false;
    }
    if (mounted) setState(() {});
  }

  void _chooseDefaultVoices() {
    Map<String, dynamic>? findVoice(List<String> languageStarts, List<String> genderWords) {
      for (final raw in _availableVoices) {
        if (raw is! Map) continue;
        final voice = Map<String, dynamic>.from(raw);
        final locale = (voice['locale'] ?? '').toString().toLowerCase();
        final name = (voice['name'] ?? '').toString().toLowerCase();
        if (languageStarts.any((prefix) => locale.startsWith(prefix)) &&
            (genderWords.isEmpty || genderWords.any((word) => name.contains(word)))) {
          return voice;
        }
      }
      for (final raw in _availableVoices) {
        if (raw is Map) {
          final voice = Map<String, dynamic>.from(raw);
          final locale = (voice['locale'] ?? '').toString().toLowerCase();
          if (languageStarts.any((prefix) => locale.startsWith(prefix))) return voice;
        }
      }
      return null;
    }

    _maleVoice = findVoice(['ur', 'hi', 'en'], ['male', 'man']);
    _femaleVoice = findVoice(['ur', 'hi', 'en'], ['female', 'woman']);
    _narratorVoice = _femaleVoice ?? _maleVoice;
  }

  @override
  void dispose() {
    _scriptController.dispose();
    _tts.stop();
    super.dispose();
  }

  Future<void> _pickVideo() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.video,
        allowMultiple: false,
        withData: false,
      );
      if (result == null || result.files.single.path == null) return;
      setState(() {
        _selectedVideo = File(result.files.single.path!);
        _scriptController.clear();
        _status = 'ویڈیو منتخب ہوگئی۔ اب کہانی تیار کریں۔';
      });
    } catch (e) {
      _showError('ویڈیو منتخب نہیں ہو سکی: $e');
    }
  }

  Future<void> _makeScript() async {
    if (_selectedVideo == null) {
      _showError('پہلے گیلری سے ویڈیو منتخب کریں۔');
      return;
    }
    if (!_firebaseReady) {
      _showError('Firebase تیار نہیں۔ Firebase کی Android سیٹنگز چیک کریں۔');
      return;
    }

    setState(() {
      _busy = true;
      _status = 'AI ویڈیو کا تجزیہ کرکے مکالمے تیار کر رہا ہے...';
    });

    try {
      if (await _selectedVideo!.length() > 14 * 1024 * 1024) {
        throw Exception('ویڈیو 14 MB سے بڑی ہے۔ براہِ کرم چھوٹی ویڈیو منتخب کریں۔');
      }
      final bytes = await _selectedVideo!.readAsBytes();
      final extension = _selectedVideo!.path.split('.').last.toLowerCase();
      final mimeType = extension == 'mov'
          ? 'video/quicktime'
          : extension == 'webm'
              ? 'video/webm'
              : 'video/mp4';

      final model = FirebaseAI.googleAI().generativeModel(model: 'gemini-2.5-flash');
      const prompt = '''
اس ویڈیو کو دیکھ کر اردو میں ایک مختصر مگر دلچسپ کہانی لکھیں۔
صرف ویڈیو میں نظر آنے والے واقعات بیان کریں، کوئی نیا واقعہ یا کردار اپنی طرف سے نہ گھڑیں۔
کہانی کو الگ الگ مکالموں میں تقسیم کریں۔ کردار دستیاب نہ ہوں تو راوی استعمال کریں۔
ہر مکالمے کے لیے speaker ان میں سے ایک رکھیں: "راوی"، "مرد"، "عورت" یا "کردار 1"۔
جواب صرف درست JSON میں دیں، اس فارمیٹ میں:
{"dialogues":[{"speaker":"راوی","text":"یہاں مکالمہ"}]}
کم از کم 5 اور زیادہ سے زیادہ 18 مکالمے بنائیں۔ ہر مکالمہ مختصر اور بول چال کی اردو میں ہو۔
''';

      final response = await model.generateContent([
        Content.multi([InlineDataPart(mimeType, bytes), TextPart(prompt)]),
      ]);
      final jsonText = _extractJson(response.text ?? '');
      final decoded = jsonDecode(jsonText) as Map<String, dynamic>;
      final list = decoded['dialogues'] as List<dynamic>? ?? [];
      final lines = list
          .whereType<Map>()
          .map((item) => DialogueLine.fromJson(Map<String, dynamic>.from(item)))
          .where((line) => line.text.trim().isNotEmpty)
          .toList();

      if (lines.isEmpty) throw Exception('AI نے مکالمے تیار نہیں کیے۔ دوبارہ کوشش کریں۔');
      setState(() {
        _scriptController.text = lines
            .map((line) => '${line.speaker}: ${line.text}')
            .join('\n\n');
        _status = 'کہانی تیار ہوگئی۔ آپ مکالموں میں ترمیم بھی کر سکتے ہیں۔';
      });
    } catch (e) {
      _showError('اسکرپٹ تیار نہیں ہو سکا: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _extractJson(String value) {
    var text = value.trim();
    if (text.startsWith('```')) {
      text = text.replaceFirst(RegExp(r'^```(?:json)?\s*'), '');
      text = text.replaceFirst(RegExp(r'\s*```$'), '');
    }
    final start = text.indexOf('{');
    final end = text.lastIndexOf('}');
    if (start >= 0 && end > start) return text.substring(start, end + 1);
    return text;
  }

  List<DialogueLine> _readEditedDialogues() {
    final result = <DialogueLine>[];
    for (final block in _scriptController.text.split(RegExp(r'\n\s*\n'))) {
      final line = block.trim();
      if (line.isEmpty) continue;
      final colon = line.indexOf(':');
      if (colon > 0) {
        result.add(DialogueLine(
          speaker: line.substring(0, colon).trim(),
          text: line.substring(colon + 1).trim(),
        ));
      } else {
        result.add(DialogueLine(speaker: 'راوی', text: line));
      }
    }
    return result;
  }

  Map<String, dynamic>? _voiceFor(String speaker) {
    final value = speaker.toLowerCase();
    if (value.contains('عورت') || value.contains('female')) {
      return _femaleVoice ?? _narratorVoice;
    }
    if (value.contains('مرد') || value.contains('male')) {
      return _maleVoice ?? _narratorVoice;
    }
    return _narratorVoice ?? _femaleVoice ?? _maleVoice;
  }

  Future<void> _speakDialogues() async {
    final lines = _readEditedDialogues();
    if (lines.isEmpty) {
      _showError('پہلے کہانی تیار کریں یا مکالمے لکھیں۔');
      return;
    }
    setState(() {
      _busy = true;
      _status = 'کرداروں کے مکالمے سنائے جا رہے ہیں...';
    });
    try {
      for (final line in lines) {
        final voice = _voiceFor(line.speaker);
        if (voice != null) {
          await _tts.setVoice({
            'name': voice['name'].toString(),
            'locale': voice['locale'].toString(),
          });
        }
        await _tts.speak('${line.speaker}۔ ${line.text}');
        await Future<void>.delayed(const Duration(milliseconds: 1800));
      }
      if (mounted) setState(() => _status = 'مکالمے سنانے مکمل ہوگئے۔');
    } catch (e) {
      _showError('آواز چلانے میں مسئلہ: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _previewVoice(String speaker) async {
    try {
      final voice = _voiceFor(speaker);
      if (voice != null) {
        await _tts.setVoice({
          'name': voice['name'].toString(),
          'locale': voice['locale'].toString(),
        });
      }
      await _tts.speak('السلام علیکم، یہ $speaker کی آواز کا نمونہ ہے۔');
    } catch (e) {
      _showError('آواز کا نمونہ نہیں چل سکا: $e');
    }
  }

  Future<void> _createVideo() async {
    if (_selectedVideo == null) {
      _showError('پہلے ویڈیو منتخب کریں۔');
      return;
    }
    final lines = _readEditedDialogues();
    if (lines.isEmpty) {
      _showError('پہلے کہانی اور مکالمے تیار کریں۔');
      return;
    }

    setState(() {
      _busy = true;
      _status = 'ویڈیو تیار کی جا رہی ہے...';
    });

    try {
      final directory = await getTemporaryDirectory();
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final audioFile = File('${directory.path}/ai_dialogue_$stamp.wav');
      final outputFile = File('${directory.path}/ai_video_$stamp.mp4');
      final fullText = lines.map((line) => '${line.speaker}۔ ${line.text}').join('۔ ');

      final selectedVoice = _narratorVoice ?? _femaleVoice ?? _maleVoice;
      if (selectedVoice != null) {
        await _tts.setVoice({
          'name': selectedVoice['name'].toString(),
          'locale': selectedVoice['locale'].toString(),
        });
      }

      await _tts.synthesizeToFile(fullText, audioFile.path, true);
      if (!await audioFile.exists() || await audioFile.length() == 0) {
        throw Exception('فون آڈیو فائل نہیں بنا سکا۔ فون کی Text-to-speech زبان انسٹال کریں۔');
      }

      final videoPath = _selectedVideo!.path.replaceAll('"', r'\"');
      final audioPath = audioFile.path.replaceAll('"', r'\"');
      final outPath = outputFile.path.replaceAll('"', r'\"');
      final command = '-y -i "$videoPath" -i "$audioPath" '
          '-map 0:v:0 -map 1:a:0 -c:v libx264 -preset veryfast '
          '-pix_fmt yuv420p -c:a aac -b:a 192k -shortest "$outPath"';

      final session = await FFmpegKit.execute(command);
      final returnCode = await session.getReturnCode();
      if (!ReturnCode.isSuccess(returnCode) || !await outputFile.exists()) {
        throw Exception('ویڈیو رینڈر نہیں ہوئی۔ براہِ کرم دوبارہ کوشش کریں۔');
      }

      final savedPath = await FileSaver.instance.saveFile(
        name: 'AI_Video_$stamp',
        file: await outputFile.readAsBytes(),
        mimeType: MimeType.mp4Video,
      );
      if (mounted) {
        setState(() => _status = 'ویڈیو تیار اور محفوظ ہوگئی: $savedPath');
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('ویڈیو تیار اور محفوظ ہوگئی۔')),
        );
      }
    } catch (e) {
      _showError('ویڈیو نہیں بن سکی: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    setState(() => _status = message);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 5)),
    );
  }

  Widget _actionButton({
    required String text,
    required IconData icon,
    required VoidCallback? onPressed,
    bool filled = false,
  }) {
    return SizedBox(
      width: double.infinity,
      child: filled
          ? FilledButton.icon(
              onPressed: _busy ? null : onPressed,
              icon: Icon(icon),
              label: Text(text),
            )
          : OutlinedButton.icon(
              onPressed: _busy ? null : onPressed,
              icon: Icon(icon),
              label: Text(text),
            ),
    );
  }

  Widget _voiceCard(String title, String speaker, Map<String, dynamic>? voice) {
    final name = voice == null
        ? 'فون کی ڈیفالٹ آواز'
        : '${voice['name'] ?? 'آواز'} (${voice['locale'] ?? ''})';
    return Card(
      child: ListTile(
        leading: const Icon(Icons.record_voice_over),
        title: Text(title),
        subtitle: Text(name, maxLines: 2, overflow: TextOverflow.ellipsis),
        trailing: IconButton(
          tooltip: 'آواز سنیں',
          onPressed: _busy ? null : () => _previewVoice(speaker),
          icon: const Icon(Icons.play_circle_outline),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('AI Video Creator Pro'), centerTitle: true),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              color: Theme.of(context).colorScheme.primaryContainer,
              child: const Padding(
                padding: EdgeInsets.all(14),
                child: Text(
                  'اپنی ویڈیو منتخب کریں، AI سے کہانی اور الگ الگ کرداروں کے مکالمے بنوائیں، پھر آواز کے ساتھ ویڈیو تیار کریں۔',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
            const SizedBox(height: 12),
            _actionButton(
              text: 'گیلری سے ویڈیو منتخب کریں',
              icon: Icons.video_library,
              onPressed: _pickVideo,
              filled: true,
            ),
            if (_selectedVideo != null)
              ListTile(
                leading: const Icon(Icons.movie),
                title: Text(
                  _selectedVideo!.path.split(Platform.pathSeparator).last,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: const Text('منتخب ویڈیو'),
              ),
            const SizedBox(height: 8),
            _actionButton(
              text: 'AI سے کہانی اور مکالمے تیار کریں',
              icon: Icons.auto_awesome,
              onPressed: _makeScript,
              filled: true,
            ),
            const SizedBox(height: 16),
            const Text(
              'کہانی اور مکالمے (آپ خود بھی ترمیم کر سکتے ہیں)',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _scriptController,
              minLines: 8,
              maxLines: 18,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                hintText: 'راوی: کہانی یہاں آئے گی۔\n\nمرد: اپنا مکالمہ یہاں لکھیں۔\n\nعورت: اپنا مکالمہ یہاں لکھیں۔',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'کرداروں کی آوازیں',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
            _voiceCard('راوی کی آواز', 'راوی', _narratorVoice),
            _voiceCard('مرد کردار کی آواز', 'مرد', _maleVoice),
            _voiceCard('عورت کردار کی آواز', 'عورت', _femaleVoice),
            const SizedBox(height: 8),
            _actionButton(
              text: 'تمام مکالمے سنیں',
              icon: Icons.headphones,
              onPressed: _speakDialogues,
            ),
            const SizedBox(height: 8),
            _actionButton(
              text: 'ویڈیو تیار کریں اور محفوظ کریں',
              icon: Icons.video_file,
              onPressed: _createVideo,
              filled: true,
            ),
            const SizedBox(height: 16),
            if (_busy) const LinearProgressIndicator(),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.info_outline),
                    const SizedBox(width: 10),
                    Expanded(child: Text(_status)),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'اہم وضاحت: یہ ورژن اصل منتخب ویڈیو پر مکالموں کی آواز لگاتا ہے۔ یہ ابھی نئے AI مناظر یا حقیقی ہونٹوں کی حرکت (Lip-sync) پیدا نہیں کرتا۔ فون میں دستیاب آوازیں اور زبانیں Android کی Text-to-speech سہولت پر منحصر ہیں۔',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }
}
