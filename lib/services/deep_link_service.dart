// AI-assisted: Antigravity (Gemini Neon), see AI Log #1.
import 'package:flutter/foundation.dart';
import 'package:assetkeyapp/config/app_config.dart';
import 'package:assetkeyapp/models/equipment.dart';

/// Captures `?asset=<ID>` / `/asset/<ID>` and optional `?org=<ORG_ID>` deep-link
/// targets across Web URLs and NFC/QR launches, holding them until authentication finishes.
class DeepLinkService {
  DeepLinkService({Uri? initialUri})
    : _pendingAssetId = extractAssetIdFromUri(
        initialUri ?? (kIsWeb ? Uri.base : Uri()),
      ),
      _pendingOrgId = extractOrgIdFromUri(
        initialUri ?? (kIsWeb ? Uri.base : Uri()),
      );

  String? _pendingAssetId;
  String? _pendingOrgId;

  String? get pendingAssetId => _pendingAssetId;
  String? get pendingOrgId => _pendingOrgId;

  void setPendingAssetId(String? rawAssetId) {
    if (rawAssetId == null) {
      _pendingAssetId = null;
      return;
    }
    final normalized = Equipment.normalizeAssetId(rawAssetId);
    _pendingAssetId = normalized.isEmpty ? null : normalized;
  }

  /// Returns and clears the queued deep-linked asset ID.
  String? consumePendingAssetId() {
    final next = _pendingAssetId;
    _pendingAssetId = null;
    return next;
  }

  /// Returns and clears the queued deep-linked organization ID, if any.
  String? consumePendingOrgId() {
    final next = _pendingOrgId;
    _pendingOrgId = null;
    return next;
  }

  /// Extracts a normalized asset ID from query (`?asset=PC-01`), hash fragment
  /// (`#/?asset=PC-01`), or path (`/asset/PC-01`).
  static String? extractAssetIdFromUri(Uri uri) {
    final directParam =
        uri.queryParameters['asset'] ?? uri.queryParameters['id'];
    if (directParam != null && directParam.trim().isNotEmpty) {
      final normalized = Equipment.normalizeAssetId(directParam);
      return normalized.isEmpty ? null : normalized;
    }

    if (uri.fragment.isNotEmpty) {
      final fragmentUri = Uri.tryParse(
        uri.fragment.startsWith('/') ? uri.fragment : '/${uri.fragment}',
      );
      if (fragmentUri != null) {
        final fragParam =
            fragmentUri.queryParameters['asset'] ??
            fragmentUri.queryParameters['id'];
        if (fragParam != null && fragParam.trim().isNotEmpty) {
          final normalized = Equipment.normalizeAssetId(fragParam);
          return normalized.isEmpty ? null : normalized;
        }
      }
    }

    final segments = uri.pathSegments;
    for (var i = 0; i < segments.length - 1; i++) {
      if (segments[i].toLowerCase() == 'asset' &&
          segments[i + 1].trim().isNotEmpty) {
        final normalized = Equipment.normalizeAssetId(segments[i + 1]);
        return normalized.isEmpty ? null : normalized;
      }
    }

    return null;
  }

  /// Extracts an optional lowercase organization ID from query (`?org=acme`)
  /// or hash fragment (`#/?org=acme`).
  static String? extractOrgIdFromUri(Uri uri) {
    final directParam = uri.queryParameters['org'];
    if (directParam != null && directParam.trim().isNotEmpty) {
      final normalized = directParam.trim().toLowerCase();
      return AppConfig.orgIdPattern.hasMatch(normalized) ? normalized : null;
    }

    if (uri.fragment.isNotEmpty) {
      final fragmentUri = Uri.tryParse(
        uri.fragment.startsWith('/') ? uri.fragment : '/${uri.fragment}',
      );
      if (fragmentUri != null) {
        final fragParam = fragmentUri.queryParameters['org'];
        if (fragParam != null && fragParam.trim().isNotEmpty) {
          final normalized = fragParam.trim().toLowerCase();
          return AppConfig.orgIdPattern.hasMatch(normalized)
              ? normalized
              : null;
        }
      }
    }

    return null;
  }
}
