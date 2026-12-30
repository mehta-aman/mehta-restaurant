import 'contact_import.dart';

class ContactImportPlatform {
  static bool get supportsNativePicker => false;
  static bool get supportsFilePicker => false;

  static Future<List<ImportedContact>> pickFromPhone({
    bool multiple = false,
  }) async {
    throw const FormatException(
      'Direct phone contact picking is available on Android Chrome (HTTPS). '
      'Paste contacts or import a .vcf file instead.',
    );
  }

  static Future<String?> pickContactFileText() async => null;
}
