import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_error.dart';
import '../../../l10n/app_localizations.dart';
import '../../firm/state/session_controller.dart';

/// Runs a change and shows any error as a snackbar. Returns the result, or null on failure.
/// [onError] can replace the message for a specific code (for example a location-aware stock message).
Future<T?> runMaterialsAction<T>(BuildContext context, Future<T> Function() action,
    {String? Function(AppErrorCode code)? onError, VoidCallback? after}) async {
  final l10n = AppLocalizations.of(context);
  final messenger = ScaffoldMessenger.of(context);
  try {
    final result = await action();
    after?.call();
    return result;
  } catch (e) {
    final code = appErrorFrom(e);
    messenger.showSnackBar(SnackBar(content: Text(onError?.call(code) ?? appErrorMessage(l10n, code))));
    after?.call();
    return null;
  }
}

/// The active firm's id, or null while signing in.
String? activeFirmId(WidgetRef ref) => ref.watch(sessionControllerProvider).activeFirm?.id;

/// Loading / error / data for an async value, with a retry on error.
Widget asyncBody<T>(BuildContext context, AsyncValue<T> value, Widget Function(T data) data, {VoidCallback? onRetry}) {
  final l10n = AppLocalizations.of(context);
  return value.when(
    data: data,
    loading: () => const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator())),
    error: (e, _) => Padding(
      padding: const EdgeInsets.all(24),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(appErrorMessage(l10n, appErrorFrom(e))),
        if (onRetry != null) TextButton(onPressed: onRetry, child: Text(l10n.actionRetry)),
      ]),
    ),
  );
}
