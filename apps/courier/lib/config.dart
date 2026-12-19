/// How the app connects. Pass real values when building:
///   flutter build web --dart-define=SUPABASE_URL=https://xxxx.supabase.co --dart-define=SUPABASE_ANON_KEY=...
/// Without them the app runs in demo mode with fake data.
const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');
bool get isDemoMode => supabaseUrl.isEmpty || supabaseAnonKey.isEmpty;
