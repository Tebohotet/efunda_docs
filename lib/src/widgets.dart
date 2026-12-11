import 'package:flutter/material.dart';

import 'models.dart';

/// Colour for a status, readable on light and dark themes.
Color docStatusColour(BuildContext context, DocStatus s) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  return switch (s) {
    DocStatus.verified => dark ? Colors.green.shade300 : Colors.green.shade800,
    DocStatus.notNeeded => Colors.grey,
    DocStatus.waiting => dark ? Colors.lightBlue.shade200 : Colors.blue.shade800,
    DocStatus.expiringSoon => dark ? Colors.amber.shade300 : Colors.orange.shade900,
    DocStatus.missing => dark ? Colors.orange.shade300 : Colors.deepOrange.shade800,
    DocStatus.expired || DocStatus.rejected => dark ? Colors.red.shade300 : Colors.red.shade800,
  };
}

IconData docStatusIcon(DocStatus s) => switch (s) {
      DocStatus.verified => Icons.verified_outlined,
      DocStatus.notNeeded => Icons.remove_circle_outline,
      DocStatus.waiting => Icons.hourglass_top,
      DocStatus.expiringSoon => Icons.schedule,
      DocStatus.missing => Icons.upload_file,
      DocStatus.expired => Icons.event_busy,
      DocStatus.rejected => Icons.block,
    };

class DocStatusChip extends StatelessWidget {
  final DocStatus status;
  final String? text;
  const DocStatusChip(this.status, {super.key, this.text});

  @override
  Widget build(BuildContext context) {
    final c = docStatusColour(context, status);
    return Chip(
      visualDensity: VisualDensity.compact,
      avatar: Icon(docStatusIcon(status), size: 16, color: c),
      label: Text(text ?? status.label, style: TextStyle(color: c)),
      side: BorderSide(color: c.withValues(alpha: 0.5)),
    );
  }
}

/// Progress for a set of papers: "3 of 5 in order" with a bar.
class DocProgress extends StatelessWidget {
  final DocSummary summary;
  const DocProgress(this.summary, {super.key});

  @override
  Widget build(BuildContext context) {
    final total = summary.records.length;
    final ok = summary.okCount;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(summary.allOk ? 'All papers in order' : '$ok of $total papers in order'),
      const SizedBox(height: 4),
      LinearProgressIndicator(value: total == 0 ? 1 : ok / total, minHeight: 6, borderRadius: BorderRadius.circular(3)),
    ]);
  }
}

/// One row per paper with its status, and buttons to upload, view, or decide (for checkers).
class DocChecklist extends StatelessWidget {
  final List<DocRecord> records;
  final DateTime today;
  final int warnDays;

  /// Upload (or upload again). Null hides the button, e.g. for checkers.
  final void Function(DocKind kind)? onUpload;

  /// Open the file in the secure viewer. Shown only when a file exists.
  final void Function(DocRecord record)? onView;

  /// Checkers: accept, reject, etc.
  final void Function(DocRecord record)? onDecide;

  /// The paper being uploaded right now, to show a spinner.
  final String? busyKind;

  const DocChecklist({
    super.key,
    required this.records,
    required this.today,
    this.warnDays = 30,
    this.onUpload,
    this.onView,
    this.onDecide,
    this.busyKind,
  });

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      for (final r in records) _row(context, r),
    ]);
  }

  Widget _row(BuildContext context, DocRecord r) {
    final s = r.statusOn(today, warnDays: warnDays);
    final c = docStatusColour(context, s);
    final left = r.daysLeft(today);
    final details = [
      s.label,
      if (r.expires != null) left != null && left < 0 ? 'expired ${r.expires}' : 'until ${r.expires}',
      if (r.file != null) r.file!.name,
      if (r.note != null && r.note!.isNotEmpty) r.note!,
      if (s == DocStatus.missing && r.kind.hint.isNotEmpty) r.kind.hint,
    ].join(' · ');
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(docStatusIcon(s), color: c),
      title: Text(r.kind.label),
      subtitle: Text(details, style: TextStyle(color: c)),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        if (r.file != null && onView != null)
          IconButton(tooltip: 'View in the app', icon: const Icon(Icons.visibility_outlined), onPressed: () => onView!(r)),
        if (onDecide != null && r.file != null)
          IconButton(tooltip: 'Check this paper', icon: const Icon(Icons.fact_check_outlined), onPressed: () => onDecide!(r)),
        if (onUpload != null)
          busyKind == r.kind.id
              ? const Padding(padding: EdgeInsets.all(12), child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)))
              : IconButton(
                  tooltip: r.file == null ? 'Upload' : 'Upload a new copy',
                  icon: Icon(r.file == null ? Icons.upload_file : Icons.restart_alt),
                  onPressed: busyKind == null ? () => onUpload!(r.kind) : null,
                ),
      ]),
    );
  }
}
