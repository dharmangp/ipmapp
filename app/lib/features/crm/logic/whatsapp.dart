/// `https://wa.me/<digits>?text=<encoded>`; the phone keeps digits only (`+919820012345` → `919820012345`).
Uri whatsappLink(String phone, String text) {
  final digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
  return Uri.parse('https://wa.me/$digits?text=${Uri.encodeComponent(text)}');
}

/// Fills `{name}` and `{firm}` in a message template.
String fillTemplate(String body, {required String name, required String firm}) =>
    body.replaceAll('{name}', name).replaceAll('{firm}', firm);
