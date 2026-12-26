import 'dart:convert';
import 'dart:typed_data';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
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
  final safePrefix = rawPrefix
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9_-]'), '_');
  final safeExt = extension
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]'), '');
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

abstract class ImagePickerService {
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

      if (bytes.length > 8 * 1024 * 1024) {
        throw const ImagePickFailure(
          'A imagem excede o limite máximo de 8 MB. Escolha uma foto menor.',
        );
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
        customMetadata: {
          'uploadedBy': uid,
          'scope': scope.name,
        },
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
