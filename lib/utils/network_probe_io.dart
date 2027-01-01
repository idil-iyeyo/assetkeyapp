// AI-assisted: Antigravity (Gemini Carbon / Neon), see AI Log #4.
import 'dart:async';
import 'dart:io';

/// Native reachability probe verifying WAN DNS resolution to Firestore.
Future<bool> probeInternetReachability(Duration timeout) async {
  try {
    final result = await InternetAddress.lookup(
      'firestore.googleapis.com',
    ).timeout(timeout);
    return result.isNotEmpty && result.first.rawAddress.isNotEmpty;
  } on TimeoutException {
    return false;
  } on SocketException {
    return false;
  } catch (_) {
    return false;
  }
}
