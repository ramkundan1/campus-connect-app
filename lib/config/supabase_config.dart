/// Where the app sends file uploads.
///
/// This is just the address of your Supabase project — it is public and
/// safe to ship in the app. The app holds no Supabase key at all: uploads
/// are authorised by the user's Firebase login, checked on the server by
/// the "upload" Edge Function.
class SupabaseConfig {
  /// e.g. https://abcdefghijkl.supabase.co  (no trailing slash)
  static const String projectUrl = 'https://YOUR-PROJECT-REF.supabase.co';

  static bool get isConfigured => !projectUrl.contains('YOUR-PROJECT-REF');

  static String get uploadFunctionUrl => '$projectUrl/functions/v1/dynamic-endpoint';
}
