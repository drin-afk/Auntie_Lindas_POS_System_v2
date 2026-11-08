import 'dart:io';
import 'package:flutter/material.dart';

/// Universal, GPU-optimized image view for bakery products.
///
/// Automatically handles:
/// 1. Bundled assets (e.g. `assets/images/carrot.jpg`)
/// 2. Local device files (e.g. uploaded/camera photos from ImagePicker)
/// 3. Network URLs (e.g. `https://...`)
/// 4. Graceful error fallback to an elegant Auntie Linda's bakery placeholder.
class ProductImageView extends StatelessWidget {
  const ProductImageView({
    super.key,
    required this.imagePath,
    this.fit = BoxFit.cover,
    this.width,
    this.height,
    this.borderRadius,
    this.colorFilter,
    this.fallback,
    this.enableHdCache = true,
  });

  final String? imagePath;
  final BoxFit fit;
  final double? width;
  final double? height;
  final BorderRadius? borderRadius;
  final ColorFilter? colorFilter;
  final Widget? fallback;
  final bool enableHdCache;

  bool get _isAsset =>
      imagePath != null &&
      (imagePath!.startsWith('assets/') || imagePath!.startsWith('asset:'));

  bool get _isNetwork =>
      imagePath != null &&
      (imagePath!.startsWith('http://') || imagePath!.startsWith('https://'));

  bool get _isFile {
    if (imagePath == null || imagePath!.isEmpty) return false;
    if (_isAsset || _isNetwork) return false;
    return true;
  }

  String _cleanFilePath(String path) {
    if (path.startsWith('file://')) {
      return path.substring(7);
    }
    return path;
  }

  /// Computes an optimal decode width for the GPU texture cache so emulators
  /// and low-RAM devices don't decode 800x800 bitmaps for small thumbnails.
  int? _optimalCacheWidth() {
    if (!enableHdCache) return null;
    final w = width;
    if (w != null && w.isFinite && w > 0) {
      return (w * 2).round().clamp(96, 360);
    }
    return 320;
  }

  Widget _buildPlaceholder(BuildContext context) {
    if (fallback != null) return fallback!;
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: const Color(0xFFF7EFE9),
        borderRadius: borderRadius,
      ),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.bakery_dining_rounded,
              size: (width != null && width! < 60) ? 24 : 44,
              color: const Color(0xFF8B263E).withValues(alpha: .5),
            ),
            if (width == null || width! >= 100) ...[
              const SizedBox(height: 4),
              Text(
                'Auntie Linda\'s',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF8B263E).withValues(alpha: .6),
                  letterSpacing: 0.3,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (imagePath == null || imagePath!.trim().isEmpty) {
      return _buildPlaceholder(context);
    }

    final targetCacheWidth = _optimalCacheWidth();
    Widget imageWidget;

    if (_isAsset) {
      imageWidget = Image.asset(
        imagePath!,
        fit: fit,
        width: width,
        height: height,
        cacheWidth: targetCacheWidth,
        filterQuality: FilterQuality.low,
        gaplessPlayback: true,
        errorBuilder: (ctx, err, stack) => _buildPlaceholder(context),
      );
    } else if (_isNetwork) {
      imageWidget = Image.network(
        imagePath!,
        fit: fit,
        width: width,
        height: height,
        cacheWidth: targetCacheWidth,
        filterQuality: FilterQuality.low,
        gaplessPlayback: true,
        errorBuilder: (ctx, err, stack) => _buildPlaceholder(context),
      );
    } else if (_isFile) {
      final cleanPath = _cleanFilePath(imagePath!);
      final file = File(cleanPath);
      imageWidget = Image.file(
        file,
        fit: fit,
        width: width,
        height: height,
        cacheWidth: targetCacheWidth,
        filterQuality: FilterQuality.low,
        gaplessPlayback: true,
        errorBuilder: (ctx, err, stack) => _buildPlaceholder(context),
      );
    } else {
      imageWidget = _buildPlaceholder(context);
    }

    if (colorFilter != null) {
      imageWidget = ColorFiltered(
        colorFilter: colorFilter!,
        child: imageWidget,
      );
    }

    if (borderRadius != null) {
      imageWidget = ClipRRect(
        borderRadius: borderRadius!,
        child: imageWidget,
      );
    }

    return RepaintBoundary(child: imageWidget);
  }
}

/// Helper function to provide a compatible [ImageProvider] for widgets
/// like [CircleAvatar] or [DecorationImage].
ImageProvider? getProductImageProvider(String? imagePath) {
  if (imagePath == null || imagePath.trim().isEmpty) {
    return null;
  }

  if (imagePath.startsWith('assets/') || imagePath.startsWith('asset:')) {
    return ResizeImage(AssetImage(imagePath), width: 256);
  }

  if (imagePath.startsWith('http://') || imagePath.startsWith('https://')) {
    return ResizeImage(NetworkImage(imagePath), width: 256);
  }

  final cleanPath = imagePath.startsWith('file://')
      ? imagePath.substring(7)
      : imagePath;
  final file = File(cleanPath);
  if (file.existsSync()) {
    return ResizeImage(FileImage(file), width: 256);
  }

  return ResizeImage(AssetImage(imagePath), width: 256);
}
