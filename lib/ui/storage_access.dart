import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:permission_handler/permission_handler.dart';

/// SwiftBook reads audiobook folders by path (it needs random access to
/// files for tags and chapters), so on Android 11+ it asks for "All files
/// access"; older Android versions use the storage permission.
Future<bool> hasStorageAccess() async {
  if (!Platform.isAndroid) return true;
  return await Permission.manageExternalStorage.isGranted || await Permission.storage.isGranted;
}

Future<bool> requestStorageAccess() async {
  if (!Platform.isAndroid) return true;
  if (await hasStorageAccess()) return true;
  final manage = await Permission.manageExternalStorage.request();
  if (manage.isGranted) return true;
  final legacy = await Permission.storage.request();
  return legacy.isGranted;
}

/// Lets the user pick their audiobooks folder. Returns its path, or null.
Future<String?> pickAudiobookFolder() async {
  // ignore: deprecated_member_use
  final path = await FilePicker.getDirectoryPath(dialogTitle: 'Choose your audiobooks folder');
  if (path == null || path == '/') return null;
  return path;
}
