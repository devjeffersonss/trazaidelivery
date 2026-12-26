import 'dart:convert';

import 'package:image_picker/image_picker.dart';

enum AppImageSource { gallery, camera }

class ImagePickFailure implements Exception {
  const ImagePickFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

abstract class ImagePickerService {
  Future<String?> pickImageAsDataUrl({
    required AppImageSource source,
    double maxWidth = 420,
    double maxHeight = 320,
    int imageQuality = 40,
    int maxChars = 120000,
  });
}

class DeviceImagePickerService implements ImagePickerService {
  DeviceImagePickerService({ImagePicker? picker})
      : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  @override
  Future<String?> pickImageAsDataUrl({
    required AppImageSource source,
    double maxWidth = 420,
    double maxHeight = 320,
    int imageQuality = 40,
    int maxChars = 120000,
  }) async {
    try {
      final file = await _picker.pickImage(
        source: source == AppImageSource.camera
            ? ImageSource.camera
            : ImageSource.gallery,
        maxWidth: maxWidth,
        maxHeight: maxHeight,
        imageQuality: imageQuality,
      );
      if (file == null) return null;

      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) return null;

      final mimeType = _inferMimeType(file.path, file.mimeType);
      final encoded = 'data:$mimeType;base64,${base64Encode(bytes)}';

      if (encoded.length > maxChars) {
        throw const ImagePickFailure(
          'A imagem escolhida ainda ficou pesada. Tente outra foto menor.',
        );
      }

      return encoded;
    } on ImagePickFailure {
      rethrow;
    } catch (_) {
      throw const ImagePickFailure(
        'Não foi possível acessar a imagem. Verifique as permissões do aparelho.',
      );
    }
  }

  String _inferMimeType(String path, String? explicitMime) {
    if (explicitMime != null && explicitMime.startsWith('image/')) {
      return explicitMime;
    }
    final lower = path.toLowerCase();
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.webp')) return 'image/webp';
    return 'image/jpeg';
  }
}
