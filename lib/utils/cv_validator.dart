// ============================================================
// CV VALIDATOR
// Checks a picked CV file before it's accepted.
// Order: format -> size (before reading) -> parse -> page count -> text.
// ============================================================

import 'package:flutter/foundation.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

class CvValidationResult {
  // Ready-to-show message, or null when the CV is valid
  final String? error;

  final Uint8List? bytes;
  final String? text;
  final int? pageCount;
  final int? sizeInBytes;

  const CvValidationResult.valid({
    required Uint8List this.bytes,
    required String this.text,
    required int this.pageCount,
    required int this.sizeInBytes,
  }) : error = null;

  const CvValidationResult.invalid(String this.error)
      : bytes = null,
        text = null,
        pageCount = null,
        sizeInBytes = null;

  bool get isValid => error == null;
}

// Result of parsing the PDF (runs in a background isolate)
class _PdfContent {
  final int pageCount;
  final String text;
  const _PdfContent(this.pageCount, this.text);
}

class CvValidator {
  CvValidator._();

  static const int maxSizeInBytes = 5 * 1024 * 1024;
  static const int maxPages = 3;

  static const String formatMessage =
      'Unsupported file format. Please upload your CV as a PDF file.';
  static const String tooLargeMessage =
      'This file is too large. The maximum size is 5 MB.';
  static const String tooManyPagesMessage = 'Your CV must be 3 pages or less.';
  static const String emptyMessage =
      'This file appears to be empty. Please upload a CV with content.';
  // Pages but no text: a scanned image or a blank page (they look the same
  // here). Calling a scanned CV "empty" would be wrong.
  static const String noTextMessage =
      "We couldn't find any text in this PDF. If it's a scan, upload a PDF "
      'made in Word or Google Docs.';
  static const String unreadableMessage =
      "We couldn't read this file. Please upload a valid PDF.";

  // [sizeInBytes] = size reported by the picker (null if unknown).
  // [readBytes] is only called after the size check passes.
  static Future<CvValidationResult> validate({
    required String fileName,
    required int? sizeInBytes,
    required Future<Uint8List> Function() readBytes,
  }) async {
    // 1) PDF only
    if (!fileName.toLowerCase().endsWith('.pdf')) {
      _log('"$fileName" is not a PDF');
      return _reject(formatMessage);
    }

    // 2) Size, before opening the file
    if (sizeInBytes != null && sizeInBytes > maxSizeInBytes) {
      _log('"$fileName" picker reported size=$sizeInBytes bytes');
      return _reject(tooLargeMessage);
    }

    final Uint8List bytes;
    try {
      bytes = await readBytes();
    } catch (e) {
      _log('"$fileName" could not be read: $e');
      return _reject(unreadableMessage);
    }

    // Size again in case the picker didn't report it
    if (bytes.length > maxSizeInBytes) {
      _log('"$fileName" size=${bytes.length} bytes');
      return _reject(tooLargeMessage);
    }

    if (bytes.isEmpty) {
      _log('"$fileName" size=0 bytes');
      return _reject(emptyMessage);
    }

    // 3) Open / parse (off the UI thread so the loader keeps spinning)
    final _PdfContent? content = await compute(_readPdf, bytes);

    _log(
      '"$fileName" size=${bytes.length} bytes '
      '(picker reported ${sizeInBytes ?? 'unknown'}), '
      'pages=${content?.pageCount ?? 'unreadable'}, '
      'textLength=${content?.text.length ?? 0}',
    );

    if (content == null) {
      return _reject(unreadableMessage);
    }

    // 4) Page count
    if (content.pageCount > maxPages) {
      return _reject(tooManyPagesMessage);
    }

    // 5) No pages
    if (content.pageCount < 1) {
      return _reject(emptyMessage);
    }

    // 6) No readable text. Scanned image-only PDFs have no text layer.
    if (content.text.isEmpty) {
      return _reject(noTextMessage);
    }

    _log('accepted');

    return CvValidationResult.valid(
      bytes: bytes,
      text: content.text,
      pageCount: content.pageCount,
      sizeInBytes: bytes.length,
    );
  }

