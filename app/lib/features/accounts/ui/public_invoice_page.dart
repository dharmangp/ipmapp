import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/config/env.dart';
import '../../../l10n/app_localizations.dart';
import '../../projects/logic/pickers.dart';
import '../data/accounts_repository.dart';
import '../logic/invoice_pdf.dart';
import '../models/accounts.dart';
import 'invoice_view.dart';

/// The shareable link for an issued invoice: `{web origin}/#/i/{token}`.
String publicInvoiceUrl(String token) {
  final base = Env.publicWebUrl.isNotEmpty ? Env.publicWebUrl : (kIsWeb ? Uri.base.origin : 'http://localhost:3000');
  return '$base/#/i/$token';
}

final _publicInvoiceProvider =
    FutureProvider.family<Invoice?, String>((ref, token) => ref.watch(accountsRepositoryProvider).publicInvoice(token));

/// Read-only invoice for anyone holding the link. Needs no sign-in.
class PublicInvoicePage extends ConsumerWidget {
  const PublicInvoicePage({super.key, required this.token});

  final String token;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final inv = ref.watch(_publicInvoiceProvider(token));
    return Scaffold(
      body: SafeArea(
        child: inv.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => Center(child: Text(l10n.invPublicInvalid)),
          data: (i) => i == null
              ? Center(child: Text(l10n.invPublicInvalid))
              : Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 820),
                    child: ListView(padding: const EdgeInsets.all(16), children: [
                      if (i.firm.logoPath != null)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Image.network(ref.read(accountsRepositoryProvider).logoUrl(i.firm.logoPath!), height: 56,
                              errorBuilder: (_, _, _) => const SizedBox.shrink()),
                        ),
                      InvoiceView(invoice: i),
                      const SizedBox(height: 16),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: FilledButton.icon(
                          key: const Key('public.pdf'),
                          icon: const Icon(Icons.download_outlined),
                          label: Text(l10n.invPublicDownload),
                          onPressed: () async {
                            final repo = ref.read(accountsRepositoryProvider);
                            final bytes = await invoicePdf(l10n, i, await repo.downloadLogo(i.firm.logoPath));
                            await ref.read(pickersProvider).saveFile('${(i.number ?? 'invoice').replaceAll('/', '-')}.pdf', bytes, 'application/pdf');
                          },
                        ),
                      ),
                    ]),
                  ),
                ),
        ),
      ),
    );
  }
}
