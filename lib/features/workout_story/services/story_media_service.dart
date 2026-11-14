import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

import 'story_storage_service.dart';

const storySourceMaxBytes = 20 * 1024 * 1024;
const storySourceMaxPixels = 24 * 1024 * 1024;
const storyPhotoMaxDimension = 2048;

/// First-frame, orientation-correct source with no source EXIF/location data.
/// Runs off the UI isolate for native photo imports.
Uint8List normalizeStoryPhotoBytes(Uint8List bytes) {
  if (bytes.isEmpty || bytes.length > storySourceMaxBytes) {
    throw const FormatException('Choose a photo smaller than 20 MB.');
  }
  final img.Decoder decoder = switch (img.findFormatForData(bytes)) {
    img.ImageFormat.jpg => img.JpegDecoder(maxPixels: storySourceMaxPixels),
    img.ImageFormat.png => img.PngDecoder(maxPixels: storySourceMaxPixels),
    img.ImageFormat.webp => img.WebPDecoder()..maxPixels = storySourceMaxPixels,
    img.ImageFormat.gif => img.GifDecoder()..maxPixels = storySourceMaxPixels,
    img.ImageFormat.bmp => img.BmpDecoder(maxPixels: storySourceMaxPixels),
    _ => throw const FormatException(
      'Choose a JPEG, PNG, WebP, GIF or BMP photo.',
    ),
  };
  final info = decoder.startDecode(bytes);
  if (info == null ||
      info.width < 1 ||
      info.height < 1 ||
      info.width * info.height > storySourceMaxPixels) {
    throw const FormatException(
      'This photo is too large or could not be read.',
    );
  }
  final firstFrame = decoder.decode(bytes, frame: 0);
  if (firstFrame == null) {
    throw const FormatException(
      'This photo could not be read. Try another image.',
    );
  }
  var oriented = img.bakeOrientation(firstFrame);
  final longest = max(oriented.width, oriented.height);
  if (longest > storyPhotoMaxDimension) {
    final scale = storyPhotoMaxDimension / longest;
    oriented = img.copyResize(
      oriented,
      width: max(1, (oriented.width * scale).round()),
      height: max(1, (oriented.height * scale).round()),
      interpolation: img.Interpolation.average,
    );
  }
  final channels = oriented.numChannels == 4 ? 4 : 3;
  final clean = img.Image(
    width: oriented.width,
    height: oriented.height,
    numChannels: channels,
  );
  img.compositeImage(clean, oriented);
  final encoded = channels == 4
      ? img.encodePng(clean, level: 6)
      : img.encodeJpg(clean, quality: 90);
  if (encoded.length > StoryStorageService.maxPhotoBytes) {
    throw const FormatException(
      'This photo is too large to store. Choose a smaller image.',
    );
  }
  return Uint8List.fromList(encoded);
}

abstract class StoryPhotoPicker {
  Future<Uint8List?> pickGallery();
  Future<Uint8List?> pickFile();
  Future<Uint8List?> recoverLost();
}

class NativeStoryPhotoPicker implements StoryPhotoPicker {
  NativeStoryPhotoPicker({ImagePicker? picker})
    : _picker = picker ?? ImagePicker();
  final ImagePicker _picker;

  Future<Uint8List> _read(XFile file) async {
    if (await file.length() > storySourceMaxBytes) {
      throw const FormatException('Choose a photo smaller than 20 MB.');
    }
    final bytes = await file.readAsBytes();
    if (bytes.length > storySourceMaxBytes) {
      throw const FormatException('Choose a photo smaller than 20 MB.');
    }
    return bytes;
  }

  @override
  Future<Uint8List?> pickGallery() async {
    final photo = await _picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: storyPhotoMaxDimension.toDouble(),
      maxHeight: storyPhotoMaxDimension.toDouble(),
      imageQuality: 95,
      requestFullMetadata: false,
    );
    return photo == null ? null : _read(photo);
  }

  @override
  Future<Uint8List?> pickFile() async {
    final result = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['jpg', 'jpeg', 'png', 'webp', 'gif', 'bmp'],
    );
    if (result == null) return null;
    final length = result.lengthSync();
    if (length != null && length > storySourceMaxBytes) {
      throw const FormatException('Choose a photo smaller than 20 MB.');
    }
    final builder = BytesBuilder(copy: false);
    await for (final chunk in result.readAsByteStream()) {
      if (builder.length + chunk.length > storySourceMaxBytes) {
        throw const FormatException('Choose a photo smaller than 20 MB.');
      }
      builder.add(chunk);
    }
    return builder.takeBytes();
  }

  @override
  Future<Uint8List?> recoverLost() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
    final response = await _picker.retrieveLostData();
    if (response.isEmpty) return null;
    if (response.exception != null) throw response.exception!;
    final photo = response.files?.firstOrNull;
    return photo == null ? null : _read(photo);
  }
}

class StoryMediaService {
  StoryMediaService(this.storage, {StoryPhotoPicker? picker})
    : picker = picker ?? NativeStoryPhotoPicker();

  final StoryStorageService storage;
  final StoryPhotoPicker picker;

  Future<String> importBytes(Uint8List bytes) async {
    storage.checkWorkspace();
    final clean = await compute(normalizeStoryPhotoBytes, bytes);
    storage.checkWorkspace();
    return storage.storePhoto(clean);
  }

  Future<String?> importGallery({String? workoutId}) async {
    storage.checkWorkspace();
    await storage.markPhotoPicker(workoutId);
    try {
      final bytes = await picker.pickGallery();
      storage.checkWorkspace();
      final id = bytes == null ? null : await importBytes(bytes);
      await storage.clearPhotoPicker();
      return id;
    } catch (_) {
      // Preserve another workspace's pending selection when identity changed.
      try {
        storage.checkWorkspace();
        await storage.clearPhotoPicker();
      } catch (_) {}
      rethrow;
    }
  }

  Future<String?> importFile() async {
    storage.checkWorkspace();
    final bytes = await picker.pickFile();
    storage.checkWorkspace();
    return bytes == null ? null : importBytes(bytes);
  }

  Future<String?> recoverLostPhoto({String? workoutId}) async {
    storage.checkWorkspace();
    if (!await storage.hasPendingPhotoPicker(workoutId)) return null;
    try {
      final bytes = await picker.recoverLost();
      storage.checkWorkspace();
      final id = bytes == null ? null : await importBytes(bytes);
      await storage.clearPhotoPicker();
      return id;
    } catch (_) {
      try {
        storage.checkWorkspace();
        await storage.clearPhotoPicker();
      } catch (_) {}
      rethrow;
    }
  }

  Future<Uint8List> loadBytes(String photoId) =>
      storage.loadPhotoBytes(photoId);

  /// The caller owns and must dispose the returned decoded image.
  Future<ui.Image> decode(String photoId) async {
    final bytes = await loadBytes(photoId);
    storage.checkWorkspace();
    final codec = await ui.instantiateImageCodec(bytes);
    try {
      final image = (await codec.getNextFrame()).image;
      try {
        storage.checkWorkspace();
      } catch (_) {
        image.dispose();
        rethrow;
      }
      return image;
    } finally {
      codec.dispose();
    }
  }
}

final storyMediaServiceProvider = Provider<StoryMediaService>(
  (ref) => StoryMediaService(ref.watch(storyStorageServiceProvider)),
);
