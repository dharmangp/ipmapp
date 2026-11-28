import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'core/config/env.dart';

/// Starts error reporting (when a DSN is set), connects Supabase, then runs the app.
Future<void> bootstrap() async {
  Future<void> start() async {
    WidgetsFlutterBinding.ensureInitialized();
    await Supabase.initialize(url: Env.supabaseUrl, publishableKey: Env.supabasePublishableKey);
    runApp(const ProviderScope(child: IpmApp()));
  }

  if (Env.sentryDsn.isEmpty) {
    await start();
    return;
  }
  await SentryFlutter.init(
    (options) {
      options.dsn = Env.sentryDsn;
      options.environment = Env.appEnv;
      options.tracesSampleRate = 0.1;
    },
    appRunner: start,
  );
}
