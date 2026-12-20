import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/services.dart' show rootBundle;
import 'package:image/image.dart' as img;
import 'package:tflite_flutter/tflite_flutter.dart';

/// Must equal --imgsz used in training.
const int kInputSize = 384;

/// Below this top-1 probability the result is shown as "not sure".
const double kMinConfidence = 0.60;

/// Below these, the photo is probably NOT something the model was trained on.
/// Tune using a few photos of non-fish things (hands, tables, cats, ...).
const double kUnknownConfidence = 0.45;
const double kUnknownEntropy = 0.65; // 0 = certain, 1 = totally undecided
const double kUnknownMargin = 0.15; // gap between best and 2nd best

enum PredStatus { ok, uncertain, notRecognised }

class Prediction {
  final String label;
  final double confidence;
  final List<double> probs;
  final List<String> labels;
  final double entropy;
  final PredStatus status;
  Prediction(this.label, this.confidence, this.probs, this.labels, this.entropy, this.status);

  bool get uncertain => status != PredStatus.ok;

  /// Top [n] (label, probability) pairs, best first.
  List<MapEntry<String, double>> top(int n) {
    final idx = List.generate(probs.length, (i) => i)..sort((a, b) => probs[b].compareTo(probs[a]));
    return idx.take(n).map((i) => MapEntry(labels[i], probs[i])).toList();
  }
}

class FishClassifier {
  late Interpreter _interp;
  late List<String> _labels;

  Future<void> load() async {
    _interp = await Interpreter.fromAsset('assets/models/fish.tflite');
    _labels = (await rootBundle.loadString('assets/models/labels.txt'))
        .split('\n')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
  }

  Float32List _prep(img.Image src) {
    final s = math.min(kInputSize / src.width, kInputSize / src.height);
    final nw = (src.width * s).round(), nh = (src.height * s).round();
    final resized = img.copyResize(src, width: nw, height: nh, interpolation: img.Interpolation.linear);
    final canvas = img.Image(width: kInputSize, height: kInputSize);
    img.fill(canvas, color: img.ColorRgb8(0, 0, 0));
    img.compositeImage(canvas, resized, dstX: (kInputSize - nw) ~/ 2, dstY: (kInputSize - nh) ~/ 2);
    final out = Float32List(kInputSize * kInputSize * 3);
    var i = 0;
    for (final p in canvas) {
      out[i++] = p.r.toDouble();
      out[i++] = p.g.toDouble();
      out[i++] = p.b.toDouble();
    }
    return out;
  }

  /// Makes sure the numbers are probabilities (adds softmax if the model returns logits).
  List<double> _normalise(List<double> v) {
    final sum = v.fold<double>(0, (a, b) => a + b);
    if (v.every((x) => x >= 0 && x <= 1) && (sum - 1).abs() < 0.05) return v;
    final m = v.reduce(math.max);
    final e = v.map((x) => math.exp(x - m)).toList();
    final s = e.fold<double>(0, (a, b) => a + b);
    return e.map((x) => x / s).toList();
  }

  Future<Prediction> classify(File file) async {
    final decoded = img.decodeImage(await file.readAsBytes());
    if (decoded == null) throw Exception('Cannot decode image');
    final oriented = img.bakeOrientation(decoded);
    final input = _prep(oriented).reshape([1, kInputSize, kInputSize, 3]);
    final output = List.filled(_labels.length, 0.0).reshape([1, _labels.length]);
    _interp.run(input, output);
    final probs = _normalise((output[0] as List).map((e) => (e as num).toDouble()).toList());

    var best = 0;
    for (var i = 1; i < probs.length; i++) {
      if (probs[i] > probs[best]) best = i;
    }
    final sorted = [...probs]..sort((a, b) => b.compareTo(a));
    final margin = sorted.length > 1 ? sorted[0] - sorted[1] : 1.0;
    var h = 0.0;
    for (final p in probs) {
      if (p > 1e-9) h -= p * math.log(p);
    }
    final entropy = probs.length > 1 ? h / math.log(probs.length) : 0.0;

    final conf = probs[best];
    final PredStatus status;
    if (conf < kUnknownConfidence || entropy > kUnknownEntropy || margin < kUnknownMargin) {
      status = PredStatus.notRecognised;
    } else if (conf < kMinConfidence) {
      status = PredStatus.uncertain;
    } else {
      status = PredStatus.ok;
    }
    return Prediction(_labels[best], conf, probs, _labels, entropy, status);
  }
}
