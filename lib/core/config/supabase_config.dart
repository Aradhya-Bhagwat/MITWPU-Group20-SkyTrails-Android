/// Supabase and authentication configuration matching iOS `Info.plist` / `SupabaseConfig.swift`.
class SupabaseConfig {
  SupabaseConfig._();

  static const String projectUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://qlawahnttgioswfdnzuz.supabase.co',
  );

  static const String anonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue:
        'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InFsYXdhaG50dGdpb3N3ZmRuenV6Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3NzEzNzgzOTYsImV4cCI6MjA4Njk1NDM5Nn0.enPngCMlBvB6f3_UUK8hpIZIvZ6lARGr_TEGgBiomXw',
  );

  static const String birdBucket = 'bird';
  static const int otpLength = 6;
  static const int otpResendCooldownSeconds = 60;
  static const String redirectUrl = 'skytrails://auth/callback';

  static bool get isConfigured =>
      projectUrl.isNotEmpty &&
      anonKey.isNotEmpty &&
      !projectUrl.contains('YOUR_PROJECT_REF') &&
      !anonKey.contains('YOUR_SUPABASE_ANON_KEY');

  /// Builds a Supabase Storage object URL, matching iOS `SupabaseConfig.storageObjectURL`.
  static String storageObjectUrl({
    required String bucket,
    required String path,
    bool authenticated = true,
  }) {
    final cleaned = path.replaceAll(RegExp(r'^/+|/+$'), '');
    final mode = authenticated ? 'authenticated' : 'public';
    return '$projectUrl/storage/v1/object/$mode/$bucket/$cleaned';
  }

  /// Normalizes `/storage/v1/object/public/photos/` URLs to `/authenticated/photos/`.
  static String normalizeAuthenticatedStorageUrl(String urlString) {
    return urlString.replaceFirst(
      '/storage/v1/object/public/photos/',
      '/storage/v1/object/authenticated/photos/',
    );
  }

  /// Returns `true` only for well-formed `https://` URLs with a non-empty host.
  static bool isSafeHttpsUrl(String urlString) {
    final uri = Uri.tryParse(urlString.trim());
    return uri != null &&
        uri.scheme.toLowerCase() == 'https' &&
        uri.host.isNotEmpty;
  }

  /// Returns auth headers for authenticated Supabase Storage URLs, or `null` for other URLs.
  static Map<String, String>? authenticatedStorageHeaders(
    String urlString, {
    String? accessToken,
  }) {
    final normalized = normalizeAuthenticatedStorageUrl(urlString);
    final uri = Uri.tryParse(normalized);
    final projectUri = Uri.tryParse(projectUrl);
    if (uri == null || projectUri == null) return null;

    if (uri.scheme.toLowerCase() != 'https') return null;

    if (uri.host == projectUri.host &&
        uri.path.contains('/storage/v1/object/authenticated/')) {
      return {
        'apikey': anonKey,
        if (accessToken != null && accessToken.isNotEmpty)
          'Authorization': 'Bearer $accessToken',
      };
    }
    return null;
  }
}
