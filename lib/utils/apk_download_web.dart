import 'package:web/web.dart' as web;

void downloadAndroidApk() {
  final anchor = web.HTMLAnchorElement()
    ..href = '/downloads/assetkey-release.apk'
    ..download = 'assetkey-release.apk';
  anchor.click();
}
