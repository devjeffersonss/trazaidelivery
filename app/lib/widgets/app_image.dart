import 'dart:collection';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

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

  int? _computeCacheSize(double? logicalSize, double dpr) {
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
    final hasValidHeight = height != null && height!.isFinite && height! > 0;
    final hasValidWidth = width != null && width!.isFinite && width! > 0;
    final cacheW =
        !hasValidHeight && hasValidWidth ? _computeCacheSize(width, dpr) : null;
    final cacheH =
        hasValidHeight ? _computeCacheSize(height, dpr) : null;

    Widget content;

    if (trimmed.isEmpty) {
      content = fallback;
    } else if (trimmed.startsWith('data:image/')) {
      final bytes = _decodeDataUrl(trimmed);
      if (bytes == null) {
        content = fallback;
      } else {
        content = Image.memory(
          bytes,
          width: width,
          height: height,
          cacheWidth: cacheW,
          cacheHeight: cacheH,
          fit: fit,
          filterQuality: FilterQuality.medium,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => fallback,
        );
      }
    } else if (trimmed.startsWith('https://') ||
        trimmed.startsWith('http://')) {
      content = Image.network(
        trimmed,
        width: width,
        height: height,
        cacheWidth: kIsWeb ? null : cacheW,
        cacheHeight: kIsWeb ? null : cacheH,
        fit: fit,
        filterQuality: FilterQuality.medium,
        webHtmlElementStrategy: kIsWeb
            ? WebHtmlElementStrategy.fallback
            : WebHtmlElementStrategy.never,
        errorBuilder: (_, _, _) => fallback,
        loadingBuilder: (context, child, progress) {
          if (progress == null) return child;
          return fallback;
        },
      );
    } else {
      content = fallback;
    }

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
              child: Icon(
                fallbackIcon,
                size: radius * 1.05,
                color: iconColor,
              ),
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
    builder: (_) => _ImageUrlDialog(
      title: title,
      initialUrl: initialUrl,
    ),
  );
}

class _ImageUrlDialog extends StatefulWidget {
  const _ImageUrlDialog({
    required this.title,
    this.initialUrl,
  });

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
      text: (initial != null &&
              (initial.startsWith('http://') ||
                  initial.startsWith('https://')))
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
