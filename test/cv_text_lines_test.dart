import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:masra/services/skill_gap_check.dart';
import 'package:masra/utils/cv_validator.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

// The text read from a CV PDF must keep its lines apart. Some PDFs place each
// line by its position instead of saying "next line", and the plain reading
// then runs the lines together ("SkillsHTML5"), so a skill the CV lists can't
// be found in the text and is reported as a gap. The PDFs are written here
// from a content stream, so each test shows exactly how the text is drawn.
// These are plain tests, not widget tests: the validator reads the PDF in a
// background isolate, which does not finish inside a widget test's fake
// clock.

/// A one-page PDF in Helvetica whose page is drawn by [content].
Uint8List _pdfWith(String content) {
  final objects = [
    '<< /Type /Catalog /Pages 2 0 R >>',
    '<< /Type /Pages /Kids [3 0 R] /Count 1 >>',
    '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] '
        '/Resources << /Font << /F1 4 0 R >> >> /Contents 5 0 R >>',
    '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica '
        '/Encoding /WinAnsiEncoding >>',
    '<< /Length ${latin1.encode(content).length} >>\n'
        'stream\n${content}endstream',
  ];
  final pdf = StringBuffer('%PDF-1.4\n');
  final offsets = <int>[];
  for (var i = 0; i < objects.length; i++) {
    offsets.add(latin1.encode(pdf.toString()).length);
    pdf.write('${i + 1} 0 obj\n${objects[i]}\nendobj\n');
  }
  final xref = latin1.encode(pdf.toString()).length;
  pdf.write('xref\n0 ${objects.length + 1}\n0000000000 65535 f \n');
  for (final offset in offsets) {
    pdf.write('${offset.toString().padLeft(10, '0')} 00000 n \n');
  }
  pdf.write(
    'trailer\n<< /Size ${objects.length + 1} /Root 1 0 R >>\n'
    'startxref\n$xref\n%%EOF\n',
  );
  return Uint8List.fromList(latin1.encode(pdf.toString()));
}

Future<String> _textOf(Uint8List bytes) async {
  final result = await CvValidator.validate(
    fileName: 'cv.pdf',
    sizeInBytes: bytes.length,
    readBytes: () async => bytes,
  );
  expect(result.isValid, isTrue);
  return result.text!;
}

/// What the package's plain reading gives for [bytes] on its own.
String _plainReading(Uint8List bytes) {
  final document = PdfDocument(inputBytes: bytes);
  try {
    return PdfTextExtractor(document).extractText().trim();
  } finally {
    document.dispose();
  }
}

List<String> _lines(String text) =>
    text.split(RegExp(r'\r?\n')).map((line) => line.trim()).toList();

