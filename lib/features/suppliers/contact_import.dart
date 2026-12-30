import 'dart:convert';

import 'contact_import_stub.dart'
    if (dart.library.js_interop) 'contact_import_web.dart';
import 'ledger.dart';

/// Represents a contact imported from the phone's contact picker, a `.vcf` file,
/// or pasted text/CSV.
class ImportedContact {
  final String name;
  final String phone;
  final String note;

  const ImportedContact({
    required this.name,
    required this.phone,
    this.note = '',
  });

  String get dedupeKey =>
      '${name.trim().toLowerCase()}|${normalizePhone(phone)}';
}

/// Platform-agnostic service for importing phone contacts (free, no paid APIs).
/// - On Android Chrome (HTTPS/localhost): native browser Contact Picker API.
/// - On all web browsers (iPhone Safari, Desktop, Firefox): `.vcf` / `.csv` file picker.
/// - Everywhere: pasted vCard or `Name, Phone` lines via [parseContactsText].
class ContactImportService {
  static bool get supportsNativePicker =>
      ContactImportPlatform.supportsNativePicker;

  static bool get supportsFilePicker =>
      ContactImportPlatform.supportsFilePicker;

  /// Opens the browser Contact Picker API (Android Chrome).
  /// Returns an empty list if the user cancels.
  /// Throws [FormatException] if unavailable or blocked (e.g. non-HTTPS).
  static Future<List<ImportedContact>> pickFromPhone({bool multiple = false}) =>
      ContactImportPlatform.pickFromPhone(multiple: multiple);

  /// Opens a file picker for `.vcf` / `.vcard` / `.csv` / `.txt` contact files.
  /// Returns `null` if cancelled, or the parsed contacts (possibly empty).
  static Future<List<ImportedContact>?> pickVCardFile() async {
    final content = await ContactImportPlatform.pickContactFileText();
    if (content == null) return null;
    return parseContactsText(content);
  }
}

final _validPhonePattern = RegExp(r'^\+?\d{7,15}$');
final _foldPattern = RegExp(r'\r?\n[ \t]');
final _quotedPrintableFold = RegExp(r'=\r?\n');

/// Decodes RFC 2045 quoted-printable UTF-8 text (common in Android vCard exports).
String _decodeQuotedPrintable(String input) {
  final unfolded = input.replaceAll(_quotedPrintableFold, '');
  final bytes = <int>[];
  for (int i = 0; i < unfolded.length; i++) {
    final ch = unfolded.codeUnitAt(i);
    if (ch == 0x3D /* = */ && i + 2 < unfolded.length) {
      final hex = unfolded.substring(i + 1, i + 3);
      final parsed = int.tryParse(hex, radix: 16);
      if (parsed != null) {
        bytes.add(parsed);
        i += 2;
        continue;
      }
    }
    bytes.addAll(utf8.encode(unfolded[i]));
  }
  return utf8.decode(bytes, allowMalformed: true);
}

