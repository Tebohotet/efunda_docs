import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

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

/// A button along the bottom of the viewer, e.g. "Verified" or "Not accepted" for the person checking papers.
/// [onPressed] returns true when the viewer should close (the decision was saved).
class SecureDocAction {
  final String label;
  final IconData icon;
  final Future<bool> Function(BuildContext context) onPressed;

  /// The main action is shown as a filled button.
  final bool primary;
  const SecureDocAction(this.label, this.icon, this.onPressed, {this.primary = false});
}

/// Opens a paper inside the app. There is no download, share or print button, the file is never saved on the
/// device, and every page shows [watermark] (for example the viewer's email and the time), so a photo of the
/// screen shows who leaked it. [actions] put buttons such as Verified / Not accepted under the paper.
Future<void> openSecureDoc(
  BuildContext context, {
  required String title,
  required DocLoader load,
  required String watermark,
  String? details,
  List<SecureDocAction> actions = const [],
}) =>
    Navigator.of(context).push(MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => SecureDocViewer(title: title, load: load, watermark: watermark, details: details, actions: actions),
    ));

class SecureDocViewer extends StatefulWidget {
  final String title;
  final DocLoader load;
  final String watermark;

  /// One line under the title, e.g. "Driver: Limpho · expires 2027-12-11".
  final String? details;
  final List<SecureDocAction> actions;
  const SecureDocViewer({super.key, required this.title, required this.load, required this.watermark, this.details, this.actions = const []});

  @override
  State<SecureDocViewer> createState() => _SecureDocViewerState();
}

class _SecureDocViewerState extends State<SecureDocViewer> {
  late Future<DocBytes> doc = widget.load();
  int turns = 0; // photos from phones are often sideways
  bool busy = false;

  Future<void> _run(SecureDocAction a) async {
    setState(() => busy = true);
    try {
      final close = await a.onPressed(context);
      if (close && mounted) Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(widget.title),
          if (widget.details != null) Text(widget.details!, style: Theme.of(context).textTheme.bodySmall),
        ]),
        actions: [
          IconButton(tooltip: 'Turn', icon: const Icon(Icons.rotate_right), onPressed: () => setState(() => turns = (turns + 1) % 4)),
        ],
      ),
      bottomNavigationBar: widget.actions.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Wrap(alignment: WrapAlignment.end, spacing: 8, runSpacing: 8, children: [
                  for (final a in widget.actions)
                    a.primary
                        ? FilledButton.icon(onPressed: busy ? null : () => _run(a), icon: Icon(a.icon), label: Text(a.label))
                        : OutlinedButton.icon(onPressed: busy ? null : () => _run(a), icon: Icon(a.icon), label: Text(a.label)),
                ]),
              ),
            ),
      body: FutureBuilder<DocBytes>(
        future: doc,
        builder: (context, snap) {
          if (snap.hasError) return _Problem('${snap.error}', onRetry: () => setState(() => doc = widget.load()));
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final d = snap.data!;
          return Stack(fit: StackFit.expand, children: [
            Container(color: Colors.grey.shade800),
            d.isPdf
                ? _PdfPages(d.bytes, turns: turns)
                : InteractiveViewer(
                    maxScale: 8,
                    child: Center(child: RotatedBox(quarterTurns: turns, child: Image.memory(d.bytes, fit: BoxFit.contain, gaplessPlayback: true))),
                  ),
            IgnorePointer(child: CustomPaint(painter: WatermarkPainter(widget.watermark))),
          ]);
        },
      ),
    );
  }
}

class _Problem extends StatelessWidget {
  final String text;
  final VoidCallback? onRetry;
  const _Problem(this.text, {this.onRetry});

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(text.replaceFirst('Exception: ', ''), textAlign: TextAlign.center, style: const TextStyle(color: Colors.white)),
            if (onRetry != null) ...[
              const SizedBox(height: 12),
              OutlinedButton(onPressed: onRetry, child: const Text('Try again')),
            ],
          ]),
        ),
      );
}

/// Draws each PDF page to a picture (pdfium) and shows them one under the other. Tap a page to zoom.
/// Drawing the pages ourselves shows a clear message if a page cannot be drawn, instead of a blank page.
class _PdfPages extends StatefulWidget {
  final Uint8List bytes;
  final int turns;
  const _PdfPages(this.bytes, {required this.turns});

  @override
  State<_PdfPages> createState() => _PdfPagesState();
}

class _PdfPagesState extends State<_PdfPages> {
  static const maxPages = 30;
  final pages = <ui.Image>[];
  int total = 0;
  String? error;
  bool done = false;
  bool disposed = false;

  @override
  void initState() {
    super.initState();
    _draw();
  }

  Future<void> _draw() async {
    PdfDocument? doc;
    try {
      await pdfrxFlutterInitialize();
      doc = await PdfDocument.openData(Uint8List.fromList(widget.bytes), sourceName: 'secure-${identityHashCode(this)}');
      total = doc.pages.length;
      for (final page in doc.pages.take(maxPages)) {
        // About 200 dpi, at most 2400 pixels wide: sharp enough to read small print on an ID.
        final scale = math.min(200 / 72, 2400 / page.width);
        final w = (page.width * scale).round(), h = (page.height * scale).round();
        final img = await page.render(width: w, height: h, fullWidth: w.toDouble(), fullHeight: h.toDouble(), backgroundColor: 0xffffffff);
        if (img == null) throw Exception('Page ${page.pageNumber} could not be drawn.');
        final picture = await img.createImage();
        img.dispose();
        if (disposed) {
          picture.dispose();
          return;
        }
        setState(() => pages.add(picture));
      }
    } catch (e) {
      if (!disposed) setState(() => error = 'This PDF could not be shown here ($e). Ask for a photo or a new scan of the paper.');
    } finally {
      await doc?.dispose();
      if (!disposed) setState(() => done = true);
    }
  }

  @override
  void dispose() {
    disposed = true;
    for (final p in pages) {
      p.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (pages.isEmpty && error != null) return _Problem(error!);
    if (pages.isEmpty) return const Center(child: CircularProgressIndicator());
    return ListView(padding: const EdgeInsets.all(12), children: [
      for (var i = 0; i < pages.length; i++)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: GestureDetector(
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => Scaffold(
                appBar: AppBar(title: Text('Page ${i + 1} of $total')),
                body: Container(
                  color: Colors.grey.shade800,
                  child: InteractiveViewer(maxScale: 8, child: Center(child: RotatedBox(quarterTurns: widget.turns, child: RawImage(image: pages[i])))),
                ),
              ),
            )),
            child: Center(
              child: RotatedBox(
                quarterTurns: widget.turns,
                child: Container(
                  decoration: const BoxDecoration(color: Colors.white, boxShadow: [BoxShadow(blurRadius: 6, color: Colors.black45)]),
                  child: RawImage(image: pages[i], fit: BoxFit.contain),
                ),
              ),
            ),
          ),
        ),
      if (!done) const Center(child: Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator())),
      if (error != null) _Problem(error!),
      if (done && total > maxPages)
        Text('Showing the first $maxPages of $total pages.', textAlign: TextAlign.center, style: const TextStyle(color: Colors.white)),
    ]);
  }
}

/// Repeats a faint diagonal line of text over the whole area.
class WatermarkPainter extends CustomPainter {
  final String text;
  final Color color;
  WatermarkPainter(this.text, {this.color = const Color(0x40888888)});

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
