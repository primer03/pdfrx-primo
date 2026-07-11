import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:pdfrx_engine/pdfrx_engine.dart';

import 'pdf_viewer.dart';
import 'pdf_viewer_params.dart';

/// How pages are grouped into spreads by [pdfSpreadLayout].
enum PdfSpreadMode {
  /// One page per view. Equivalent to pdfx `PdfPageLayout.single`.
  single,

  /// Pages paired starting from the first: (1,2), (3,4), ...
  ///
  /// Equivalent to pdfx `PdfPageLayout.twoUp`.
  facing,

  /// First page alone (as a cover), then (2,3), (4,5), ...
  ///
  /// Equivalent to pdfx `PdfPageLayout.book`.
  book,
}

/// Builds a [PdfPageLayoutFunction] that arranges pages as two-page spreads.
///
/// Pass the result to [PdfViewerParams.layoutPages]:
///
/// ```dart
/// PdfViewer.asset(
///   'assets/book.pdf',
///   params: PdfViewerParams(
///     layoutPages: pdfSpreadLayout(
///       mode: PdfSpreadMode.book,
///       direction: Axis.horizontal, // page-turn feel
///       rightToLeft: false,
///     ),
///   ),
/// );
/// ```
///
/// * [mode] controls how pages are paired ([PdfSpreadMode]).
/// * [direction] controls whether spreads are laid out left-to-right
///   ([Axis.horizontal], a page-turning book) or stacked top-to-bottom
///   ([Axis.vertical], continuous scroll). Set [PdfViewerParams.scrollByMouseWheel]
///   / the viewer scroll direction to match.
/// * [rightToLeft] places the earlier page on the right within each spread,
///   for right-to-left reading (manga, some Thai/Arabic layouts).
/// * [spreadSpacing] is the gap between the two pages of a single spread.
///   Defaults to [PdfViewerParams.margin]. Use `0` to butt the pages together.
///
/// The returned function preserves the invariant pdfrx relies on: the i-th
/// entry of `pageLayouts` is the rect for `pages[i]`.
PdfPageLayoutFunction pdfSpreadLayout({
  PdfSpreadMode mode = PdfSpreadMode.facing,
  Axis direction = Axis.horizontal,
  bool rightToLeft = false,
  double? spreadSpacing,
}) {
  return (List<PdfPage> pages, PdfViewerParams params) {
    final margin = params.margin;
    final spacing = spreadSpacing ?? margin;
    final count = pages.length;

    if (count == 0) {
      return PdfPageLayout(pageLayouts: const [], documentSize: Size.zero);
    }

    // 1. Group page indexes into spreads.
    final groups = _groupPages(mode, count);

    // 2. Per-spread content size (width of the paired pages + spacing).
    double spreadWidth(List<int> g) {
      if (g.length == 1) return pages[g[0]].width;
      return pages[g[0]].width + spacing + pages[g[1]].width;
    }

    double spreadHeight(List<int> g) =>
        g.map((i) => pages[i].height).reduce(max);

    final maxSpreadWidth =
        groups.map(spreadWidth).fold(0.0, max);
    final maxSpreadHeight =
        groups.map(spreadHeight).fold(0.0, max);

    final rects = List<Rect>.filled(count, Rect.zero);

    if (direction == Axis.horizontal) {
      // Uniform cell width keeps every spread the same size so page-turning
      // and snapping land consistently.
      final cellWidth = maxSpreadWidth;
      final rowHeight = maxSpreadHeight;
      final top = margin;
      double x = margin;
      for (final g in groups) {
        _placeSpread(
          pages: pages,
          group: g,
          rects: rects,
          cellLeft: x,
          cellWidth: cellWidth,
          rowTop: top,
          rowHeight: rowHeight,
          spacing: spacing,
          rightToLeft: rightToLeft,
        );
        x += cellWidth + margin;
      }
      return PdfPageLayout(
        pageLayouts: rects,
        documentSize: Size(x, rowHeight + margin * 2),
      );
    } else {
      // Vertical: stack spreads; document width is the widest spread.
      final colWidth = maxSpreadWidth;
      double y = margin;
      for (final g in groups) {
        final rowHeight = spreadHeight(g);
        _placeSpread(
          pages: pages,
          group: g,
          rects: rects,
          cellLeft: margin,
          cellWidth: colWidth,
          rowTop: y,
          rowHeight: rowHeight,
          spacing: spacing,
          rightToLeft: rightToLeft,
        );
        y += rowHeight + margin;
      }
      return PdfPageLayout(
        pageLayouts: rects,
        documentSize: Size(colWidth + margin * 2, y),
      );
    }
  };
}

/// Groups page indexes (0-based) into spreads according to [mode].
List<List<int>> _groupPages(PdfSpreadMode mode, int count) {
  final groups = <List<int>>[];
  switch (mode) {
    case PdfSpreadMode.single:
      for (var i = 0; i < count; i++) {
        groups.add([i]);
      }
    case PdfSpreadMode.facing:
      for (var i = 0; i < count; i += 2) {
        groups.add(i + 1 < count ? [i, i + 1] : [i]);
      }
    case PdfSpreadMode.book:
      groups.add([0]); // cover
      for (var i = 1; i < count; i += 2) {
        groups.add(i + 1 < count ? [i, i + 1] : [i]);
      }
  }
  return groups;
}

/// Places the pages of one spread inside the cell
/// `[cellLeft, cellLeft + cellWidth] x [rowTop, rowTop + rowHeight]`,
/// centered both ways.
void _placeSpread({
  required List<PdfPage> pages,
  required List<int> group,
  required List<Rect> rects,
  required double cellLeft,
  required double cellWidth,
  required double rowTop,
  required double rowHeight,
  required double spacing,
  required bool rightToLeft,
}) {
  final ordered =
      rightToLeft ? group.reversed.toList(growable: false) : group;

  final contentWidth = group.length == 1
      ? pages[group[0]].width
      : pages[group[0]].width + spacing + pages[group[1]].width;

  var x = cellLeft + (cellWidth - contentWidth) / 2;
  for (final idx in ordered) {
    final page = pages[idx];
    final y = rowTop + (rowHeight - page.height) / 2;
    rects[idx] = Rect.fromLTWH(x, y, page.width, page.height);
    x += page.width + spacing;
  }
}
