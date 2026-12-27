import 'dart:convert';
import 'dart:typed_data';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

enum AppImageSource { gallery, camera }

/// Escopos de upload no Firebase Storage (`saborja-delivery-582.firebasestorage.app`),
/// alinhados 1:1 com as regras de segurança em `app/storage.rules`.
enum StorageUploadScope {
  avatar,
  restaurantLogo,
  dishPhoto,
  courierKyc,
  deliveryProof,
  supportPhoto,
}

String buildStorageObjectPath({
  required StorageUploadScope scope,
  required String uid,
  required String extension,
  String? filePrefix,
  int? timestampMs,
}) {
  final rawPrefix = (filePrefix != null && filePrefix.trim().isNotEmpty)
      ? filePrefix.trim()
      : _defaultScopePrefix(scope);
  final safePrefix = rawPrefix.toLowerCase().replaceAll(
    RegExp(r'[^a-z0-9_-]'),
    '_',
  );
  final safeExt = extension.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
  final ts = timestampMs ?? DateTime.now().millisecondsSinceEpoch;
  final fileName = '${safePrefix}_$ts.${safeExt.isEmpty ? 'jpg' : safeExt}';

  switch (scope) {
    case StorageUploadScope.avatar:
      return 'users/$uid/avatar/$fileName';
    case StorageUploadScope.restaurantLogo:
      return 'restaurants/$uid/logos/$fileName';
    case StorageUploadScope.dishPhoto:
      return 'dishes/$uid/photos/$fileName';
    case StorageUploadScope.courierKyc:
      return 'kyc/$uid/$fileName';
    case StorageUploadScope.supportPhoto:
      throw ArgumentError('Support photos are stored in the private ticket.');
    case StorageUploadScope.deliveryProof:
      return 'orders/$uid/proofs/$fileName';
  }
}

String _defaultScopePrefix(StorageUploadScope scope) {
  switch (scope) {
    case StorageUploadScope.avatar:
      return 'avatar';
    case StorageUploadScope.restaurantLogo:
      return 'logo';
    case StorageUploadScope.dishPhoto:
      return 'dish';
    case StorageUploadScope.courierKyc:
      return 'kyc_doc';
    case StorageUploadScope.supportPhoto:
      return 'support';
    case StorageUploadScope.deliveryProof:
      return 'proof';
  }
}

class ImagePickFailure implements Exception {
  const ImagePickFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

const _maxImageBytes = 8 * 1024 * 1024;
const catalogMaxChars = 220000;

/// Resize before upload, including on browsers that ignore picker constraints.
({Uint8List bytes, String mimeType}) prepareCatalogImage(
  Uint8List bytes, {
  required bool logo,
}) {
  if (bytes.length > _maxImageBytes) {
    throw const ImagePickFailure('catalog_image_large');
  }
  final decoder = img.findDecoderForData(bytes);
  if (decoder is! img.JpegDecoder &&
      decoder is! img.PngDecoder &&
      decoder is! img.WebPDecoder) {
    throw const ImagePickFailure('catalog_image_invalid');
  }
  final info = decoder!.startDecode(bytes);
  if (info == null ||
      info.width < 1 ||
      info.height < 1 ||
      info.width * info.height > 16000000 ||
      info.numFrames != 1) {
    throw const ImagePickFailure('catalog_image_invalid');
  }
  final frame = decoder.decodeFrame(0);
  if (frame == null) throw const ImagePickFailure('catalog_image_invalid');
  final oriented = img.bakeOrientation(frame);
  final limit = logo ? 512 : 960;
  final longest = oriented.width > oriented.height
      ? oriented.width
      : oriented.height;
  final resized = longest <= limit
      ? oriented
      : img.copyResize(
          oriented,
          width: (oriented.width * limit / longest).round().clamp(1, limit),
          height: (oriented.height * limit / longest).round().clamp(1, limit),
          interpolation: img.Interpolation.average,
        );
  if (resized.hasAlpha) {
    return (bytes: img.encodePng(resized, level: 6), mimeType: 'image/png');
  }
  return (bytes: img.encodeJpg(resized, quality: 82), mimeType: 'image/jpeg');
}

abstract class ImagePickerService {
  Future<String> importCatalogImage(
    String url, {
    required StorageUploadScope scope,
  });

