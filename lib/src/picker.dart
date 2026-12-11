import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

/// A file the person chose, checked and ready for the app to store in its own place.
class PickedDoc {
  final Uint8List bytes;
  final String name;
  final String contentType;
  final String extension;
  const PickedDoc(this.bytes, this.name, this.contentType, this.extension);
  int get size => bytes.length;
}

class DocPickError implements Exception {
  final String message;
  const DocPickError(this.message);
  @override
  String toString() => message;
}

/// What a file really is, from its first bytes, so a renamed file is not accepted.
/// Returns application/pdf, image/jpeg or image/png, or null for anything else.
String? sniffContentType(Uint8List b) {
  if (b.length >= 5 && b[0] == 0x25 && b[1] == 0x50 && b[2] == 0x44 && b[3] == 0x46 && b[4] == 0x2D) return 'application/pdf'; // %PDF-
  if (b.length >= 3 && b[0] == 0xFF && b[1] == 0xD8 && b[2] == 0xFF) return 'image/jpeg';
  if (b.length >= 8 && b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E && b[3] == 0x47 && b[4] == 0x0D && b[5] == 0x0A && b[6] == 0x1A && b[7] == 0x0A) {
    return 'image/png';
  }
  return null;
}

/// Checks a file's size and type. Throws [DocPickError] with a message for the person.
PickedDoc checkDoc(Uint8List bytes, String name, {int maxBytes = 10 * 1024 * 1024}) {
  if (bytes.isEmpty) throw const DocPickError('That file is empty.');
  if (bytes.length > maxBytes) {
    throw DocPickError('That file is bigger than ${maxBytes ~/ (1024 * 1024)} MB. Take a smaller photo or scan.');
  }
  final type = sniffContentType(bytes);
  if (type == null) throw const DocPickError('Only a photo (JPG or PNG) or a PDF can be uploaded.');
  final ext = switch (type) { 'application/pdf' => 'pdf', 'image/png' => 'png', _ => 'jpg' };
  return PickedDoc(bytes, name, type, ext);
}

/// Lets the person choose a photo or PDF. Returns null when they cancel.
/// Works on web, Android, iOS and Windows (the bytes are read into memory; nothing is saved on the device).
Future<PickedDoc?> pickDocument({int maxBytes = 10 * 1024 * 1024}) async {
  final res = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: const ['jpg', 'jpeg', 'png', 'pdf'], withData: true);
  final f = res?.files.single;
  if (f == null) return null;
  final bytes = f.bytes;
  if (bytes == null) throw const DocPickError('Could not read that file. Try again.');
  return checkDoc(bytes, f.name, maxBytes: maxBytes);
}
