import 'package:assetkeyapp/config/app_config.dart';
import 'package:web/web.dart' as web;

void downloadAndroidApk() {
  final anchor = web.HTMLAnchorElement()
    ..href = AppConfig.androidApkDownloadUrl
    ..download = AppConfig.androidApkFileName
    ..rel = 'noopener noreferrer'
    ..style.display = 'none';

  final body = web.document.body;
  if (body != null) {
    body.appendChild(anchor);
    anchor.click();
    anchor.remove();
  } else {
    web.window.location.assign(AppConfig.androidApkDownloadUrl);
  }
}
