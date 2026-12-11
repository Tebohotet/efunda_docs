import 'dart:typed_data';

import 'package:efunda_docs/efunda_docs.dart';
import 'package:flutter_test/flutter_test.dart';

const licence = DocKind('licence', 'Licence', expires: true);
const id = DocKind('id', 'ID');
final today = DateTime(2026, 12, 11);

void main() {
  test('status follows what was stored and the expiry date', () {
    expect(const DocRecord(kind: id).statusOn(today), DocStatus.missing);
    expect(const DocRecord(kind: id, file: DocFile(path: 'p', name: 'a.pdf')).statusOn(today), DocStatus.waiting);
    expect(const DocRecord(kind: id, stored: 'pending').statusOn(today), DocStatus.waiting);
    expect(const DocRecord(kind: licence, stored: 'verified', expires: '2027-06-01').statusOn(today), DocStatus.verified);
    expect(const DocRecord(kind: licence, stored: 'verified', expires: '2026-12-31').statusOn(today), DocStatus.expiringSoon);
    expect(const DocRecord(kind: licence, stored: 'verified', expires: '2026-12-11').statusOn(today), DocStatus.expiringSoon);
    expect(const DocRecord(kind: licence, stored: 'verified', expires: '2026-12-10').statusOn(today), DocStatus.expired);
    expect(const DocRecord(kind: id, stored: 'rejected').statusOn(today), DocStatus.rejected);
    expect(const DocRecord(kind: id, stored: 'not_needed').statusOn(today), DocStatus.notNeeded);
  });

  test('summary lists what needs action', () {
    final s = DocSummary([
      DocRecord.fromMaps(id, checks: {'id': 'verified'}),
      DocRecord.fromMaps(licence, checks: {'licence': 'verified'}, expires: {'licence': '2026-12-01'}),
    ], today);
    expect(s.allOk, isFalse);
    expect(s.needsAction.map((r) => r.kind.id), ['licence']);
    expect(s.okCount, 1);
    expect(s.describe(), 'Licence expired');
  });

  test('only real PDFs and photos are accepted', () {
    final pdf = Uint8List.fromList('%PDF-1.7 ...'.codeUnits);
    expect(checkDoc(pdf, 'x.jpg').contentType, 'application/pdf'); // the name does not matter, the bytes do
    final jpg = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 0, 0]);
    expect(checkDoc(jpg, 'x').extension, 'jpg');
    expect(() => checkDoc(Uint8List.fromList('MZ....'.codeUnits), 'id.pdf'), throwsA(isA<DocPickError>()));
    expect(() => checkDoc(pdf, 'x.pdf', maxBytes: 4), throwsA(isA<DocPickError>()));
  });
}
