import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

web.File _file(Uint8List bytes, String name) => web.File(
  [bytes.toJS].toJS,
  name,
  web.FilePropertyBag(type: 'application/pdf'),
);

Future<void> downloadStatement(Uint8List bytes, String name) async {
  final url = web.URL.createObjectURL(_file(bytes, name));
  final link = web.HTMLAnchorElement()
    ..href = url
    ..download = name;
  web.document.body!.appendChild(link);
  link.click();
  link.remove();
  Timer(const Duration(seconds: 30), () => web.URL.revokeObjectURL(url));
}

Future<bool> shareStatement(Uint8List bytes, String name) async {
  final nav = web.window.navigator;
  final data = web.ShareData(files: [_file(bytes, name)].toJS);
  try {
    if (!nav.canShare(data)) return false;
    await nav.share(data).toDart;
    return true;
  } catch (e) {
    // Dismissing the sheet must not trigger an unwanted download.
    return e.toString().contains('AbortError');
  }
}
