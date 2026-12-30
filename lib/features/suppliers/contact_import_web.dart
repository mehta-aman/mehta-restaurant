import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

import 'contact_import.dart';
import 'ledger.dart';

final _validPhone = RegExp(r'^\+?\d{7,15}$');

class ContactImportPlatform {
  static Completer<String?>? _activeFileCompleter;

  static JSObject? get _contactsManager {
    try {
      final nav = web.window.navigator;
      if (!nav.has('contacts')) return null;
      final contacts = nav.getProperty<JSAny?>('contacts'.toJS);
      if (contacts == null || !contacts.isA<JSObject>()) return null;
      final obj = contacts as JSObject;
      if (!obj.has('select')) return null;
      return obj;
    } catch (_) {
      return null;
    }
  }

  static bool get supportsNativePicker => _contactsManager != null;

  static bool get supportsFilePicker => true;

  static Future<List<ImportedContact>> pickFromPhone({
    bool multiple = false,
  }) async {
    final manager = _contactsManager;
    if (manager == null) {
      throw const FormatException(
        'Direct phone contact picker is only supported on Android Chrome over HTTPS or localhost. '
        'Use Import .vcf file or Paste instead.',
      );
    }

    try {
      final properties = ['name'.toJS, 'tel'.toJS].toJS;
      final options = {'multiple': multiple}.jsify() as JSObject;
      final promise = manager.callMethod<JSPromise<JSAny?>>(
        'select'.toJS,
        properties,
        options,
      );
      final raw = await promise.toDart;
      if (raw == null || !raw.isA<JSArray>()) return const [];
      final arr = (raw as JSArray).toDart;

      final results = <ImportedContact>[];
      final seen = <String>{};

      for (final item in arr) {
        if (item == null || !item.isA<JSObject>()) continue;
        final obj = item as JSObject;

        final name = _firstString(obj.getProperty<JSAny?>('name'.toJS)) ?? '';
        final telList = _allStrings(obj.getProperty<JSAny?>('tel'.toJS));
        String? phone;
        for (final t in telList) {
          final normalized = normalizePhone(t);
          if (_validPhone.hasMatch(normalized)) {
            phone = normalized;
            break;
          }
        }
        if (phone == null) continue;
        final resolvedName = name.trim().isEmpty ? phone : name.trim();
        final contact = ImportedContact(name: resolvedName, phone: phone);
        if (seen.add(contact.dedupeKey)) {
          results.add(contact);
        }
      }
      return results;
    } catch (_) {
      throw const FormatException(
        'Could not open phone contacts. On HTTP or unsupported browsers, use Import .vcf file instead.',
      );
    }
  }

  static String? _firstString(JSAny? value) {
    final list = _allStrings(value);
    return list.isEmpty ? null : list.first;
  }

  static List<String> _allStrings(JSAny? value) {
    if (value == null || !value.isA<JSArray>()) return const [];
    final out = <String>[];
    for (final entry in (value as JSArray).toDart) {
      if (entry != null && entry.isA<JSString>()) {
        final s = (entry as JSString).toDart.trim();
        if (s.isNotEmpty) out.add(s);
      }
    }
    return out;
  }

  static Future<String?> pickContactFileText() {
    // Cancel any stale pending picker so listeners never leak.
    if (_activeFileCompleter != null && !_activeFileCompleter!.isCompleted) {
      _activeFileCompleter!.complete(null);
    }
    final completer = Completer<String?>();
    _activeFileCompleter = completer;

    final input = web.document.createElement('input') as web.HTMLInputElement
      ..type = 'file'
      ..accept = '.vcf,.vcard,text/vcard,text/x-vcard,.csv,.txt'
      ..style.display = 'none';

    web.EventListener? changeListener;
    web.EventListener? cancelListener;

    void cleanup() {
      if (changeListener != null) {
        input.removeEventListener('change', changeListener);
      }
      if (cancelListener != null) {
        input.removeEventListener('cancel', cancelListener);
      }
      input.remove();
      if (identical(_activeFileCompleter, completer)) {
        _activeFileCompleter = null;
      }
    }

    changeListener = ((web.Event _) {
      unawaited(() async {
        try {
          final files = input.files;
          if (files == null || files.length == 0) {
            if (!completer.isCompleted) completer.complete(null);
            return;
          }
          final file = files.item(0);
          if (file == null) {
            if (!completer.isCompleted) completer.complete(null);
            return;
          }
          final text = (await file.text().toDart).toDart;
          if (!completer.isCompleted) completer.complete(text);
        } catch (_) {
          if (!completer.isCompleted) completer.complete(null);
        } finally {
          cleanup();
        }
      }());
    }).toJS;

    cancelListener = ((web.Event _) {
      if (!completer.isCompleted) completer.complete(null);
      cleanup();
    }).toJS;

    input.addEventListener('change', changeListener);
    input.addEventListener('cancel', cancelListener);
    web.document.body?.append(input);
    input.click();

    return completer.future;
  }
}
