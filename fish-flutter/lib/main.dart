import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'classifier.dart';

void main() => runApp(const FishCareApp());

const _teal = Color(0xFF00897B);

class FishCareApp extends StatelessWidget {
  const FishCareApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'FishCare',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorSchemeSeed: _teal,
          useMaterial3: true,
          scaffoldBackgroundColor: const Color(0xFFF3F8F7),
        ),
        home: const HomePage(),
      );
}

/// App logo drawn in code (matches assets/logo/logo.svg).
class LogoMark extends StatelessWidget {
  final double size;
  const LogoMark({super.key, this.size = 40});
  @override
  Widget build(BuildContext context) => SizedBox(width: size, height: size, child: CustomPaint(painter: _LogoPainter()));
}

class _LogoPainter extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    c.save();
    c.scale(s.width / 1024);
    final bg = RRect.fromRectAndRadius(const Rect.fromLTWH(0, 0, 1024, 1024), const Radius.circular(224));
    c.drawRRect(
        bg,
        Paint()
          ..shader = const LinearGradient(colors: [Color(0xFF26A69A), Color(0xFF00695C)], begin: Alignment.topLeft, end: Alignment.bottomRight)
              .createShader(const Rect.fromLTWH(0, 0, 1024, 1024)));
    final white = Paint()..color = Colors.white;
    final tail = Path()
      ..moveTo(700, 512)
      ..lineTo(860, 380)
      ..quadraticBezierTo(885, 362, 885, 395)
      ..lineTo(885, 629)
      ..quadraticBezierTo(885, 662, 860, 644)
      ..close();
    c.drawPath(tail, white);
    c.drawOval(const Rect.fromLTRB(200, 345, 740, 695), white);
    c.drawCircle(const Offset(340, 478), 30, Paint()..color = const Color(0xFF00695C));
    c.drawCircle(const Offset(720, 318), 100, Paint()..color = const Color(0xFFFF7043));
    c.drawCircle(const Offset(720, 318), 100, Paint()..color = Colors.white..style = PaintingStyle.stroke..strokeWidth = 22);
    final plus = Paint()..color = Colors.white..strokeWidth = 30..strokeCap = StrokeCap.round;
    c.drawLine(const Offset(720, 268), const Offset(720, 368), plus);
    c.drawLine(const Offset(670, 318), const Offset(770, 318), plus);
    c.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final _clf = FishClassifier();
  final _picker = ImagePicker();
  File? _file;
  Prediction? _pred;
  bool _busy = false, _ready = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _clf.load().then((_) => setState(() => _ready = true)).catchError((e) => setState(() => _error = '$e'));
  }

  Future<void> _pick(ImageSource src) async {
    final x = await _picker.pickImage(source: src, maxWidth: 2048);
    if (x == null) return;
    setState(() { _file = File(x.path); _pred = null; _busy = true; _error = null; });
    try {
      final p = await _clf.classify(_file!);
      setState(() => _pred = p);
    } catch (e) {
      setState(() => _error = '$e');
    } finally {
      setState(() => _busy = false);
    }
  }

  String _pretty(String s) {
    final t = s.replaceAll('_', ' ').trim();
    return t.isEmpty ? t : t[0].toUpperCase() + t.substring(1);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = _ready && !_busy;
    return Scaffold(
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 24), children: [
          Row(children: [
            const LogoMark(size: 48),
            const SizedBox(width: 12),
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('FishCare', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800, color: const Color(0xFF00695C))),
              Text('Fish disease check', style: Theme.of(context).textTheme.bodySmall),
            ]),
          ]),
          const SizedBox(height: 20),
          _preview(context),
          const SizedBox(height: 16),
          Row(children: [
            Expanded(child: FilledButton.icon(
              style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
              onPressed: enabled ? () => _pick(ImageSource.camera) : null,
              icon: const Icon(Icons.photo_camera), label: const Text('Camera'))),
            const SizedBox(width: 12),
            Expanded(child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
              onPressed: enabled ? () => _pick(ImageSource.gallery) : null,
              icon: const Icon(Icons.photo_library), label: const Text('Gallery'))),
          ]),
          const SizedBox(height: 16),
          if (_error != null) _banner(Icons.error_outline, _error!, Colors.red),
          if (_pred != null) _result(context, _pred!),
          const SizedBox(height: 12),
          const Text('Screening aid only, not a veterinary diagnosis.', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: Colors.black54)),
        ]),
      ),
    );
  }

  Widget _preview(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: Container(
        height: 280,
        color: Colors.white,
        child: Stack(fit: StackFit.expand, children: [
          if (_file != null)
            Image.file(_file!, fit: BoxFit.cover)
          else
            Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(Icons.set_meal, size: 64, color: _teal.withOpacity(.5)),
              const SizedBox(height: 8),
              const Text('Take or choose a photo of your fish', style: TextStyle(color: Colors.black54)),
              const SizedBox(height: 4),
              const Text('Whole fish, daylight, gills and marks visible', style: TextStyle(fontSize: 12, color: Colors.black45)),
            ]),
          if (_busy)
            Container(color: Colors.black45, child: const Center(child: CircularProgressIndicator(color: Colors.white))),
        ]),
      ),
    );
  }

  Widget _banner(IconData icon, String text, MaterialColor color) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: color.shade50, borderRadius: BorderRadius.circular(16), border: Border.all(color: color.shade200)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, color: color.shade700),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: TextStyle(color: color.shade900))),
        ]),
      );

  Widget _result(BuildContext context, Prediction p) {
    final t = Theme.of(context).textTheme;
    if (p.status == PredStatus.notRecognised) {
      return _banner(
        Icons.warning_amber_rounded,
        'This doesn\'t look like a fish or condition this app was trained on. '
        'Make sure the photo shows a whole fish, close up, in good light, and try again.',
        Colors.orange,
      );
    }
    final ok = p.status == PredStatus.ok;
    return Column(children: [
      if (!ok)
        _banner(Icons.info_outline, 'Not sure about this one. Retake a clearer photo. The guesses below may be wrong.', Colors.amber),
      Card(
        elevation: 0,
        color: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(ok ? 'Result' : 'Possible match', style: t.labelMedium?.copyWith(color: Colors.black54)),
            const SizedBox(height: 4),
            Text(_pretty(p.label), style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text('Confidence ${(p.confidence * 100).toStringAsFixed(1)}%'),
            const SizedBox(height: 16),
            for (final e in p.top(3)) ...[
              Row(children: [
                Expanded(child: Text(_pretty(e.key))),
                Text('${(e.value * 100).toStringAsFixed(0)}%'),
              ]),
              const SizedBox(height: 4),
              ClipRRect(borderRadius: BorderRadius.circular(6), child: LinearProgressIndicator(value: e.value, minHeight: 8)),
              const SizedBox(height: 10),
            ],
          ]),
        ),
      ),
    ]);
  }
}
