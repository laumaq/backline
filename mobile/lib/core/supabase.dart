import 'package:supabase_flutter/supabase_flutter.dart';

// Renseignés via --dart-define à la compilation :
// flutter run --dart-define=SUPABASE_URL=https://xxx.supabase.co \
//             --dart-define=SUPABASE_ANON_KEY=yyy
const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

late final SupabaseClient supabase;

Future<void> initSupabase() async {
  await Supabase.initialize(
    url: supabaseUrl,
    anonKey: supabaseAnonKey,
    authOptions: const FlutterAuthClientOptions(
      authFlowType: AuthFlowType.pkce,
    ),
  );
  supabase = Supabase.instance.client;
}
