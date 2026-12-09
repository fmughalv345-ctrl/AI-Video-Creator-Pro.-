import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

void main() => runApp(const CreatorApp());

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
  PlatformFile? selected;
  VideoPlayerController? controller;
  String status = 'اپنی ویڈیو منتخب کریں، پھر Analyze دبائیں۔';
  String analysis = '';
  bool analyzing = false;

  Future<void> chooseVideo() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.video,
      withData: false,
    );
    if (result == null || result.files.isEmpty) return;
    final file = result.files.single;
    if (file.path == null) {
      setState(() => status = 'اس فائل تک رسائی نہیں ہو سکی۔ دوسری ویڈیو منتخب کریں۔');
      return;
    }
    await controller?.dispose();
    final next = VideoPlayerController.file(File(file.path!));
    await next.initialize();
    setState(() {
      selected = file;
      controller = next;
      analysis = '';
      status = 'ویڈیو منتخب ہو گئی۔ اب Auto Analyze دبائیں۔';
    });
  }

  String formatBytes(int bytes) {
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  Future<void> analyze() async {
    if (selected == null || controller == null) {
      setState(() => status = 'پہلے ویڈیو منتخب کریں۔');
      return;
    }
    setState(() {
      analyzing = true;
      status = 'ویڈیو کی بنیادی معلومات پڑھی جا رہی ہیں...';
    });
    await Future.delayed(const Duration(milliseconds: 700));
    final size = controller!.value.size;
    final duration = controller!.value.duration;
    final mins = duration.inMinutes;
    final secs = duration.inSeconds % 60;
    final ram = ProcessInfo.currentRss; // Current app memory, not total device RAM.
    final report = '''
فائل: ${selected!.name}
سائز: ${formatBytes(selected!.size)}
دورانیہ: ${mins}:${secs.toString().padLeft(2, '0')}
ویڈیو فریم: ${size.width.toInt()} × ${size.height.toInt()}
موبائل ایپ کی موجودہ میموری: ${formatBytes(ram)}

ابتدائی تجویز:
• منتخب ویڈیو کے دورانیے کے قریب نئی ویڈیو کا منصوبہ بنایا جا سکتا ہے۔
• 1080p Export صرف اسی صورت میں منتخب ہوگا جب اصل فائل، موبائل کی صلاحیت اور اسٹوریج اجازت دیں۔
• زبان کی شناخت، مکمل منظر بہ منظر AI تجزیہ، نئی اسکرپٹ، AI وائس اور نئی فوٹیج بنانے کے لیے اگلے مرحلے میں مقامی AI ماڈیول درکار ہوگا۔

اہم: یہ ابتدائی ورژن صرف ویڈیو کی بنیادی معلومات پڑھتا ہے؛ یہ ابھی AI سے نئی ویڈیو نہیں بناتا۔ کسی دوسرے کی ویڈیو کے بجائے اپنی یا اجازت یافتہ فوٹیج استعمال کریں۔
''';
    setState(() {
      analysis = report;
      analyzing = false;
      status = 'بنیادی تجزیہ مکمل ہو گیا۔';
    });
  }

  @override
  void dispose() {
    controller?.dispose();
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
                  const Icon(Icons.video_library_outlined, size: 54),
                  const SizedBox(height: 10),
                  const Text('Android Video Analyzer',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  const Text('1080p ہدف • متعدد زبانیں • خودکار بنیادی جانچ',
                      textAlign: TextAlign.center),
                  const SizedBox(height: 18),
                  FilledButton.icon(
                    onPressed: chooseVideo,
                    icon: const Icon(Icons.upload_file),
                    label: const Text('ویڈیو منتخب کریں'),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: analyzing ? null : analyze,
                    icon: analyzing
                        ? const SizedBox(width: 18, height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.auto_awesome),
                    label: Text(analyzing ? 'تجزیہ جاری ہے...' : 'Auto Analyze'),
                  ),
                ],
              ),
            ),
          ),
          if (c != null && c.value.isInitialized) ...[
            const SizedBox(height: 14),
            AspectRatio(
              aspectRatio: c.value.aspectRatio,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: VideoPlayer(c),
              ),
            ),
            TextButton.icon(
              onPressed: () => setState(() =>
                  c.value.isPlaying ? c.pause() : c.play()),
              icon: Icon(c.value.isPlaying ? Icons.pause : Icons.play_arrow),
              label: Text(c.value.isPlaying ? 'Pause' : 'Play'),
            ),
          ],
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Status', style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  Text(status),
                  if (selected != null) ...[
                    const Divider(),
                    Text('منتخب فائل: ${selected!.name}',
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                  ],
                ],
              ),
            ),
          ),
          if (analysis.isNotEmpty) ...[
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: SelectableText(analysis),
              ),
            ),
          ],
          const SizedBox(height: 16),
          const Text(
            'یہ Starter Build ہے، مکمل AI video generator نہیں۔ اگلے مرحلے میں مفت مقامی ماڈلز، زبان کی شناخت، اسکرپٹ اور وائس ماڈیول شامل ہوں گے۔',
            style: TextStyle(color: Colors.black54, fontSize: 12),
          ),
        ],
      ),
    );
  }
}
