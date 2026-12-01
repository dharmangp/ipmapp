import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb, TargetPlatform;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

class PickedFile {
  const PickedFile({required this.name, required this.bytes, required this.mime});

  final String name;
  final Uint8List bytes;
  final String? mime;
}

const _mimeByExt = {
  'jpg': 'image/jpeg',
  'jpeg': 'image/jpeg',
  'png': 'image/png',
  'webp': 'image/webp',
  'heic': 'image/heic',
  'gif': 'image/gif',
  'pdf': 'application/pdf',
  'doc': 'application/msword',
  'docx': 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  'xls': 'application/vnd.ms-excel',
  'xlsx': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  'dwg': 'image/vnd.dwg',
  'txt': 'text/plain',
};

String? mimeForName(String name) {
  final dot = name.lastIndexOf('.');
  return dot < 0 ? null : _mimeByExt[name.substring(dot + 1).toLowerCase()];
}

/// Photo and document picking. Phones use the camera or gallery (compressed: 1920 px, quality 80);
/// desktop and web use the file dialog.
class Pickers {
  bool get _isPhone => !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  /// [maxWidth] and [quality] shrink photos on phones (punch photos use 640 px at 60 to keep the offline queue small).
  Future<List<PickedFile>> photos({bool camera = false, int max = 10, double maxWidth = 1920, int quality = 80}) async {
    if (_isPhone) {
      final picker = ImagePicker();
      final picked = camera
          ? [?await picker.pickImage(
              source: ImageSource.camera, maxWidth: maxWidth, imageQuality: quality, preferredCameraDevice: CameraDevice.front)]
          : await picker.pickMultiImage(maxWidth: maxWidth, imageQuality: quality, limit: max);
      return [
        for (final x in picked.take(max))
          PickedFile(name: x.name, bytes: await x.readAsBytes(), mime: x.mimeType ?? mimeForName(x.name)),
      ];
    }
    final files = await FilePicker.pickFiles(type: FileType.image);
    return [
      for (final f in files.take(max)) PickedFile(name: f.name, bytes: await f.readAsBytes(), mime: mimeForName(f.name)),
    ];
  }

  Future<PickedFile?> document() async {
    final files = await FilePicker.pickFiles();
    if (files.isEmpty) return null;
    final f = files.first;
    return PickedFile(name: f.name, bytes: await f.readAsBytes(), mime: mimeForName(f.name));
  }

  /// An .xlsx workbook, for imports.
  Future<PickedFile?> spreadsheet() async {
    final files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: const ['xlsx']);
    if (files.isEmpty) return null;
    final f = files.first;
    return PickedFile(name: f.name, bytes: await f.readAsBytes(), mime: mimeForName(f.name));
  }

  /// Asks where to save [bytes] (a download on the web). False when the person cancels.
  Future<bool> saveFile(String fileName, Uint8List bytes, String mimeType) async =>
      await FilePicker.saveFile(fileName: fileName, bytes: bytes, mimeType: mimeType) != null;

  /// Size before reading the whole file, so oversized files can be refused early.
  Future<int?> sizeOf(PlatformFile f) => f.length();
}

final pickersProvider = Provider<Pickers>((_) => Pickers());