  static CvValidationResult _reject(String message) {
    _log('rejected: $message');
    return CvValidationResult.invalid(message);
  }

  // Debug builds only
  static void _log(String message) {
    if (kDebugMode) debugPrint('[CvValidator] $message');
  }

  // Returns null when the PDF can't be opened or parsed
  static _PdfContent? _readPdf(Uint8List bytes) {
    PdfDocument? document;
    try {
      document = PdfDocument(inputBytes: bytes);
      final pageCount = document.pages.count;

      // Skip text extraction for files that will be rejected anyway
      if (pageCount < 1 || pageCount > maxPages) {
        return _PdfContent(pageCount, '');
      }

      final plain = PdfTextExtractor(document).extractText().trim();
      // Closed before the layout reading opens its own copy, so a large PDF
      // is never held in memory twice.
      document.dispose();
      document = null;
      return _PdfContent(pageCount, _withLayoutBreaks(plain, bytes));
    } catch (_) {
      return null;
    } finally {
      document?.dispose();
    }
  }

  // The plain reading keeps the PDF's own order and spaces, but starts a new
  // line only where the PDF says "next line". Many PDFs place each line by
  // its position instead, and then the lines run together ("SkillsHTML5"),
  // so a skill written in the CV can't be found in the text. The layout
  // reading sees those lines, but runs table cells together. So the plain
  // text is kept and the layout reading only adds what it lacks. If the
  // layout reading fails or holds different characters, the plain text is
  // used as it is.
  static String _withLayoutBreaks(String plain, Uint8List bytes) {
    PdfDocument? document;
    try {
      document = PdfDocument(inputBytes: bytes);
      final layout =
          PdfTextExtractor(document).extractText(layoutText: true).trim();
      return mergeWhitespace(plain, layout) ?? plain;
    } catch (_) {
      return plain;
    } finally {
      document?.dispose();
    }
  }

  static final RegExp _whitespace = RegExp(r'\s');
  static final RegExp _spaceInLine = RegExp(r'[^\S\r\n]');

  // Walks both readings together and returns [plain] with a line break added
  // wherever [layout] has one and [plain] has none. Only whitespace is ever
  // added, so the text keeps exactly the characters of [plain]. Returns null
  // when the two readings differ in anything but whitespace.
  @visibleForTesting
  static String? mergeWhitespace(String plain, String layout) {
    // When the PDF writes space characters, the layout reading's extra spaces
    // come from letter spacing or joined script, not from gaps between words,
    // so only its line breaks are added. When the PDF writes none (as TeX
    // output often does), the layout spaces are the only word breaks there.
    final keepPlainSpaces = plain.contains(_spaceInLine);
    final out = StringBuffer();
    var i = 0;
    var j = 0;
    while (i < plain.length || j < layout.length) {
      final plainGap = StringBuffer();
      while (i < plain.length && _whitespace.hasMatch(plain[i])) {
        plainGap.write(plain[i++]);
      }
      final layoutGap = StringBuffer();
      while (j < layout.length && _whitespace.hasMatch(layout[j])) {
        layoutGap.write(layout[j++]);
      }
      final a = plainGap.toString();
      final b = layoutGap.toString();
      if (a.contains('\n')) {
        out.write(a);
      } else if (b.contains('\n')) {
        // Written the way the plain reading writes its own line breaks
        out.write('\r\n');
      } else if (a.isNotEmpty || keepPlainSpaces) {
        out.write(a);
      } else {
        out.write(b);
      }
      if (i < plain.length && j < layout.length) {
        if (plain[i] != layout[j]) return null;
        out.write(plain[i++]);
        j++;
      } else if (i < plain.length || j < layout.length) {
        return null;
      }
    }
    return out.toString();
  }

  // e.g. "820 KB", "1.4 MB"
  static String formatSize(int bytes) {
    if (bytes < 1024 * 1024) {
      final kb = (bytes / 1024).ceil();
      return '$kb KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}
