import 'dart:ui';

import 'package:flutter/widgets.dart' show Axis;
import 'package:flutter_test/flutter_test.dart';
import 'package:pdfrx/pdfrx.dart';

/// Minimal [PdfPage] stub exposing only the geometry [pdfSpreadLayout] reads.
class _FakePage implements PdfPage {
  _FakePage(this.width, this.height);
  @override
  final double width;
  @override
  final double height;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  // All pages 100 x 200, margin 8 (default), spacing 0 for easy arithmetic.
  List<PdfPage> pages(int n) =>
      List.generate(n, (_) => _FakePage(100, 200));

  const params = PdfViewerParams(margin: 8);

  group('pdfSpreadLayout grouping', () {
    test('facing pairs pages (1,2)(3,4) with cover NOT alone', () {
      final layout = pdfSpreadLayout(
        mode: PdfSpreadMode.facing,
        spreadSpacing: 0,
      )(pages(4), params);

      expect(layout.pageLayouts.length, 4);
      // pages 0 and 1 share the same row (same top, adjacent x).
      final p0 = layout.pageLayouts[0];
      final p1 = layout.pageLayouts[1];
      expect(p0.top, p1.top);
      expect(p1.left, closeTo(p0.right, 0.001)); // spacing 0 => butted
      // page 2 starts a new spread further right than page 1.
      expect(layout.pageLayouts[2].left, greaterThan(p1.right));
    });

    test('book keeps first page alone, then (2,3)(4,5)', () {
      final layout = pdfSpreadLayout(
        mode: PdfSpreadMode.book,
        spreadSpacing: 0,
      )(pages(5), params);

      final cover = layout.pageLayouts[0];
      final p1 = layout.pageLayouts[1];
      final p2 = layout.pageLayouts[2];
      // cover is on its own spread; page 1 & 2 are paired on the next spread.
      expect(cover.top, p1.top); // horizontal: single row, same top
      expect(p1.top, p2.top);
      expect(p2.left, closeTo(p1.right, 0.001));
      expect(p1.left, greaterThan(cover.right));
    });

    test('single gives one rect per page, all left-aligned uniformly', () {
      final layout = pdfSpreadLayout(mode: PdfSpreadMode.single)(
        pages(3),
        params,
      );
      expect(layout.pageLayouts.length, 3);
      expect(layout.pageLayouts[1].left, greaterThan(layout.pageLayouts[0].left));
    });
  });

  test('rightToLeft puts the earlier page on the right within a spread', () {
    final ltr = pdfSpreadLayout(
      mode: PdfSpreadMode.facing,
      spreadSpacing: 0,
    )(pages(2), params);
    final rtl = pdfSpreadLayout(
      mode: PdfSpreadMode.facing,
      spreadSpacing: 0,
      rightToLeft: true,
    )(pages(2), params);

    // LTR: page 0 left of page 1. RTL: page 0 right of page 1.
    expect(ltr.pageLayouts[0].left, lessThan(ltr.pageLayouts[1].left));
    expect(rtl.pageLayouts[0].left, greaterThan(rtl.pageLayouts[1].left));
  });

  test('vertical stacks spreads top-to-bottom', () {
    final layout = pdfSpreadLayout(
      mode: PdfSpreadMode.facing,
      direction: Axis.vertical,
      spreadSpacing: 0,
    )(pages(4), params);

    // spread 0 = pages 0,1 (same top); spread 1 = pages 2,3 (lower).
    expect(layout.pageLayouts[0].top, layout.pageLayouts[1].top);
    expect(layout.pageLayouts[2].top, greaterThan(layout.pageLayouts[0].top));
    // document is portrait-ish: taller than one row.
    expect(layout.documentSize.height, greaterThan(200 * 2));
  });

  test('empty document yields empty layout', () {
    final layout = pdfSpreadLayout()(pages(0), params);
    expect(layout.pageLayouts, isEmpty);
    expect(layout.documentSize, Size.zero);
  });
}
