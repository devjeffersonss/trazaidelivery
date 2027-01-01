import 'dart:collection';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_motion.dart';

final LinkedHashMap<String, Uint8List> _decodedBytesCache =
    LinkedHashMap<String, Uint8List>();
const int _maxCachedImages = 60;

Uint8List? _decodeDataUrl(String? imageRef) {
  if (imageRef == null || !imageRef.startsWith('data:image/')) return null;

  final cached = _decodedBytesCache.remove(imageRef);
  if (cached != null) {
    _decodedBytesCache[imageRef] = cached;
    return cached;
  }

  final commaIndex = imageRef.indexOf(',');
  if (commaIndex == -1 || commaIndex >= imageRef.length - 1) return null;
  try {
    final decoded = base64Decode(imageRef.substring(commaIndex + 1));
    _decodedBytesCache[imageRef] = decoded;
    if (_decodedBytesCache.length > _maxCachedImages) {
      _decodedBytesCache.remove(_decodedBytesCache.keys.first);
    }
    return decoded;
  } catch (_) {
    return null;
  }
}

class AppImage extends StatelessWidget {
  const AppImage({
    super.key,
    required this.imageUrl,
    required this.fallback,
    this.width,
    this.height,
    this.fit = BoxFit.contain,
    this.borderRadius,
    this.maxCacheDimension = 420,
  });

  final String? imageUrl;
  final Widget fallback;
  final double? width;
  final double? height;
  final BoxFit fit;
  final BorderRadius? borderRadius;
  final int maxCacheDimension;

  int _computeCacheSize(double? logicalSize, double dpr) {
    if (logicalSize == null || !logicalSize.isFinite || logicalSize <= 0) {
      return maxCacheDimension;
    }
    final scaled = (logicalSize * dpr).round();
    return scaled.clamp(64, maxCacheDimension);
  }

  @override
  Widget build(BuildContext context) {
    final trimmed = imageUrl?.trim() ?? '';
    final dpr = MediaQuery.devicePixelRatioOf(context).clamp(1.0, 2.0);
    final isNetwork =
        trimmed.startsWith('https://') || trimmed.startsWith('http://');
    final bytes = _decodeDataUrl(trimmed);
    final ImageProvider? source = bytes != null
        ? MemoryImage(bytes)
        : isNetwork
        ? NetworkImage(
            trimmed,
            webHtmlElementStrategy: kIsWeb
                ? WebHtmlElementStrategy.fallback
                : WebHtmlElementStrategy.never,
          )
        : null;
    final provider = source == null || (kIsWeb && isNetwork)
        ? source
        : ResizeImage(
            source,
            width: _computeCacheSize(width, dpr),
            height: _computeCacheSize(height, dpr),
            policy: ResizeImagePolicy.fit,
          );
    final content = provider == null
        ? fallback
        : Image(
            image: provider,
            width: width,
            height: height,
            fit: fit,
            filterQuality: FilterQuality.medium,
            gaplessPlayback: !isNetwork,
            errorBuilder: (_, _, _) => fallback,
            loadingBuilder: isNetwork
                ? (context, child, progress) =>
                      progress == null ? child : fallback
                : null,
          );

    return SizedBox(
      width: width,
      height: height,
      child: ClipRRect(
        borderRadius: borderRadius ?? BorderRadius.zero,
        clipBehavior: Clip.antiAlias,
        child: content,
      ),
    );
  }
}

/// Frames a complete catalog photo, leaving the space required by its controls.
class CatalogPhoto extends StatelessWidget {
  const CatalogPhoto({
    super.key,
    required this.imageUrl,
    required this.fallback,
    this.insets = const EdgeInsets.all(6),
    this.maxCacheDimension = 960,
  });

  final String? imageUrl;
  final Widget fallback;
  final EdgeInsets insets;
  final int maxCacheDimension;

  static double storeHeight(double width) => (width / 2).clamp(128.0, 192.0);

  @override
  Widget build(BuildContext context) => Padding(
    padding: insets,
    child: LayoutBuilder(
      builder: (context, bounds) => AppImage(
        imageUrl: imageUrl,
        width: bounds.maxWidth,
        height: bounds.maxHeight,
        fit: BoxFit.contain,
        maxCacheDimension: maxCacheDimension,
        fallback: fallback,
      ),
    ),
  );
}

/// Palco fotográfico editorial para packshots (suaviza o contraste do fundo
/// branco no Dark Mode com vinheta de estúdio) e itens sem foto.
class ProductShowcaseStage {
  ProductShowcaseStage._();

