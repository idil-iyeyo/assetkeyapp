// AI-assisted: Antigravity (Gemini Carbon / Neon), see AI Log #4.
export 'network_probe_stub.dart'
    if (dart.library.js_interop) 'network_probe_web.dart'
    if (dart.library.io) 'network_probe_io.dart';
