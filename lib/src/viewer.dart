import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';

/// A file's bytes, fetched by the app from its own server (which checks who may see it and logs the view).
class DocBytes {
  final Uint8List bytes;
  final String contentType;
  final String name;
  const DocBytes(this.bytes, this.contentType, this.name);
  bool get isPdf => contentType == 'application/pdf';
}

typedef DocLoader = Future<DocBytes> Function();

/// Opens a paper inside the app. There is no download, share or print button, the file is never saved on the
/// device, and every page shows [watermark] (for example the viewer's email and the time), so a photo of the
/// screen shows who leaked it.
Future<void> openSecureDoc(BuildContext context, {required String title, required DocLoader load, required String watermark}) =>
    Navigator.of(context).push(MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => SecureDocViewer(title: title, load: load, watermark: watermark),
    ));

class SecureDocViewer extends StatefulWidget {
  final String title;
  final DocLoader load;
  final String watermark;
  const SecureDocViewer({super.key, required this.title, required this.load, required this.watermark});

  @override
  State<SecureDocViewer> createState() => _SecureDocViewerState();
}

class _SecureDocViewerState extends State<SecureDocViewer> {
  late Future<DocBytes> doc = widget.load();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: FutureBuilder<DocBytes>(
        future: doc,
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text('${snap.error}'.replaceFirst('Exception: ', ''), textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  OutlinedButton(onPressed: () => setState(() => doc = widget.load()), child: const Text('Try again')),
                ]),
              ),
            );
          }
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final d = snap.data!;
          return Stack(fit: StackFit.expand, children: [
            d.isPdf
                ? PdfViewer.data(
                    d.bytes,
                    sourceName: 'secure-${identityHashCode(d)}',
                    // No selecting or copying text out of an ID or licence.
                    params: const PdfViewerParams(textSelectionParams: PdfTextSelectionParams(enabled: false)),
                  )
                : InteractiveViewer(maxScale: 6, child: Center(child: Image.memory(d.bytes, fit: BoxFit.contain, gaplessPlayback: true))),
            IgnorePointer(child: CustomPaint(painter: WatermarkPainter(widget.watermark))),
          ]);
        },
      ),
    );
  }
}

/// Repeats a faint diagonal line of text over the whole area.
class WatermarkPainter extends CustomPainter {
  final String text;
  final Color color;
  WatermarkPainter(this.text, {this.color = const Color(0x33888888)});

  @override
  void paint(Canvas canvas, Size size) {
    if (text.isEmpty) return;
    final tp = TextPainter(
      text: TextSpan(text: text, style: TextStyle(color: color, fontSize: 16, fontWeight: FontWeight.w600)),
      textDirection: TextDirection.ltr,
    )..layout();
    final stepX = tp.width + 60, stepY = tp.height + 70;
    final r = math.sqrt(size.width * size.width + size.height * size.height);
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.rotate(-math.pi / 6);
    var row = 0;
    for (var y = -r; y < r; y += stepY, row++) {
      for (var x = -r + (row.isOdd ? stepX / 2 : 0); x < r; x += stepX) {
        tp.paint(canvas, Offset(x, y));
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(WatermarkPainter old) => old.text != text || old.color != color;
}