String _unescapeVCard(String value) => value
    .replaceAll(r'\n', ', ')
    .replaceAll(r'\N', ', ')
    .replaceAll(r'\,', ',')
    .replaceAll(r'\;', ';')
    .replaceAll(r'\\', r'\')
    .trim();

/// Extracts the first valid 7–15 digit phone number from a raw phone string.
String? _extractValidPhone(String raw) {
  final normalized = normalizePhone(raw);
  if (_validPhonePattern.hasMatch(normalized)) return normalized;
  return null;
}

/// Parses one or more vCard blocks (`.vcf`, versions 2.1, 3.0, 4.0) into contacts.
List<ImportedContact> parseVCard(String raw) {
  if (raw.trim().isEmpty) return const [];
  final unfolded = raw.replaceAll(_foldPattern, '');
  final lines = unfolded.split(RegExp(r'\r?\n'));

  final results = <ImportedContact>[];
  final seen = <String>{};

  bool inCard = false;
  String? fn;
  String? structuredName;
  String? org;
  String? address;
  String? preferredPhone;
  String? firstPhone;

  void flush() {
    final name = (fn ?? structuredName ?? org ?? '').trim();
    final phone = preferredPhone ?? firstPhone;
    if (name.isNotEmpty && phone != null) {
      final noteParts = <String>[];
      if (org != null &&
          org!.trim().isNotEmpty &&
          org!.trim().toLowerCase() != name.toLowerCase()) {
        noteParts.add(org!.trim());
      }
      if (address != null && address!.trim().isNotEmpty) {
        noteParts.add(address!.trim());
      }
      final contact = ImportedContact(
        name: name,
        phone: phone,
        note: noteParts.join(' · '),
      );
      if (seen.add(contact.dedupeKey)) {
        results.add(contact);
      }
    }
    fn = null;
    structuredName = null;
    org = null;
    address = null;
    preferredPhone = null;
    firstPhone = null;
  }

  for (final rawLine in lines) {
    final line = rawLine.trim();
    if (line.isEmpty) continue;
    final upper = line.toUpperCase();
    if (upper == 'BEGIN:VCARD') {
      inCard = true;
      fn = structuredName = org = address = preferredPhone = firstPhone = null;
      continue;
    }
    if (upper == 'END:VCARD') {
      if (inCard) flush();
      inCard = false;
      continue;
    }
    if (!inCard) continue;

    final colon = line.indexOf(':');
    if (colon <= 0) continue;
    final header = line.substring(0, colon);
    var value = line.substring(colon + 1);

    final headerParts = header.split(';');
    var key = headerParts.first.toUpperCase();
    // Strip optional group prefix like "item1.TEL"
    final dot = key.indexOf('.');
    if (dot != -1) key = key.substring(dot + 1);

    final paramsUpper = headerParts
        .skip(1)
        .map((p) => p.toUpperCase())
        .toList();
    final isQP = paramsUpper.any(
      (p) => p == 'QUOTED-PRINTABLE' || p == 'ENCODING=QUOTED-PRINTABLE',
    );
    if (isQP) {
      value = _decodeQuotedPrintable(value);
    }

    switch (key) {
      case 'FN':
        final cleaned = _unescapeVCard(value);
        if (cleaned.isNotEmpty) fn = cleaned;
      case 'N':
        final parts = value.split(';').map(_unescapeVCard).toList();
        final given = parts.length > 1 ? parts[1] : '';
        final family = parts.isNotEmpty ? parts[0] : '';
        final combined = '$given $family'.trim();
        if (combined.isNotEmpty) structuredName = combined;
      case 'ORG':
        final cleaned = value
            .split(';')
            .map(_unescapeVCard)
            .where((p) => p.isNotEmpty)
            .join(', ');
        if (cleaned.isNotEmpty) org = cleaned;
      case 'ADR':
        final cleaned = value
            .split(';')
            .map(_unescapeVCard)
            .where((p) => p.isNotEmpty)
            .join(', ');
        if (cleaned.isNotEmpty && address == null) address = cleaned;
      case 'TEL':
        final valid = _extractValidPhone(value);
        if (valid != null) {
          firstPhone ??= valid;
          final isMobile = paramsUpper.any(
            (p) =>
                p.contains('CELL') ||
                p.contains('MOBILE') ||
                p.contains('PREF'),
          );
          if (isMobile) preferredPhone ??= valid;
        }
    }
  }

  return results;
}

/// Smart parser: handles `.vcf` vCard blocks OR simple `Name, Phone` / CSV / TSV lines.
List<ImportedContact> parseContactsText(String raw) {
  if (raw.toUpperCase().contains('BEGIN:VCARD')) {
    return parseVCard(raw);
  }
  final results = <ImportedContact>[];
  final seen = <String>{};

  for (final rawLine in raw.split(RegExp(r'\r?\n'))) {
    final line = rawLine.trim();
    if (line.isEmpty) continue;

    // Split by tab, comma, semicolon, or " - "
    List<String> parts;
    if (line.contains('\t')) {
      parts = line.split('\t');
    } else if (line.contains(',')) {
      parts = line.split(',');
    } else if (line.contains(';')) {
      parts = line.split(';');
    } else if (line.contains(' - ')) {
      parts = line.split(' - ');
    } else {
      continue;
    }

    parts = parts
        .map((p) => p.trim().replaceAll(RegExp(r'^"|"$'), ''))
        .toList();
    if (parts.length < 2) continue;

    // Find which column holds a valid phone number
    String? phone;
    int phoneIdx = -1;
    for (int i = 0; i < parts.length; i++) {
      final candidate = _extractValidPhone(parts[i]);
      if (candidate != null) {
        phone = candidate;
        phoneIdx = i;
        break;
      }
    }
    if (phone == null) continue;

    final otherParts = <String>[];
    for (int i = 0; i < parts.length; i++) {
      if (i != phoneIdx && parts[i].isNotEmpty) {
        otherParts.add(parts[i]);
      }
    }
    if (otherParts.isEmpty) continue;

    final name = otherParts.first;
    final note = otherParts.skip(1).join(' · ');
    final contact = ImportedContact(name: name, phone: phone, note: note);
    if (seen.add(contact.dedupeKey)) {
      results.add(contact);
    }
  }

  return results;
}