void main() {
  test('lines placed one by one in one text block stay apart', () async {
    final text = await _textOf(
      _pdfWith(
        'BT /F1 11 Tf '
        '1 0 0 1 50 790 Tm (Skills) Tj '
        '1 0 0 1 50 774 Tm (HTML5, CSS3, JavaScript) Tj '
        '1 0 0 1 50 758 Tm (Experience) Tj '
        '1 0 0 1 50 742 Tm (Front-End Developer Intern) Tj '
        'ET\n',
      ),
    );

    expect(_lines(text), [
      'Skills',
      'HTML5, CSS3, JavaScript',
      'Experience',
      'Front-End Developer Intern',
    ]);
    expect(text, isNot(contains('SkillsHTML5')));
    // The same line break the plain reading writes for its own lines
    expect(text, contains('Skills\r\nHTML5'));
    expect(SkillGapCheck.quoteFound(text, 'HTML5'), isTrue);
  });

  // TeX output moves to each line with Td and spaces words by kerning, with
  // no space characters at all.
  test('words spaced by kerning and lines moved with Td stay apart', () async {
    final text = await _textOf(
      _pdfWith(
        'BT /F1 11 Tf '
        '50 790 Td [(Skills)]TJ '
        '0 -16 Td [(HTML5,)-333(CSS3,)-333(JavaScript)]TJ '
        'ET\n',
      ),
    );

    expect(_lines(text), ['Skills', 'HTML5, CSS3, JavaScript']);
  });

  // Word processors draw a heading in "expanded" spacing by placing each
  // letter apart. The letters must stay one word, or the heading and the
  // skills after it stop matching.
  test('a letter-spaced heading keeps its letters together', () async {
    final text = await _textOf(
      _pdfWith(
        'BT /F1 11 Tf '
        '1 0 0 1 50 790 Tm (Omar Saleh) Tj '
        '1 0 0 1 50 774 Tm [(S)-273(K)-273(I)-273(L)-273(L)-273(S)]TJ '
        '1 0 0 1 50 758 Tm (HTML5, CSS3, JavaScript) Tj '
        'ET\n',
      ),
    );

    expect(_lines(text), ['Omar Saleh', 'SKILLS', 'HTML5, CSS3, JavaScript']);
  });

  // A table drawn cell by cell already reads with each cell on its own line.
  // The layout reading alone would run the cells of a row together
  // ("DegreeUniversityYear").
  test('table cells read exactly as before', () async {
    final bytes = _pdfWith(
      'BT /F1 11 Tf 1 0 0 1 50 790 Tm (Degree) Tj ET\n'
      'BT /F1 11 Tf 1 0 0 1 200 790 Tm (University) Tj ET\n'
      'BT /F1 11 Tf 1 0 0 1 350 790 Tm (Year) Tj ET\n'
      'BT /F1 11 Tf 1 0 0 1 50 774 Tm (BSc Computer Science) Tj ET\n'
      'BT /F1 11 Tf 1 0 0 1 200 774 Tm (Example University) Tj ET\n'
      'BT /F1 11 Tf 1 0 0 1 350 774 Tm (2026) Tj ET\n',
    );

    final text = await _textOf(bytes);

    expect(text, _plainReading(bytes));
    expect(_lines(text), containsAllInOrder(['Degree', 'University']));
  });

  test('a PDF that already has its line breaks is unchanged', () async {
    final document = PdfDocument();
    document.pages.add().graphics.drawString(
      'Skills\nHTML5, CSS3\nExperience',
      PdfStandardFont(PdfFontFamily.helvetica, 12),
    );
    final bytes = Uint8List.fromList(document.saveSync());
    document.dispose();

    final text = await _textOf(bytes);

    expect(text, _plainReading(bytes));
    expect(_lines(text), ['Skills', 'HTML5, CSS3', 'Experience']);
  });

  // If the layout reading throws (it does for a font set at size 0 and
  // scaled by the text matrix), the plain text is kept and the CV is
  // accepted as before.
  test('a PDF the layout reading cannot read keeps the plain text', () async {
    final bytes = _pdfWith(
      'BT /F1 0 Tf '
      '11 0 0 11 50 790 Tm (Skills) Tj '
      '11 0 0 11 50 774 Tm (HTML5, CSS3) Tj '
      'ET\n',
    );

    expect(await _textOf(bytes), _plainReading(bytes));
  });

  group('mergeWhitespace', () {
    test('adds the line breaks the plain reading lacks', () {
      expect(CvValidator.mergeWhitespace('ab', 'a\r\nb'), 'a\r\nb');
      expect(CvValidator.mergeWhitespace('a b', 'a\r\nb'), 'a\r\nb');
      expect(
        CvValidator.mergeWhitespace(
          'Omar SalehSKILLS',
          'Omar Saleh\r\nS K I L L S',
        ),
        'Omar Saleh\r\nSKILLS',
      );
    });

    test('keeps the line breaks the plain reading has', () {
      expect(CvValidator.mergeWhitespace('a\r\nb', 'ab'), 'a\r\nb');
    });

    test('adds spaces only when the plain reading has none', () {
      expect(CvValidator.mergeWhitespace('ab', 'a b'), 'a b');
      expect(CvValidator.mergeWhitespace('x yab', 'x ya b'), 'x yab');
      // Line breaks are not spaces: the plain reading writes them itself.
      expect(
        CvValidator.mergeWhitespace('ab\r\ncd', 'a b\r\nc d'),
        'a b\r\nc d',
      );
    });

    test('gives null when the readings differ in more than whitespace', () {
      expect(CvValidator.mergeWhitespace('abc', 'abd'), isNull);
      expect(CvValidator.mergeWhitespace('', 'x'), isNull);
    });

    test('two empty readings stay empty', () {
      expect(CvValidator.mergeWhitespace('', ''), '');
    });
  });
}