  static BoxDecoration decoration(
    BuildContext context, {
    required bool hasImage,
    required Color accentColor,
    double borderRadius = 15,
  }) {
    final isDark = AppPalette.isDark(context);
    if (hasImage) {
      return BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        gradient: RadialGradient(
          center: const Alignment(0, -0.12),
          radius: 1.05,
          colors: isDark
              ? const [Color(0xFFFDFEFE), Color(0xFFE4E9F2)]
              : const [Color(0xFFFFFFFF), Color(0xFFF3F5FA)],
        ),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.16)
              : AppPalette.borderOf(context),
        ),
      );
    }
    return BoxDecoration(
      borderRadius: BorderRadius.circular(borderRadius),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: isDark
            ? [
                Color.alphaBlend(
                  accentColor.withValues(alpha: 0.24),
                  const Color(0xFF1A2030),
                ),
                Color.alphaBlend(
                  accentColor.withValues(alpha: 0.08),
                  const Color(0xFF111520),
                ),
              ]
            : [
                Color.alphaBlend(
                  accentColor.withValues(alpha: 0.16),
                  Colors.white,
                ),
                Color.alphaBlend(
                  accentColor.withValues(alpha: 0.06),
                  const Color(0xFFF3F5FB),
                ),
              ],
      ),
      border: Border.all(
        color: accentColor.withValues(alpha: isDark ? 0.30 : 0.20),
      ),
    );
  }
}

class ProductFallbackStage extends StatelessWidget {
  const ProductFallbackStage({
    super.key,
    required this.icon,
    required this.accentColor,
    this.size = 56,
  });

  final IconData icon;
  final Color accentColor;
  final double size;

  @override
  Widget build(BuildContext context) {
    final isDark = AppPalette.isDark(context);
    final haloSize = size * 1.32;
    return Center(
      child: Container(
        width: haloSize,
        height: haloSize,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: accentColor.withValues(alpha: isDark ? 0.14 : 0.10),
          border: Border.all(
            color: accentColor.withValues(alpha: isDark ? 0.24 : 0.16),
          ),
        ),
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: AppPalette.surfaceOf(context),
            borderRadius: BorderRadius.circular(size * 0.30),
            border: Border.all(
              color: accentColor.withValues(alpha: isDark ? 0.28 : 0.18),
            ),
            boxShadow: [
              BoxShadow(
                color: accentColor.withValues(alpha: isDark ? 0.26 : 0.16),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Icon(
            icon,
            size: size * 0.50,
            color: isDark
                ? Color.lerp(accentColor, Colors.white, 0.22)
                : accentColor,
          ),
        ),
      ),
    );
  }
}

class ProductPhoto extends StatelessWidget {
  const ProductPhoto({
    super.key,
    required this.imageUrl,
    required this.accentColor,
    required this.fallback,
  });

  final String? imageUrl;
  final Color accentColor;
  final Widget fallback;

  @override
  Widget build(BuildContext context) {
    final hasImage = imageUrl?.trim().isNotEmpty == true;
    return LayoutBuilder(
      builder: (context, bounds) => Container(
        height: (bounds.maxWidth * .75).clamp(180.0, 280.0),
        width: double.infinity,
        clipBehavior: Clip.antiAlias,
        decoration: ProductShowcaseStage.decoration(
          context,
          hasImage: hasImage,
          accentColor: accentColor,
          borderRadius: 16,
        ),
        child: CatalogPhoto(imageUrl: imageUrl, fallback: fallback),
      ),
    );
  }
}

class AppAvatar extends StatelessWidget {
  const AppAvatar({
    super.key,
    required this.photoUrl,
    required this.fallbackIcon,
    this.radius = 30,
    this.backgroundColor = const Color(0xFFFFEBEE),
    this.iconColor = const Color(0xFFEA1D2C),
  });

  final String? photoUrl;
  final IconData fallbackIcon;
  final double radius;
  final Color backgroundColor;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    final size = radius * 2;
    return SizedBox(
      width: size,
      height: size,
      child: ClipOval(
        clipBehavior: Clip.antiAlias,
        child: ColoredBox(
          color: backgroundColor,
          child: AppImage(
            imageUrl: photoUrl,
            fit: BoxFit.cover,
            width: size,
            height: size,
            maxCacheDimension: 200,
            fallback: Center(
              child: Icon(fallbackIcon, size: radius * 1.05, color: iconColor),
            ),
          ),
        ),
      ),
    );
  }
}

Future<String?> showImageUrlInputDialog(
  BuildContext context, {
  String title = 'Link da imagem',
  String? initialUrl,
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _ImageUrlDialog(title: title, initialUrl: initialUrl),
  );
}

class _ImageUrlDialog extends StatefulWidget {
  const _ImageUrlDialog({required this.title, this.initialUrl});

  final String title;
  final String? initialUrl;

  @override
  State<_ImageUrlDialog> createState() => _ImageUrlDialogState();
}

class _ImageUrlDialogState extends State<_ImageUrlDialog> {
  late final TextEditingController _controller;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialUrl;
    _controller = TextEditingController(
      text:
          (initial != null &&
              (initial.startsWith('http://') || initial.startsWith('https://')))
          ? initial
          : '',
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final url = _controller.text.trim();
    if (!url.startsWith('https://') && !url.startsWith('http://')) {
      setState(() {
        _errorText = 'Informe um link começando com https:// ou http://';
      });
      return;
    }
    FocusScope.of(context).unfocus();
    Navigator.of(context).pop(url);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        keyboardType: TextInputType.url,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _submit(),
        decoration: InputDecoration(
          hintText: 'https://exemplo.com/foto.jpg',
          labelText: 'URL da imagem',
          errorText: _errorText,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            FocusScope.of(context).unfocus();
            Navigator.of(context).pop();
          },
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _submit,
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFFEA1D2C),
          ),
          child: const Text('Usar link'),
        ),
      ],
    );
  }
}
