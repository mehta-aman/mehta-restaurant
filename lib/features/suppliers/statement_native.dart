import 'dart:typed_data';

import 'package:printing/printing.dart';

Future<void> downloadStatement(Uint8List bytes, String name) async {
  await Printing.layoutPdf(name: name, onLayout: (_) => bytes);
}

Future<bool> shareStatement(Uint8List bytes, String name) =>
    Printing.sharePdf(bytes: bytes, filename: name);
