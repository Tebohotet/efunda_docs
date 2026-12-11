// What a paper is, where it stands, and what is still missing. Pure Dart: no Firebase, so it is easy to test
// and any app (Ilapha, DocSign, HR) can use it with its own storage.

/// One kind of paper an app asks for, such as a driver's licence or a roadworthy certificate.
class DocKind {
  final String id;
  final String label;

  /// True when the paper has an expiry date that must be captured when it is verified.
  final bool expires;

  /// One line telling the person what to upload.
  final String hint;

  const DocKind(this.id, this.label, {this.expires = false, this.hint = ''});
}

/// Where a paper stands, as people see it.
enum DocStatus {
  /// Nothing uploaded yet.
  missing,

  /// Uploaded, waiting for someone to check it.
  waiting,

  /// Checked and accepted.
  verified,

  /// Accepted, but it expires soon (see [DocRecord.statusOn] warnDays).
  expiringSoon,

  /// The expiry date has passed.
  expired,

  /// Not accepted (see the note for why).
  rejected,

  /// Not needed for this person or vehicle.
  notNeeded,
}

extension DocStatusText on DocStatus {
  String get label => switch (this) {
        DocStatus.missing => 'Missing',
        DocStatus.waiting => 'Waiting for a check',
        DocStatus.verified => 'Verified',
        DocStatus.expiringSoon => 'Expires soon',
        DocStatus.expired => 'Expired',
        DocStatus.rejected => 'Not accepted',
        DocStatus.notNeeded => 'Not needed',
      };

  /// True when this paper does not stop the person or vehicle from working.
  bool get isOk => this == DocStatus.verified || this == DocStatus.expiringSoon || this == DocStatus.notNeeded;

  /// True when someone must act: upload, upload again or renew.
  bool get needsAction => this == DocStatus.missing || this == DocStatus.expired || this == DocStatus.rejected;
}

/// The uploaded file behind a paper. The path is only meaningful to the app's own storage.
class DocFile {
  final String path;
  final String name;
  final String contentType;
  final DateTime? uploadedAt;
  const DocFile({required this.path, required this.name, this.contentType = '', this.uploadedAt});

  bool get isPdf => contentType == 'application/pdf' || name.toLowerCase().endsWith('.pdf');

  static DocFile? fromMap(Object? m) {
    if (m is! Map || m['path'] is! String) return null;
    final at = m['at'];
    return DocFile(
      path: m['path'] as String,
      name: '${m['name'] ?? ''}',
      contentType: '${m['type'] ?? ''}',
      // Firestore Timestamp, DateTime or milliseconds; anything else is left out.
      uploadedAt: at is DateTime ? at : at is int ? DateTime.fromMillisecondsSinceEpoch(at) : _toDate(at),
    );
  }

  static DateTime? _toDate(Object? at) {
    try {
      return (at as dynamic)?.toDate() as DateTime?;
    } catch (_) {
      return null;
    }
  }
}

/// One paper for one person or vehicle.
class DocRecord {
  final DocKind kind;

  /// What was stored: missing, pending, verified, rejected, expired or not_needed.
  final String stored;

  /// Expiry date as YYYY-MM-DD, if it has one.
  final String? expires;

  /// Why it was not accepted, or another note from the checker.
  final String? note;
  final DocFile? file;

  const DocRecord({required this.kind, this.stored = 'missing', this.expires, this.note, this.file});

  /// Builds a record from the usual maps on a person's or vehicle's document:
  /// checks {kind: status}, checkExpires {kind: date}, checkNotes {kind: text}, docs {kind: {path, name, type, at}}.
  factory DocRecord.fromMaps(DocKind kind, {Map? checks, Map? expires, Map? notes, Map? docs}) => DocRecord(
        kind: kind,
        stored: '${checks?[kind.id] ?? 'missing'}',
        expires: expires?[kind.id] as String?,
        note: notes?[kind.id] as String?,
        file: DocFile.fromMap(docs?[kind.id]),
      );

  /// Days until it expires (0 = today, negative = already expired), or null without a date.
  int? daysLeft(DateTime today) {
    final e = expires == null ? null : DateTime.tryParse(expires!);
    if (e == null) return null;
    final t = DateTime(today.year, today.month, today.day);
    return DateTime(e.year, e.month, e.day).difference(t).inDays;
  }

  /// Where it stands on [today]. A verified paper turns "expires soon" [warnDays] days before its date,
  /// and "expired" the day after it.
  DocStatus statusOn(DateTime today, {int warnDays = 30}) {
    final left = daysLeft(today);
    switch (stored) {
      case 'not_needed':
        return DocStatus.notNeeded;
      case 'rejected':
        return DocStatus.rejected;
      case 'expired':
        return DocStatus.expired;
      case 'verified':
        if (left != null && left < 0) return DocStatus.expired;
        if (left != null && left <= warnDays) return DocStatus.expiringSoon;
        return DocStatus.verified;
      case 'pending':
        return DocStatus.waiting;
      default:
        // Uploaded but never marked: someone still has to check it.
        return file != null ? DocStatus.waiting : DocStatus.missing;
    }
  }
}

/// What is still missing for one person or vehicle, in a form you can show or send.
class DocSummary {
  final List<DocRecord> records;
  final DateTime today;
  final int warnDays;
  DocSummary(this.records, this.today, {this.warnDays = 30});

  List<DocRecord> where(DocStatus s) => [for (final r in records) if (r.statusOn(today, warnDays: warnDays) == s) r];

  List<DocRecord> get missing => where(DocStatus.missing);
  List<DocRecord> get waiting => where(DocStatus.waiting);
  List<DocRecord> get expired => where(DocStatus.expired);
  List<DocRecord> get rejected => where(DocStatus.rejected);
  List<DocRecord> get expiringSoon => where(DocStatus.expiringSoon);

  /// True when every paper is verified (or not needed) and none has expired.
  bool get allOk => records.every((r) => r.statusOn(today, warnDays: warnDays).isOk);

  /// Papers someone must upload or renew.
  List<DocRecord> get needsAction => [for (final r in records) if (r.statusOn(today, warnDays: warnDays).needsAction) r];

  /// How many of the papers are in order, for a progress bar.
  int get okCount => records.where((r) => r.statusOn(today, warnDays: warnDays).isOk).length;

  /// Short text, e.g. "PrDP missing · Roadworthy expired · Licence expires in 12 days". Empty when all is fine.
  String describe() => [
        for (final r in records)
          switch (r.statusOn(today, warnDays: warnDays)) {
            DocStatus.missing => '${r.kind.label} missing',
            DocStatus.expired => '${r.kind.label} expired',
            DocStatus.rejected => '${r.kind.label} not accepted',
            DocStatus.waiting => '${r.kind.label} waiting for a check',
            DocStatus.expiringSoon => '${r.kind.label} expires in ${r.daysLeft(today)} days',
            _ => '',
          },
      ].where((s) => s.isNotEmpty).join(' · ');
}
