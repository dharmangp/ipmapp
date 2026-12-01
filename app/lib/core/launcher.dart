import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

/// Opens a URL outside the app (tel:, https://wa.me/…). A provider so tests can record calls.
typedef UrlLauncher = Future<bool> Function(Uri uri);

final urlLauncherProvider = Provider<UrlLauncher>((_) => (uri) => launchUrl(uri, mode: LaunchMode.externalApplication));