  Future<String?> pickImageAsDataUrl({
    required AppImageSource source,
    double maxWidth = 800,
    double maxHeight = 600,
    int imageQuality = 78,
    int maxChars = 220000,
    StorageUploadScope? storageScope,
    String? filePrefix,
  });
}

class DeviceImagePickerService implements ImagePickerService {
  DeviceImagePickerService({ImagePicker? picker})
    : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  @override
  Future<String?> pickImageAsDataUrl({
    required AppImageSource source,
    double maxWidth = 800,
    double maxHeight = 600,
    int imageQuality = 78,
    int maxChars = 220000,
    StorageUploadScope? storageScope,
    String? filePrefix,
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

      if (storageScope == StorageUploadScope.dishPhoto ||
          storageScope == StorageUploadScope.restaurantLogo) {
        return await _saveCatalogImage(
          bytes,
          storageScope!,
          maxChars,
          filePrefix: filePrefix,
        );
      }
      if (bytes.length > _maxImageBytes) {
        throw const ImagePickFailure(
          'A imagem excede o limite máximo de 8 MB. Escolha uma foto menor.',
        );
      }

      if (storageScope == StorageUploadScope.supportPhoto) {
        final image = img.decodeImage(bytes);
        if (image == null) throw const ImagePickFailure('catalog_image_invalid');
        final resized = img.copyResize(img.bakeOrientation(image),
            width: image.width >= image.height ? 640 : null,
            height: image.height > image.width ? 640 : null);
        final encoded = 'data:image/jpeg;base64,${base64Encode(img.encodeJpg(resized, quality: 70))}';
        if (encoded.length > maxChars) throw const ImagePickFailure('catalog_image_large');
        return encoded;
      }
      final mimeType = _inferMimeType(file.path, file.mimeType);
      final extension = _extensionForMime(mimeType);

      // 1. Caminho principal: Upload direto para o Firebase Storage com CDN/token
      final scope = storageScope ?? StorageUploadScope.dishPhoto;
      final storageUrl = await _tryUploadToFirebaseStorage(
        bytes: bytes,
        mimeType: mimeType,
        extension: extension,
        scope: scope,
        filePrefix: filePrefix,
      );
      if (storageUrl != null && storageUrl.isNotEmpty) {
        return storageUrl;
      }

      // 2. Fallback resiliente (caso offline ou sessão local de teste)
      final encoded = 'data:$mimeType;base64,${base64Encode(bytes)}';
      if (encoded.length > maxChars) {
        throw const ImagePickFailure(
          'Não foi possível enviar a imagem para a nuvem no momento e o arquivo excede o limite offline. Verifique sua conexão e tente novamente.',
        );
      }

      return encoded;
    } on ImagePickFailure {
      rethrow;
    } catch (_) {
      throw const ImagePickFailure(
        'Não foi possível acessar ou enviar a imagem. Verifique sua conexão e as permissões do aparelho.',
      );
    }
  }

  @override
  Future<String> importCatalogImage(
    String url, {
    required StorageUploadScope scope,
  }) async {
    final uri = Uri.tryParse(url);
    if (uri == null ||
        !uri.hasAuthority ||
        uri.userInfo.isNotEmpty ||
        !['http', 'https'].contains(uri.scheme)) {
      throw const ImagePickFailure('catalog_image_invalid');
    }
    final client = http.Client();
    try {
      final response = await client
          .send(http.Request('GET', uri))
          .timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) {
        throw const ImagePickFailure('catalog_image_link');
      }
      if ((response.contentLength ?? 0) > _maxImageBytes) {
        throw const ImagePickFailure('catalog_image_large');
      }
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in response.stream.timeout(
        const Duration(seconds: 15),
      )) {
        if (bytes.length + chunk.length > _maxImageBytes) {
          throw const ImagePickFailure('catalog_image_large');
        }
        bytes.add(chunk);
      }
      return await _saveCatalogImage(bytes.takeBytes(), scope, catalogMaxChars);
    } on ImagePickFailure {
      rethrow;
    } catch (_) {
      throw const ImagePickFailure('catalog_image_link');
    } finally {
      client.close();
    }
  }

  Future<String> _saveCatalogImage(
    Uint8List bytes,
    StorageUploadScope scope,
    int maxChars, {
    String? filePrefix,
  }) async {
    final logo = scope == StorageUploadScope.restaurantLogo;
    final prepared = await compute((Uint8List input) {
      try {
        return prepareCatalogImage(input, logo: logo);
      } on ImagePickFailure {
        rethrow;
      } catch (_) {
        throw const ImagePickFailure('catalog_image_invalid');
      }
    }, bytes);
    final url = await _tryUploadToFirebaseStorage(
      bytes: prepared.bytes,
      mimeType: prepared.mimeType,
      extension: _extensionForMime(prepared.mimeType),
      scope: scope,
      filePrefix: filePrefix,
    );
    if (url != null && url.isNotEmpty) return url;
    final encoded =
        'data:${prepared.mimeType};base64,${base64Encode(prepared.bytes)}';
    if (encoded.length > maxChars || encoded.length > catalogMaxChars) {
      throw const ImagePickFailure('catalog_image_upload');
    }
    return encoded;
  }

  Future<String?> _tryUploadToFirebaseStorage({
    required Uint8List bytes,
    required String mimeType,
    required String extension,
    required StorageUploadScope scope,
    String? filePrefix,
  }) async {
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null || uid.isEmpty) return null;

      final objectPath = buildStorageObjectPath(
        scope: scope,
        uid: uid,
        extension: extension,
        filePrefix: filePrefix,
      );

      final isSensitiveKyc = scope == StorageUploadScope.courierKyc;
      final metadata = SettableMetadata(
        contentType: mimeType,
        cacheControl: isSensitiveKyc
            ? 'private, max-age=3600'
            : 'public, max-age=31536000',
        customMetadata: {'uploadedBy': uid, 'scope': scope.name},
      );

      final ref = FirebaseStorage.instance.ref(objectPath);
      final taskSnapshot = await ref.putData(bytes, metadata);
      final downloadUrl = await taskSnapshot.ref.getDownloadURL();
      return downloadUrl;
    } catch (_) {
      return null;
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

  String _extensionForMime(String mimeType) {
    if (mimeType == 'image/png') return 'png';
    if (mimeType == 'image/webp') return 'webp';
    return 'jpg';
  }
}
