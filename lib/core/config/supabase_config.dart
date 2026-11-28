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
}
