import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import '../../features/auth/services/user_session.dart';
import '../config/supabase_config.dart';
import '../services/image_service.dart';

/// Resolves and renders a bird image from Supabase Storage (`bird` bucket) or direct URL,
/// showing [fallback] only when the image cannot be resolved or fails to load.
class BirdNetworkImage extends StatefulWidget {
  final List<String?> imageKeys;
  final BoxFit fit;
  final double? width;
  final double? height;
  final Widget fallback;
  final Widget? loadingPlaceholder;

  const BirdNetworkImage({
    super.key,
    required this.imageKeys,
    required this.fallback,
    this.fit = BoxFit.cover,
    this.width,
    this.height,
    this.loadingPlaceholder,
  });

  @override
  State<BirdNetworkImage> createState() => _BirdNetworkImageState();
}

class _BirdNetworkImageState extends State<BirdNetworkImage> {
  String? _resolvedUrl;
  bool _isResolving = false;
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  @override
  void didUpdateWidget(covariant BirdNetworkImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!listEquals(oldWidget.imageKeys, widget.imageKeys)) {
      _resolve();
    }
  }

  Future<void> _resolve() async {
    final requestId = ++_requestId;
    final syncUrl = ImageService.instance.resolveVerifiedSync(widget.imageKeys);
    if (syncUrl != null) {
      if (mounted) {
        setState(() {
          _resolvedUrl = syncUrl;
          _isResolving = false;
        });
      }
      return;
    }

    final hasValidKey =
        widget.imageKeys.any((k) => !ImageService.isPlaceholderKey(k));
    if (!hasValidKey) {
      if (mounted) {
        setState(() {
          _resolvedUrl = null;
          _isResolving = false;
        });
      }
      return;
    }

    if (mounted) {
      setState(() {
        _resolvedUrl = null;
        _isResolving = true;
      });
    }

    final url = await ImageService.instance.resolveImageUrlAsync(widget.imageKeys);
    if (!mounted || requestId != _requestId) return;
    setState(() {
      _resolvedUrl = url;
      _isResolving = false;
    });
  }

  Widget _defaultLoading(BuildContext context) {
    return widget.loadingPlaceholder ??
        const Center(
          child: SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        );
  }

  @override
  Widget build(BuildContext context) {
    if (_isResolving) {
      return _defaultLoading(context);
    }

    final url = _resolvedUrl;
    if (url == null) {
      return widget.fallback;
    }

    final normalizedUrl = SupabaseConfig.normalizeAuthenticatedStorageUrl(url);
    final headers = SupabaseConfig.authenticatedStorageHeaders(
      normalizedUrl,
      accessToken: UserSession.instance.currentAccessTokenSync,
    );

    return Image.network(
      normalizedUrl,
      width: widget.width,
      height: widget.height,
      fit: widget.fit,
      headers: headers,
      loadingBuilder: (context, child, loadingProgress) {
        if (loadingProgress == null) return child;
        return _defaultLoading(context);
      },
      errorBuilder: (_, _, _) => widget.fallback,
    );
  }
}
