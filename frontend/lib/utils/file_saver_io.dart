import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';

import 'save_cancelled.dart';

export 'save_cancelled.dart';

/// Saves a file and returns where it went.
///
/// Phones show the system "Save as" screen so the file lands somewhere the user can find it
/// (the app's own folders are hidden on Android). Desktop saves to Downloads.
/// Throws [SaveCancelled] when the user closes the save screen.
Future<String?> saveFile(String filename, Uint8List bytes, String mimeType) async {
  if (Platform.isAndroid || Platform.isIOS) {
    final uri = await FilePicker.saveFile(fileName: filename, bytes: bytes, mimeType: mimeType);
    if (uri == null) throw const SaveCancelled();
    return filename;
  }
  Directory? directory;
  try {
    directory = await getDownloadsDirectory();
  } catch (_) {
    directory = null; // not available on every platform
  }
  directory ??= await getApplicationDocumentsDirectory();
  final file = File('${directory.path}${Platform.pathSeparator}$filename');
  await file.writeAsBytes(bytes);
  return file.path;
}
