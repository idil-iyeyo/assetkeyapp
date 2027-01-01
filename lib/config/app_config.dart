// AI-assisted: Antigravity (Gemini Carbon / Neon), see AI Log #1, #4, #6, #7, #9, #10.
/// Central tenant defaults, schema versioning, and validation bounds shared
/// with `firestore.rules` to keep client validation aligned with server rules.
abstract final class AppConfig {
  static const String defaultOrgId = 'default-facility';
  static const String defaultOrgName = 'Main Facility';
  static const int schemaVersion = 1;

  // String length & collection bounds (mirrored in firestore.rules)
  static const int maxNameLength = 100;
  static const int maxStaffIdLength = 32;
  static const int maxEmailLength = 254;
  static const int maxAssetIdLength = 64;
  static const int maxEquipmentNameLength = 120;
  static const int maxRoomLocationLength = 120;
  static const int maxNoteLength = 1000;
  static const int maxStatusReasonLength = 300;
  static const int maxDeletionReasonLength = 300;
  static const int maxOrgIds = 20;

  static final RegExp staffIdPattern = RegExp(r'^[A-Z0-9_-]{2,32}$');
  static final RegExp assetIdPattern = RegExp(r'^[A-Z0-9._-]{1,64}$');
  static final RegExp orgIdPattern = RegExp(r'^[a-z0-9][a-z0-9_-]{1,63}$');
  static final RegExp emailPattern = RegExp(r'^[\w\.-]+@[\w\.-]+\.\w{2,}$');

  // Offline cache & reachability bounds
  static const int initialCachedLogsLimit = 250;
  static const int maxCachedLogsPerOrg = 1000;
  static const int perAssetLogsPageSize = 50;
  static const Duration cachePersistDebounce = Duration(milliseconds: 600);
  static const Duration reachabilityProbeTimeout = Duration(seconds: 4);

  // Android APK distribution via GitHub Releases (Firebase Spark blocks .apk)
  static const String androidApkFileName = 'assetkey-release.apk';
  static const String androidApkDownloadUrl =
      'https://github.com/idil-iyeyo/assetkeyapp/releases/latest/download/$androidApkFileName';
}
