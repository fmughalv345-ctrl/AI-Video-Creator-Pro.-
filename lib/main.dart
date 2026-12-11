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
import 'package:webview_flutter/webview_flutter.dart';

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
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'AI Video Creator Pro',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
        useMaterial3: true,
      ),
      home: const CreatorHomePage(),
    );
  }
}

class DialogueLine {
  final String speaker;
  final String text;

  const DialogueLine(this.speaker, this.text);
}

class CreatorHomePage extends StatefulWidget {
  const CreatorHomePage({super.key});

  @override
  State<CreatorHomePage> createState() => _CreatorHomePageState();
}

class _CreatorHomePageState extends State<CreatorHomePage> {
  final FlutterTts tts = FlutterTts();
  final TextEditingController script = TextEditingController();

  File? video;
  bool busy = false;
  bool firebaseReady = false;
  bool avatarReady = false;
  String status = 'گیلری سے ویڈیو منتخب کریں۔';
  String selectedAvatar = 'female';

  List<dynamic> voices = [];
  Map<String, dynamic>? maleVoice;
  Map<String, dynamic>? femaleVoice;

  late final WebViewController web;

  @override
  void initState() {
    super.initState();
    setupAvatar();
    setupServices();
  }

  Future<void> setupAvatar() async {
    const html = '''
<!DOCTYPE html>
<html>
<head>
<meta name="viewport" content="width=device-width, initial-scale=1">
<style>
html,body,#avatar {
  margin:0;width:100%;height:100%;
  overflow:hidden;background:#17152b;
}
</style>
<script type="importmap">
{
 "imports":{
  "three":"https://cdn.jsdelivr.net/npm/three@0.186.0/build/three.module.js",
  "three/examples/jsm/":"https://cdn.jsdelivr.net/npm/three@0.186.0/examples/jsm/",
  "@interviewflowai/talking-avatar":"https://cdn.jsdelivr.net/npm/@interviewflowai/talking-avatar@0.3.0/dist/index.js"
 }
}
</script>
</head>
<body>
<div id="avatar"></div>
<script type="module">
import {TalkingAvatar,AVATARS}
from "@interviewflowai/talking-avatar";

let avatar;
try {
 avatar = new TalkingAvatar({
  container:document.getElementById('avatar'),
  avatarUrl:AVATARS.female
 });
 await avatar.ready;
 window.avatarReady = true;

 window.changeAvatar = async function(type) {
   await avatar.setAvatar(
     type === 'male' ? AVATARS.male : AVATARS.female
   );
 };

 window.playAvatarAudio = async function(encoded) {
   const raw = atob(encoded);
   const bytes = new Uint8Array(raw.length);
   for(let i=0;i<raw.length;i++) bytes[i]=raw.charCodeAt(i);
   const blob = new Blob([bytes],{type:'audio/wav'});
   await avatar.speak(blob);
 };
} catch(e) {
 document.body.innerHTML =
 '<p style="color:white;padding:20px">3D Avatar load error: '+e+'</p>';
}
</script>
</body>
</html>
''';

    web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF17152B))
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) {
            if (mounted) setState(() => avatarReady = true);
          },
        ),
      );

    await web.loadHtmlString(html);
    if (mounted) setState(() {});
  }

  Future<void> setupServices() async {
    try {
      await tts.setSpeechRate(0.48);
      await tts.setPitch(1.0);
      voices = await tts.getVoices;
      chooseVoices();
    } catch (_) {}

    try {
      firebaseReady = Firebase.apps.isNotEmpty;
    } catch (_) {
      firebaseReady = false;
    }

    if (mounted) setState(() {});
  }

  void chooseVoices() {
    for (final raw in voices) {
      if (raw is! Map) continue;
      final v = Map<String, dynamic>.from(raw);
      final name = (v['name'] ?? '').toString().toLowerCase();
      final locale = (v['locale'] ?? '').toString().toLowerCase();

      if (!['ur', 'hi', 'en'].any(locale.startsWith)) continue;

      if (name.contains('female') || name.contains('woman')) {
        femaleVoice ??= v;
      }
      if (name.contains('male') || name.contains('man')) {
        maleVoice ??= v;
      }
    }

    femaleVoice ??= voices.isNotEmpty
        ? Map<String, dynamic>.from(voices.first)
        : null;
    maleVoice ??= femaleVoice;
  }

  @override
  void dispose() {
    script.dispose();
    tts.stop();
    super.dispose();
  }

  void showError(String message) {
    if (!mounted) return;
    setState(() => status = message);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> pickVideo() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.video,
        allowMultiple: false,
      );
      if (result == null || result.files.single.path == null) return;

      setState(() {
        video = File(result.files.single.path!);
        script.clear();
        status = 'ویڈیو منتخب ہوگئی۔';
      });
    } catch (e) {
      showError('ویڈیو منتخب نہیں ہوئی: $e');
    }
  }

  Future<void> makeScript() async {
    if (video == null) {
      showError('پہلے ویڈیو منتخب کریں۔');
      return;
    }
    if (!firebaseReady) {
      showError('Firebase کی سیٹنگز چیک کریں۔');
      return;
    }

    setState(() {
      busy = true;
      status = 'AI کہانی اور مکالمے بنا رہا ہے...';
    });

    try {
      if (await video!.length() > 14 * 1024 * 1024) {
        throw Exception('ویڈیو 14 MB سے بڑی ہے۔');
      }

      final bytes = await video!.readAsBytes();
      final ext = video!.path.split('.').last.toLowerCase();
      final mime = ext == 'mov'
          ? 'video/quicktime'
          : ext == 'webm'
              ? 'video/webm'
              : 'video/mp4';

      final model = FirebaseAI.googleAI().generativeModel(
        model: 'gemini-2.5-flash',
      );

      const prompt = '''
اس ویڈیو کا تجزیہ کریں۔
اردو میں دلچسپ کہانی اور کرداروں کے الگ مکالمے بنائیں۔
صرف نظر آنے والے واقعات کی بنیاد پر کہانی بنائیں۔
ہر مکالمے کا speaker راوی، مرد یا عورت ہو۔
جواب صرف JSON میں دیں:
{"dialogues":[
{"speaker":"مرد","text":"مکالمہ"},
{"speaker":"عورت","text":"مکالمہ"},
{"speaker":"راوی","text":"مکالمہ"}
]}
کم از کم 5 مکالمے بنائیں۔
''';

      final response = await model.generateContent([
        Content.multi([
          InlineDataPart(mime, bytes),
          TextPart(prompt),
        ]),
      ]);

      var output = (response.text ?? '').trim();
      final start = output.indexOf('{');
      final end = output.lastIndexOf('}');
      if (start < 0 || end <= start) {
        throw Exception('AI کا جواب درست نہیں آیا۔');
      }

      final data = jsonDecode(output.substring(start, end + 1));
      final lines = (data['dialogues'] as List)
          .map((e) => DialogueLine(
                (e['speaker'] ?? 'راوی').toString(),
                (e['text'] ?? '').toString(),
              ))
          .toList();

      script.text = lines
          .map((e) => '${e.speaker}: ${e.text}')
          .join('\n\n');

      status = 'کہانی تیار ہوگئی۔';
    } catch (e) {
      showError('کہانی نہیں بنی: $e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  List<DialogueLine> readLines() {
    return script.text
        .split(RegExp(r'\n\s*\n'))
        .where((s) => s.trim().isNotEmpty)
        .map((s) {
          final i = s.indexOf(':');
          if (i < 1) return DialogueLine('راوی', s.trim());
          return DialogueLine(
            s.substring(0, i).trim(),
            s.substring(i + 1).trim(),
          );
        }).toList();
  }

  Future<void> changeAvatar(String type) async {
    selectedAvatar = type;
    await web.runJavaScript(
      "window.changeAvatar('$type')",
    );
    if (mounted) setState(() {});
  }

  Map<String, dynamic>? voiceFor(String speaker) {
    if (speaker.contains('عورت')) return femaleVoice;
    if (speaker.contains('مرد')) return maleVoice;
    return femaleVoice ?? maleVoice;
  }

  Future<void> speakLines() async {
    final lines = readLines();
    if (lines.isEmpty) {
      showError('پہلے کہانی تیار کریں۔');
      return;
    }

    setState(() {
      busy = true;
      status = 'کردار مکالمے بول رہے ہیں...';
    });

    try {
      final dir = await getTemporaryDirectory();

      for (int i = 0; i < lines.length; i++) {
        final line = lines[i];
        final voice = voiceFor(line.speaker);

        await changeAvatar(
          line.speaker.contains('مرد') ? 'male' : 'female',
        );

        if (voice != null) {
          await tts.setVoice({
            'name': voice['name'].toString(),
            'locale': voice['locale'].toString(),
          });
        }

        final audio = File('${dir.path}/dialogue_$i.wav');
        await tts.synthesizeToFile(line.text, audio.path, true);

        if (!await audio.exists() || await audio.length() == 0) {
          throw Exception('آواز کی فائل نہیں بنی۔');
        }

        final encoded = base64Encode(await audio.readAsBytes());
        await web.runJavaScript(
          "window.playAvatarAudio('$encoded')",
        );

        await Future.delayed(
          Duration(milliseconds: line.text.length * 100 + 1800),
        );
      }

      status = 'مکالمے مکمل ہوگئے۔';
    } catch (e) {
      showError('آواز میں مسئلہ: $e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }  Future<void> createVideo() async {
    if (video == null) {
      showError('پہلے ویڈیو منتخب کریں۔');
      return;
    }

    final lines = readLines();
    if (lines.isEmpty) {
      showError('پہلے اسکرپٹ تیار کریں۔');
      return;
    }

    setState(() {
      busy = true;
      status = 'ویڈیو تیار ہو رہی ہے...';
    });

    try {
      final dir = await getTemporaryDirectory();
      final audioFiles = <File>[];

      for (int i = 0; i < lines.length; i++) {
        final line = lines[i];
        final voice = voiceFor(line.speaker);

        if (voice != null) {
          await tts.setVoice({
            'name': voice['name'].toString(),
            'locale': voice['locale'].toString(),
          });
        }

        final audio = File('${dir.path}/part_$i.wav');

        await tts.synthesizeToFile(
          line.text,
          audio.path,
          true,
        );

        if (await audio.exists() && await audio.length() > 0) {
          audioFiles.add(audio);
        }
      }

      if (audioFiles.isEmpty) {
        throw Exception('آواز تیار نہیں ہوئی۔');
      }

      final listFile = File('${dir.path}/audio_list.txt');
      final listContent = audioFiles
          .map((f) => "file '${f.path}'")
          .join('\n');

      await listFile.writeAsString(listContent);

      final mergedAudio = '${dir.path}/merged_audio.wav';
      final output = '${dir.path}/AI_Created_Video.mp4';

      final merge = await FFmpegKit.execute(
        "-f concat -safe 0 -i '${listFile.path}' "
        "-c:a pcm_s16le '$mergedAudio'",
      );

      final mergeCode = await merge.getReturnCode();

      if (!ReturnCode.isSuccess(mergeCode)) {
        throw Exception('آوازیں جوڑی نہیں جا سکیں۔');
      }

      final command =
          "-i '${video!.path}' -i '$mergedAudio' "
          "-map 0:v:0 -map 1:a:0 "
          "-c:v copy -c:a aac -shortest -movflags +faststart "
          "'$output'";

      final session = await FFmpegKit.execute(command);
      final code = await session.getReturnCode();

      if (!ReturnCode.isSuccess(code)) {
        throw Exception('MP4 ویڈیو تیار نہیں ہوئی۔');
      }

      final resultFile = File(output);

      if (!await resultFile.exists()) {
        throw Exception('آؤٹ پٹ فائل نہیں ملی۔');
      }

      await FileSaver.instance.saveToGallery(
  name: 'AI_Created_Video',
  bytes: await resultFile.readAsBytes(),
  fileExtension: 'mp4',
  mimeType: MimeType.custom,
  customMimeType: 'video/mp4',
  album: 'AI Video Creator Pro',
     );

      status = 'ویڈیو محفوظ ہوگئی۔';
    } catch (e) {
      showError('ویڈیو بنانے میں مسئلہ: $e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget actionButton(
    String title,
    IconData icon,
    VoidCallback action,
  ) {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        onPressed: busy ? null : action,
        icon: Icon(icon),
        label: Text(title),
        style: ElevatedButton.styleFrom(
          padding: const EdgeInsets.all(15),
        ),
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
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Container(
              height: 250,
              decoration: BoxDecoration(
                color: const Color(0xFF17152B),
                borderRadius: BorderRadius.circular(16),
              ),
              clipBehavior: Clip.antiAlias,
              child: WebViewWidget(controller: web),
            ),

            const SizedBox(height: 12),

            Row(
              children: [
                Expanded(
                  child: ElevatedButton(
                    onPressed: busy
                        ? null
                        : () => changeAvatar('male'),
                    child: const Text('مرد کردار'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton(
                    onPressed: busy
                        ? null
                        : () => changeAvatar('female'),
                    child: const Text('عورت کردار'),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 15),

            actionButton(
              'گیلری سے ویڈیو منتخب کریں',
              Icons.video_library,
              pickVideo,
            ),

            const SizedBox(height: 10),

            if (video != null)
              Text(
                'منتخب ویڈیو: ${video!.path.split('/').last}',
                textAlign: TextAlign.center,
              ),

            const SizedBox(height: 10),

            actionButton(
              'AI سے کہانی اور مکالمے بنائیں',
              Icons.auto_awesome,
              makeScript,
            ),

            const SizedBox(height: 15),

            const Text(
              'کہانی اور مکالمے',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),

            const SizedBox(height: 8),

            TextField(
              controller: script,
              minLines: 8,
              maxLines: 18,
              decoration: const InputDecoration(
                hintText: 'یہاں کہانی اور مکالمے لکھیں...',
                border: OutlineInputBorder(),
              ),
            ),

            const SizedBox(height: 12),

            actionButton(
              'کرداروں کی آواز اور Lip-sync پری ویو',
              Icons.record_voice_over,
              speakLines,
            ),

            const SizedBox(height: 10),

            actionButton(
              'MP4 ویڈیو بنائیں اور محفوظ کریں',
              Icons.movie_creation,
              createVideo,
            ),

            const SizedBox(height: 20),

            if (busy)
              const Center(
                child: CircularProgressIndicator(),
              ),

            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.deepPurple.withOpacity(0.08),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                'اسٹیٹس: $status',
                textAlign: TextAlign.center,
              ),
            ),

            const SizedBox(height: 20),

            const Text(
              'نوٹ: 3D کردار کا پری ویو انٹرنیٹ سے لوڈ ہوتا ہے۔ '
              'اس MP4 ورژن میں اصل منتخب ویڈیو کے ساتھ نئی آواز شامل ہوتی ہے؛ '
              '3D کردار ابھی MP4 میں ریکارڈ نہیں ہوتے۔',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}
