import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

bool isLikelyS3Url(String url) {
  final trimmed = url.trim();
  if (trimmed.isEmpty) return false;

  final uri = Uri.tryParse(trimmed);
  if (uri == null) return false;

  final host = uri.host.toLowerCase();

  // Common S3 host patterns:
  // - bucket.s3.region.amazonaws.com
  // - s3.region.amazonaws.com/bucket/...
  // - s3.amazonaws.com/bucket/...
  final isAws = host.contains('amazonaws.com');
  final isS3Host = host == 's3.amazonaws.com' || host.startsWith('s3.');
  final containsS3Subdomain =
      host.contains('.s3.') || host.endsWith('.s3.amazonaws.com');

  if (isAws && (isS3Host || containsS3Subdomain)) return true;

  // Signed S3 URLs often include these query params, even if routed via a custom domain.
  final qp = uri.queryParameters;
  if (qp.containsKey('X-Amz-Algorithm') ||
      qp.containsKey('X-Amz-Credential') ||
      qp.containsKey('X-Amz-Signature') ||
      qp.containsKey('X-Amz-Date')) {
    return true;
  }

  return false;
}

String s3CacheKey(String url) {
  // If the URL is signed (X-Amz-*), strip query params so we don't fill the
  // cache with multiple entries for the same underlying object.
  final trimmed = url.trim();
  final uri = Uri.tryParse(trimmed);
  if (uri == null) return trimmed;

  final qp = uri.queryParameters;
  final isSigned = qp.containsKey('X-Amz-Algorithm') ||
      qp.containsKey('X-Amz-Credential') ||
      qp.containsKey('X-Amz-Signature') ||
      qp.containsKey('X-Amz-Date');

  if (!isSigned) return trimmed;

  return uri.replace(query: '').toString();
}

class GbCachedImage extends StatelessWidget {
  final String url;
  final double? width;
  final double? height;
  final BoxFit fit;
  final Widget? placeholder;
  final Widget? error;

  const GbCachedImage({
    super.key,
    required this.url,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.placeholder,
    this.error,
  });

  @override
  Widget build(BuildContext context) {
    final trimmed = url.trim();
    final scheme = Theme.of(context).colorScheme;

    final fallbackError = error ??
        Icon(
          Icons.image_not_supported_outlined,
          color: scheme.onSurfaceVariant.withOpacity(0.7),
        );

    if (trimmed.isEmpty) {
      return SizedBox(
          width: width, height: height, child: Center(child: fallbackError));
    }

    if (isLikelyS3Url(trimmed)) {
      return CachedNetworkImage(
        imageUrl: trimmed,
        cacheKey: s3CacheKey(trimmed),
        width: width,
        height: height,
        fit: fit,
        placeholder: (_, __) =>
            placeholder ??
            Container(
              width: width,
              height: height,
              color: scheme.primary.withOpacity(0.06),
              alignment: Alignment.center,
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: scheme.primary.withOpacity(0.6),
                ),
              ),
            ),
        errorWidget: (_, __, ___) => SizedBox(
          width: width,
          height: height,
          child: Center(child: fallbackError),
        ),
      );
    }

    return Image.network(
      trimmed,
      width: width,
      height: height,
      fit: fit,
      errorBuilder: (_, __, ___) => SizedBox(
        width: width,
        height: height,
        child: Center(child: fallbackError),
      ),
    );
  }
}
