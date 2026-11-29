import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:masra/utils/cv_validator.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

// The CV checks that tell an empty file from a PDF with no text. The PDFs
// are made here. These are plain tests, not widget tests: the validator
// reads the PDF in a background isolate, which does not finish inside a
// widget test's fake clock.

/// A PDF with [pages] pages, each with [text] drawn on it (none if null).
Uint8List _pdf({int pages = 1, String? text}) {
  final document = PdfDocument();
  for (var i = 0; i < pages; i++) {
    final page = document.pages.add();
    if (text != null) {
      page.graphics.drawString(
        text,
        PdfStandardFont(PdfFontFamily.helvetica, 12),
      );
    }
  }
  final bytes = Uint8List.fromList(document.saveSync());
  document.dispose();
  return bytes;
}

Future<CvValidationResult> _validate(Uint8List bytes) {
  return CvValidator.validate(
    fileName: 'cv.pdf',
    sizeInBytes: bytes.length,
    readBytes: () async => bytes,
  );
}

void main() {
  test('a 0-byte file is called empty', () async {
    final result = await _validate(Uint8List(0));

    expect(result.isValid, isFalse);
    expect(result.error, CvValidator.emptyMessage);
  });

  // A scanned image-only page has no text either, so it gets this message.
  test('a PDF with a page but no text says no text was found', () async {
    final result = await _validate(_pdf());

    expect(result.isValid, isFalse);
    expect(result.error, CvValidator.noTextMessage);
    expect(result.error, isNot(CvValidator.emptyMessage));
  });

  test('a PDF with text is accepted', () async {
    final result = await _validate(_pdf(text: 'Software Engineer'));

    expect(result.isValid, isTrue);
    expect(result.error, isNull);
    expect(result.pageCount, 1);
    expect(result.text, isNotEmpty);
  });

  test('more than 3 pages is still caught first', () async {
    final result = await _validate(_pdf(pages: 4));

    expect(result.isValid, isFalse);
    expect(result.error, CvValidator.tooManyPagesMessage);
  });
}
