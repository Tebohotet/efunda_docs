/// Secure documents for eFundaSA apps.
///
/// The package never stores anything: each app keeps files in its own storage, behind its own server checks.
/// It gives the shared pieces: paper kinds and statuses, a checked file picker, the in-app viewer with a
/// watermark, and the checklist widgets.
library efunda_docs;

export 'src/models.dart';
export 'src/picker.dart';
export 'src/viewer.dart';
export 'src/widgets.dart';
