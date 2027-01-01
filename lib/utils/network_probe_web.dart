// AI-assisted: Antigravity (Gemini Carbon / Neon), see AI Log #4.
import 'package:web/web.dart' as web;

/// Web reachability check using the browser's `navigator.onLine` signal.
Future<bool> probeInternetReachability(Duration timeout) async {
  try {
    return web.window.navigator.onLine;
  } catch (_) {
    return true;
  }
}
