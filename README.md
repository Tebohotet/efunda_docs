# efunda_docs

Secure documents for eFundaSA apps: Ilapha (driver and vehicle papers), DocSign and HR.

The package holds **code only, never data**. Each app keeps its files in its own storage, and its own server
decides who may open them. This keeps one app's IDs and licences from ever reaching another app (POPIA: purpose
limitation).

## What it gives you

| Piece | What it does |
|---|---|
| `DocKind`, `DocRecord`, `DocStatus`, `DocSummary` | Papers an app asks for and where each stands: missing, waiting for a check, verified, expires soon, expired, not accepted, not needed. `DocSummary.describe()` gives "PrDP missing · Roadworthy expired". |
| `pickDocument()` / `checkDoc()` | Choose a photo or PDF. Checks the real file type from its bytes (a renamed `.exe` is refused) and the size. |
| `openSecureDoc()` / `SecureDocViewer` | Shows a PDF (pdfrx, open source) or photo **inside the app only**: no download, share or print button, nothing saved on the device, and a watermark with the viewer's name and the time on every page. |
| `DocChecklist`, `DocStatusChip`, `DocProgress` | Ready-made rows with upload, view and check buttons. |

## The safe pattern (how Ilapha uses it)

1. The app uploads the picked bytes to a locked storage folder that clients can **write but never read**.
2. The app calls its server ("I uploaded this"); the server checks the path and file, records it, and marks the paper *waiting for a check*.
3. To view, the app calls its server; the server checks the person's role, **logs the view** (who, when, which paper) and returns the bytes.
4. `openSecureDoc` shows them with the watermark.

No download links (`getDownloadURL`) are ever made: a download link works for anyone who has it.

## Use it

```yaml
dependencies:
  efunda_docs:
    git:
      url: https://github.com/TebohoTet/efunda_docs.git
      ref: main
```

```dart
const papers = [DocKind('id', 'ID'), DocKind('licence', "Driver's licence", expires: true)];
final records = [for (final k in papers) DocRecord.fromMaps(k, checks: d['checks'], expires: d['checkExpires'], notes: d['checkNotes'], docs: d['docs'])];
DocChecklist(records: records, today: DateTime.now(), onUpload: upload, onView: view);
```

pdfrx on Windows desktop builds needs Windows *Developer Mode* switched on (it uses symbolic links). Web and Android do not.
