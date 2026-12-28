import 'package:url_launcher/url_launcher.dart';

class LegalLinks {
  static final privacy =
      Uri.parse('https://swaram.resonance.org.in/privacy.html');
  static final terms = Uri.parse('https://swaram.resonance.org.in/terms.html');
  static final accountDeletion =
      Uri.parse('https://swaram.resonance.org.in/delete-account.html');

  static Future<bool> open(Uri url) =>
      launchUrl(url, mode: LaunchMode.externalApplication);
}
