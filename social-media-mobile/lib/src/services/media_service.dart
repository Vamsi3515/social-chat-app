import 'dart:io';
import 'dart:async';

import 'package:uuid/uuid.dart';
import '../models/selected_media.dart';

class MediaService {
  static final _uuid = Uuid();

  static Future<void> uploadMedia(SelectedMedia media, void Function(double) onProgress) async {
    const totalTicks = 10;
    for (var i = 1; i <= totalTicks; i++) {
      await Future.delayed(const Duration(milliseconds: 120));
      onProgress(i / totalTicks);
    }
    await Future.delayed(const Duration(milliseconds: 150));
  }

  static SelectedMedia fromFile(File file, MediaType type, {String? thumb, Duration? duration}) {
    return SelectedMedia(id: _uuid.v4(), file: file, type: type, thumbnailPath: thumb, duration: duration);
  }
}
