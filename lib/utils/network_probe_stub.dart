/// Fallback reachability probe for platforms without `dart:io` or JS interop.
Future<bool> probeInternetReachability(Duration timeout) async => true;
