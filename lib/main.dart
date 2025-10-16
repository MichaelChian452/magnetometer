import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:sensors_plus/sensors_plus.dart';

void main() {
  runApp(const MagnetometerApp());
}

class MagnetometerApp extends StatelessWidget {
  const MagnetometerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Magnetometer Demo',
      theme: ThemeData(
        primarySwatch: Colors.indigo,
      ),
      home: const MagnetometerHomePage(),
      debugShowCheckedModeBanner: false,
    );
  }
}

class MagnetometerHomePage extends StatefulWidget {
  const MagnetometerHomePage({super.key});

  @override
  State<MagnetometerHomePage> createState() => _MagnetometerHomePageState();
}

class _MagnetometerHomePageState extends State<MagnetometerHomePage> {
  // Last raw sensor values
  double _x = 0, _y = 0, _z = 0;

  // rolling list of magnitudes for sparkline
  final List<double> _magnitudes = [];
  static const int maxSamples = 120;

  StreamSubscription<MagnetometerEvent>? _magSub;

  // smoothing (optional)
  double _alpha = 0.15;
  double? _smoothedX, _smoothedY, _smoothedZ;

  @override
  void initState() {
    super.initState();
    _startMagnetometer();
  }

  void _startMagnetometer() {
    // cancel any existing subscription
    _magSub?.cancel();

    _magSub = magnetometerEvents.listen((MagnetometerEvent event) {
      // event.x, event.y, event.z are in microtesla (μT) on many devices; treat as floats
      final rawX = event.x;
      final rawY = event.y;
      final rawZ = event.z;

      // simple exponential smoothing to make the display less jittery (optional)
      _smoothedX = (_smoothedX == null) ? rawX : (_alpha * rawX + (1 - _alpha) * _smoothedX!);
      _smoothedY = (_smoothedY == null) ? rawY : (_alpha * rawY + (1 - _alpha) * _smoothedY!);
      _smoothedZ = (_smoothedZ == null) ? rawZ : (_alpha * rawZ + (1 - _alpha) * _smoothedZ!);

      final displayX = _smoothedX!;
      final displayY = _smoothedY!;
      final displayZ = _smoothedZ!;

      final magnitude = math.sqrt(displayX * displayX + displayY * displayY + displayZ * displayZ);

      setState(() {
        _x = displayX;
        _y = displayY;
        _z = displayZ;

        _magnitudes.add(magnitude);
        if (_magnitudes.length > maxSamples) {
          _magnitudes.removeAt(0);
        }
      });
    }, onError: (err) {
      debugPrint('Magnetometer error: $err');
    });
  }

  @override
  void dispose() {
    _magSub?.cancel();
    super.dispose();
  }

  String _fmt(double v) => v.toStringAsFixed(2);

  @override
  Widget build(BuildContext context) {
    final latestMagnitude = _magnitudes.isNotEmpty ? _magnitudes.last : 0.0;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Magnetic Field (Magnetometer)'),
        actions: [
          IconButton(
            tooltip: 'Reset smoothing & history',
            icon: const Icon(Icons.refresh),
            onPressed: () {
              setState(() {
                _magnitudes.clear();
                _smoothedX = _smoothedY = _smoothedZ = null;
              });
            },
          )
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(12.0),
        child: Column(
          children: [
            // numeric readouts
            Card(
              elevation: 3,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _buildAxisColumn('X', _fmt(_x)),
                    _buildAxisColumn('Y', _fmt(_y)),
                    _buildAxisColumn('Z', _fmt(_z)),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        const Text('Magnitude', style: TextStyle(fontSize: 12)),
                        const SizedBox(height: 6),
                        Text('${_fmt(latestMagnitude)} μT',
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                      ],
                    )
                  ],
                ),
              ),
            ),

            const SizedBox(height: 12),

            // Sparkline graph card
            Card(
              elevation: 3,
              child: SizedBox(
                height: 150,
                child: Padding(
                  padding: const EdgeInsets.all(12.0),
                  child: _magnitudes.isEmpty
                      ? Center(
                    child: Text(
                      'Waiting for magnetometer data…\n(Use a physical device with a magnetometer)',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.grey[700]),
                    ),
                  )
                      : CustomPaint(
                    painter: SparklinePainter(List<double>.from(_magnitudes)),
                    child: Container(),
                  ),
                ),
              ),
            ),

            const SizedBox(height: 12),

            // simple explanation and guidance
            Expanded(
              child: SingleChildScrollView(
                child: Text(
                  'Notes:\n'
                      '- Values are typically in microtesla (μT) on many devices. Earth\'s magnetic field magnitude near the surface is ~25–65 μT depending on location.\n'
                      '- Readings can be noisy and depend on device orientation and nearby ferromagnetic materials.\n'
                      '- If you need a compass heading, you must fuse magnetometer + accelerometer (device orientation) to get azimuth.\n\n'
                      'Tip: move the phone around and watch how the magnitude and vector change.',
                  style: TextStyle(color: Colors.grey[800]),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAxisColumn(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 12, color: Colors.black54)),
        const SizedBox(height: 6),
        Text(value, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
      ],
    );
  }
}

/// Paints a simple sparkline for the given samples.
/// This is intentionally minimal and avoids extra dependencies.
class SparklinePainter extends CustomPainter {
  final List<double> samples;
  SparklinePainter(this.samples);

  @override
  void paint(Canvas canvas, Size size) {
    final paintLine = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;

    final paintFill = Paint()
      ..style = PaintingStyle.fill
      ..color = paintLine.color.withOpacity(0.06);

    // choose color based on magnitude: stronger -> more saturated
    paintLine.color = Colors.indigo;

    final w = size.width;
    final h = size.height;

    if (samples.isEmpty) return;

    // find min/max
    double minv = samples.reduce(math.min);
    double maxv = samples.reduce(math.max);
    if (minv == maxv) {
      // avoid divide by zero — make a tiny range
      minv -= 1;
      maxv += 1;
    }

    final path = Path();
    for (int i = 0; i < samples.length; i++) {
      final x = (i / (samples.length - 1)) * w;
      final norm = (samples[i] - minv) / (maxv - minv);
      final y = h - norm * h;
      if (i == 0) path.moveTo(x, y);
      else path.lineTo(x, y);
    }

    // draw fill under the line
    final fillPath = Path.from(path)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(fillPath, paintFill);

    // draw line
    canvas.drawPath(path, paintLine);

    // draw min/max labels
    final textPainter = TextPainter(
      text: TextSpan(
          text: '${minv.toStringAsFixed(1)}',
          style: const TextStyle(fontSize: 10, color: Colors.black54)),
      textDirection: TextDirection.ltr,
    );
    textPainter.layout();
    textPainter.paint(canvas, Offset(4, h - textPainter.height - 2));

    final textPainter2 = TextPainter(
      text: TextSpan(
          text: '${maxv.toStringAsFixed(1)}',
          style: const TextStyle(fontSize: 10, color: Colors.black54)),
      textDirection: TextDirection.ltr,
    );
    textPainter2.layout();
    textPainter2.paint(canvas, Offset(4, 2));
  }

  @override
  bool shouldRepaint(covariant SparklinePainter oldDelegate) {
    // repaint whenever samples change (list equality check is cheapish here)
    return oldDelegate.samples != samples;
  }
}
