/// A66 (#813): the report export code (CSV/PDF exporters, export button and
/// providers) was unreachable from the app and has been deleted together with
/// the `pdf` package. These plain file checks keep it from coming back by
/// accident: a report export would need a new, reachable entry point.
///
/// #800 added exactly that (the Tax-Year PDF), and #1230 removed it again
/// with the Reports tab. The family handover sheet (#1280) now uses the `pdf`
/// package, in that one service only, and the service must stay reachable.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// True when [source] has an import/export directive for `package:pdf/`.
/// Comments are stripped first so `import /* x */ 'package:pdf/...'` counts.
bool importsPdfPackage(String source) {
  final code = source
      .replaceAll(RegExp(r'/\*[\s\S]*?\*/'), ' ')
      .replaceAll(RegExp(r'//[^\n]*'), '');
  return RegExp(
    r'''^\s*(?:import|export)\s+['"]package:pdf/''',
    multiLine: true,
  ).hasMatch(code);
}

void main() {
  test('importsPdfPackage sees directives with inline comments only', () {
    expect(importsPdfPackage("import 'package:pdf/widgets.dart';"), isTrue);
    expect(
      importsPdfPackage("import /* c */ 'package:pdf/widgets.dart';"),
      isTrue,
    );
    expect(importsPdfPackage("// import 'package:pdf/pdf.dart';"), isFalse);
    expect(importsPdfPackage("/* import 'package:pdf/pdf.dart'; */"), isFalse);
  });

  const removedFiles = [
    'lib/features/reports/data/services/report_csv_exporter.dart',
    'lib/features/reports/data/services/report_pdf_exporter.dart',
    'lib/features/reports/domain/services/report_export_service.dart',
    'lib/features/reports/presentation/providers/report_export_providers.dart',
    'lib/features/reports/presentation/widgets/report_export_button.dart',
    'lib/features/reports/presentation/providers/goal_progress_provider.dart',
  ];

  test('the unreachable report export files stay deleted', () {
    for (final path in removedFiles) {
      expect(File(path).existsSync(), isFalse, reason: '$path was re-added');
    }
  });

  test('only the family handover sheet uses the pdf package', () {
    // The Tax-Year PDF went with the Reports tab (#1230). The family handover
    // sheet (#1280) brings the package back for one service, the way #800
    // did: it is allowed there only, and the service must stay reachable.
    const allowed =
        'lib/features/settings/data/services/handover_pdf_service.dart';
    final importers = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .where((f) => importsPdfPackage(f.readAsStringSync()))
        .map((f) => f.path.replaceAll(r'\', '/'))
        .toList();
    expect(importers, [allowed]);
    expect(
      File(
        'lib/features/settings/presentation/screens/handover_sheet_screen.dart',
      ).readAsStringSync(),
      contains('handover_pdf_service.dart'),
      reason: 'the handover PDF service must stay reachable from its screen',
    );
  });
}
