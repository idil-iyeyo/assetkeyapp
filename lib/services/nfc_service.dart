import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:nfc_manager/ndef_record.dart';
import 'package:nfc_manager/nfc_manager.dart';
import 'package:nfc_manager_ndef/nfc_manager_ndef.dart';
import 'package:assetkeyapp/models/equipment.dart';
import 'package:assetkeyapp/services/deep_link_service.dart';

/// Device NFC hardware availability state.
enum NfcHardwareState {
  enabled,
  disabled,
  unsupported,
}

/// Contactless NDEF NFC reader/writer service for NTAG213 equipment tags.
///
/// Uses a dedicated native Android MethodChannel (`com.assetkey.facility/nfc`)
/// for reliable reader mode, presence-check delay, foreground-dispatch fallback,
/// lifecycle re-arming, and `NdefFormatable` support on devices such as the
/// Sony Xperia XZ3. iOS continues to use `nfc_manager`.
class NfcService {
  static const String _defaultLangCode = 'en';
  static const MethodChannel _androidChannel = MethodChannel(
    'com.assetkey.facility/nfc',
  );

  /// NFC Forum URI RTD-URI prefix table (code byte -> prefix string).
  static const List<String> _uriPrefixes = <String>[
    '',
    'http://www.',
    'https://www.',
    'http://',
    'https://',
    'tel:',
    'mailto:',
    'ftp://anonymous:anonymous@',
    'ftp://ftp.',
    'ftps://',
    'sftp://',
    'smb://',
    'nfs://',
    'ftp://',
    'dav://',
    'news:',
    'telnet://',
    'imap:',
    'rtsp://',
    'urn:',
    'pop:',
    'sip:',
    'sips:',
    'tftp:',
    'btspp://',
    'btl2cap://',
    'btgoep://',
    'tcpobex://',
    'irdaobex://',
    'file://',
    'urn:epc:id:',
    'urn:epc:tag:',
    'urn:epc:pat:',
    'urn:epc:raw:',
    'urn:epc:',
    'urn:nfc:',
  ];

  final StreamController<String> _ambientAssetController =
      StreamController<String>.broadcast();

  bool _androidHandlerRegistered = false;
  ValueChanged<String>? _onReadAssetId;
  ValueChanged<String>? _onReadError;
  String? _pendingWriteAssetId;
  ValueChanged<String>? _onWriteSuccess;
  ValueChanged<String>? _onWriteError;

  bool get _useAndroidNative =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Broadcast stream of Asset IDs discovered while no explicit read/write
  /// session is active (e.g., passive foreground dispatch when the Scan sheet
  /// is closed).
  Stream<String> get onAmbientAssetIdRead => _ambientAssetController.stream;

  void _ensureAndroidHandler() {
    if (!_useAndroidNative || _androidHandlerRegistered) return;
    _androidChannel.setMethodCallHandler(_handleAndroidCallback);
    _androidHandlerRegistered = true;
  }

  Future<void> _handleAndroidCallback(MethodCall call) async {
    switch (call.method) {
      case 'onTagRead':
        final rawArgs = call.arguments;
        if (rawArgs is Map) {
          _processAndroidTagPayload(Map<String, dynamic>.from(rawArgs));
        }
      case 'onWriteResult':
        final rawArgs = call.arguments;
        if (rawArgs is Map) {
          await _processAndroidWriteResult(Map<String, dynamic>.from(rawArgs));
        }
    }
  }

  void _processAndroidTagPayload(Map<String, dynamic> payload) {
    final isNdef = payload['isNdef'] == true;
    final isFormatable = payload['isFormatable'] == true;
    final uid = (payload['uid'] as String?)?.trim() ?? '';
    final uidLabel = uid.isNotEmpty ? 'UID $uid' : 'unknown UID';
    final readError = (payload['readError'] as String?)?.trim();
    final rawRecords = payload['records'];

    final hasActiveRead = _onReadAssetId != null;
    final hasActiveWrite = _onWriteSuccess != null;

    if (!hasActiveRead && !hasActiveWrite) {
      if (readError != null && readError.isNotEmpty) return;
      final message = _buildNdefMessageFromRaw(rawRecords);
      if (message == null || message.records.isEmpty) return;
      final assetId = decodeAssetIdFromMessage(message);
      if (assetId != null && assetId.isNotEmpty) {
        HapticFeedback.heavyImpact().ignore();
        _ambientAssetController.add(assetId);
      }
      return;
    }

    if (!hasActiveRead) return;

    if (readError != null && readError.isNotEmpty) {
      _onReadError?.call(readError);
      return;
    }

    final message = _buildNdefMessageFromRaw(rawRecords);
    if (!isNdef) {
      _onReadError?.call('Tag detected ($uidLabel) is not NDEF formatted.');
      return;
    }
    if (message == null || message.records.isEmpty) {
      final hint = isFormatable || isNdef
          ? 'Blank NTAG detected ($uidLabel) — no Asset ID written yet.'
          : 'Tag detected ($uidLabel) contains no NDEF records.';
      _onReadError?.call(hint);
      return;
    }

    final assetId = decodeAssetIdFromMessage(message);
    if (assetId == null || assetId.isEmpty) {
      _onReadError?.call(
        'Tag detected ($uidLabel), but no Asset ID could be decoded.',
      );
      return;
    }

    HapticFeedback.heavyImpact().ignore();
    _onReadAssetId?.call(assetId);
  }

  Future<void> _processAndroidWriteResult(Map<String, dynamic> result) async {
    final success = result['success'] == true;
    final assetId = _pendingWriteAssetId;
    if (success && assetId != null) {
      final callback = _onWriteSuccess;
      HapticFeedback.heavyImpact().ignore();
      await stopSession();
      callback?.call(assetId);
      return;
    }

    final errorMessage = (result['error'] as String?)?.trim();
    _onWriteError?.call(
      errorMessage != null && errorMessage.isNotEmpty
          ? errorMessage
          : 'NFC write failed. Hold the tag steady and try again.',
    );
  }

  NdefMessage? _buildNdefMessageFromRaw(dynamic rawRecords) {
    if (rawRecords is! List) return null;
    final records = <NdefRecord>[];
    for (final entry in rawRecords) {
      if (entry is! Map) continue;
      final tnfInt = (entry['tnf'] as num?)?.toInt() ?? 0;
      final tnf = _mapAndroidTnf(tnfInt);
      final type = entry['type'] is Uint8List
          ? entry['type'] as Uint8List
          : Uint8List(0);
      final id = entry['id'] is Uint8List
          ? entry['id'] as Uint8List
          : Uint8List(0);
      final payload = entry['payload'] is Uint8List
          ? entry['payload'] as Uint8List
          : Uint8List(0);
      records.add(
        NdefRecord(
          typeNameFormat: tnf,
          type: type,
          identifier: id,
          payload: payload,
        ),
      );
    }
    return NdefMessage(records: records);
  }

  static TypeNameFormat _mapAndroidTnf(int tnf) {
    return switch (tnf) {
      0 => TypeNameFormat.empty,
      1 => TypeNameFormat.wellKnown,
      2 => TypeNameFormat.media,
      3 => TypeNameFormat.absoluteUri,
      4 => TypeNameFormat.external,
      5 => TypeNameFormat.unknown,
      6 => TypeNameFormat.unchanged,
      _ => TypeNameFormat.unknown,
    };
  }

  static int _tnfToAndroidInt(TypeNameFormat tnf) {
    return switch (tnf) {
      TypeNameFormat.empty => 0,
      TypeNameFormat.wellKnown => 1,
      TypeNameFormat.media => 2,
      TypeNameFormat.absoluteUri => 3,
      TypeNameFormat.external => 4,
      TypeNameFormat.unknown => 5,
      TypeNameFormat.unchanged => 6,
    };
  }

  /// Checks whether device NFC is supported and enabled without throwing on
  /// simulators, desktop, or unsupported hardware.
  Future<NfcHardwareState> checkAvailability() async {
    if (_useAndroidNative) {
      _ensureAndroidHandler();
      try {
        final raw = await _androidChannel.invokeMethod<String>(
          'checkAvailability',
        );
        return switch (raw) {
          'enabled' => NfcHardwareState.enabled,
          'disabled' => NfcHardwareState.disabled,
          _ => NfcHardwareState.unsupported,
        };
      } on MissingPluginException {
        return NfcHardwareState.unsupported;
      } on PlatformException {
        return NfcHardwareState.unsupported;
      } on UnsupportedError {
        return NfcHardwareState.unsupported;
      } catch (_) {
        return NfcHardwareState.unsupported;
      }
    }

    try {
      final availability = await NfcManager.instance.checkAvailability();
      return switch (availability) {
        NfcAvailability.enabled => NfcHardwareState.enabled,
        NfcAvailability.disabled => NfcHardwareState.disabled,
        NfcAvailability.unsupported => NfcHardwareState.unsupported,
      };
    } on MissingPluginException {
      return NfcHardwareState.unsupported;
    } on PlatformException {
      return NfcHardwareState.unsupported;
    } on UnsupportedError {
      return NfcHardwareState.unsupported;
    } catch (_) {
      return NfcHardwareState.unsupported;
    }
  }

  /// Opens the platform NFC settings screen when available (Android).
  Future<void> openNfcSettings() async {
    if (!_useAndroidNative) return;
    _ensureAndroidHandler();
    try {
      await _androidChannel.invokeMethod<void>('openNfcSettings');
    } catch (_) {
      // Ignore on unsupported runtimes or tests.
    }
  }

  /// Consumes an NFC tag payload that launched the Android app from cold start.
  Future<String?> consumeInitialAssetId() async {
    if (!_useAndroidNative) return null;
    _ensureAndroidHandler();
    try {
      final raw = await _androidChannel.invokeMethod<Map<dynamic, dynamic>>(
        'consumeInitialTag',
      );
      if (raw == null) return null;
      final message = _buildNdefMessageFromRaw(raw['records']);
      if (message == null || message.records.isEmpty) return null;
      return decodeAssetIdFromMessage(message);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Encodes an uppercase [assetId] into a standard NFC Forum Well-Known RTD-Text record.
  NdefRecord encodeNdefTextRecord(String assetId) {
    final normalizedId = Equipment.normalizeAssetId(assetId);
    final langBytes = utf8.encode(_defaultLangCode);
    final textBytes = utf8.encode(normalizedId);
    final statusByte = langBytes.length & 0x3F;

    final payload = Uint8List.fromList(<int>[
      statusByte,
      ...langBytes,
      ...textBytes,
    ]);

    return NdefRecord(
      typeNameFormat: TypeNameFormat.wellKnown,
      type: Uint8List.fromList(<int>[0x54]), // 'T' (RTD-Text)
      identifier: Uint8List(0),
      payload: payload,
    );
  }

  /// Encodes a web deep-link URL (`?asset=<ID>`) into an NDEF RTD-URI record
  /// readable by both Android AssetKey and iPhone native background NFC.
  NdefRecord encodeNdefUriRecord({
    required String baseUrl,
    required String assetId,
  }) {
    final normalizedId = Equipment.normalizeAssetId(assetId);
    final base = Uri.parse(baseUrl);
    final targetUri = base.replace(
      queryParameters: <String, String>{
        ...base.queryParameters,
        'asset': normalizedId,
      },
    ).toString();

    var prefixCode = 0;
    var remainder = targetUri;
    for (var i = 1; i < _uriPrefixes.length; i++) {
      final prefix = _uriPrefixes[i];
      if (targetUri.startsWith(prefix)) {
        prefixCode = i;
        remainder = targetUri.substring(prefix.length);
        break;
      }
    }

    final payload = Uint8List.fromList(<int>[
      prefixCode,
      ...utf8.encode(remainder),
    ]);

    return NdefRecord(
      typeNameFormat: TypeNameFormat.wellKnown,
      type: Uint8List.fromList(<int>[0x55]), // 'U' (RTD-URI)
      identifier: Uint8List(0),
      payload: payload,
    );
  }

  /// Extracts and normalizes the highest-priority valid `assetId` string from an [NdefMessage].
  ///
  /// Priority order:
  /// 1. Well-Known RTD-Text (`'T'`) and Well-Known RTD-URI (`'U'`)
  /// 2. `TypeNameFormat.absoluteUri`
  /// 3. `TypeNameFormat.media` (e.g., `text/plain`)
  /// 4. `TypeNameFormat.external` (excluding Android Application Records `android.com:pkg`)
  String? decodeAssetIdFromMessage(NdefMessage message) {
    final records = message.records;

    // Pass 1: Well-Known RTD-Text & RTD-URI
    for (final record in records) {
      if (_isWellKnownText(record) || _isWellKnownUri(record)) {
        final decoded = _decodeRecordText(record);
        if (decoded != null) {
          final cleaned = _cleanDecodedText(decoded);
          if (cleaned.isNotEmpty) return Equipment.normalizeAssetId(cleaned);
        }
      }
    }

    // Pass 2: Absolute URI records
    for (final record in records) {
      if (record.typeNameFormat == TypeNameFormat.absoluteUri) {
        final decoded = _decodeRecordText(record);
        if (decoded != null) {
          final cleaned = _cleanDecodedText(decoded);
          if (cleaned.isNotEmpty) return Equipment.normalizeAssetId(cleaned);
        }
      }
    }

    // Pass 3: Media records (e.g. text/plain)
    for (final record in records) {
      if (record.typeNameFormat == TypeNameFormat.media) {
        final decoded = _decodeRecordText(record);
        if (decoded != null) {
          final cleaned = _cleanDecodedText(decoded);
          if (cleaned.isNotEmpty) return Equipment.normalizeAssetId(cleaned);
        }
      }
    }

    // Pass 4: External / other well-known records, skipping AAR (android.com:pkg)
    for (final record in records) {
      if (_isAndroidApplicationRecord(record)) continue;
      if (record.typeNameFormat == TypeNameFormat.external ||
          record.typeNameFormat == TypeNameFormat.wellKnown) {
        final decoded = _decodeRecordText(record);
        if (decoded != null) {
          final cleaned = _cleanDecodedText(decoded);
          if (cleaned.isNotEmpty) return Equipment.normalizeAssetId(cleaned);
        }
      }
    }

    return null;
  }

  static bool _isWellKnownText(NdefRecord record) =>
      record.typeNameFormat == TypeNameFormat.wellKnown &&
      record.type.length == 1 &&
      record.type.first == 0x54;

  static bool _isWellKnownUri(NdefRecord record) =>
      record.typeNameFormat == TypeNameFormat.wellKnown &&
      record.type.length == 1 &&
      record.type.first == 0x55;

  static bool _isAndroidApplicationRecord(NdefRecord record) {
    if (record.typeNameFormat != TypeNameFormat.external) return false;
    final typeString = utf8.decode(record.type, allowMalformed: true).trim();
    return typeString == 'android.com:pkg';
  }

  static String _cleanDecodedText(String raw) {
    return raw
        .replaceAll('\u0000', '')
        .replaceAll(RegExp(r'[\r\n]+'), ' ')
        .trim();
  }

  static String? _decodeUtf16(Uint8List bytes) {
    if (bytes.length < 2) return null;
    var start = 0;
    var bigEndian = true;
    if (bytes[0] == 0xFE && bytes[1] == 0xFF) {
      start = 2;
      bigEndian = true;
    } else if (bytes[0] == 0xFF && bytes[1] == 0xFE) {
      start = 2;
      bigEndian = false;
    }

    final codeUnits = <int>[];
    for (var i = start; i + 1 < bytes.length; i += 2) {
      final high = bigEndian ? bytes[i] : bytes[i + 1];
      final low = bigEndian ? bytes[i + 1] : bytes[i];
      codeUnits.add((high << 8) | low);
    }
    if (codeUnits.isEmpty) return null;
    return String.fromCharCodes(codeUnits);
  }

  String? _decodeUriString(String rawUri) {
    final cleaned = _cleanDecodedText(rawUri);
    if (cleaned.isEmpty) return null;
    final parsed = Uri.tryParse(cleaned);
    if (parsed != null) {
      final fromUri = DeepLinkService.extractAssetIdFromUri(parsed);
      if (fromUri != null) return fromUri;
    }
    return cleaned;
  }

  String? _decodeRecordText(NdefRecord record) {
    final payload = record.payload;

    // Standard NFC Forum Well-Known RTD-Text ('T' = 0x54)
    if (_isWellKnownText(record)) {
      if (payload.isEmpty) return null;
      final statusByte = payload.first;
      final isUtf16 = (statusByte & 0x80) != 0;
      final langCodeLength = statusByte & 0x3F;
      final textStart = 1 + langCodeLength;
      if (textStart >= payload.length) return null;
      final textBytes = payload.sublist(textStart);
      if (isUtf16) {
        return _decodeUtf16(textBytes);
      }
      return utf8.decode(textBytes, allowMalformed: true);
    }

    // Standard NFC Forum Well-Known RTD-URI ('U' = 0x55)
    if (_isWellKnownUri(record)) {
      if (payload.isEmpty) return null;
      final prefixCode = payload.first;
      final prefix = prefixCode < _uriPrefixes.length
          ? _uriPrefixes[prefixCode]
          : '';
      final rest = utf8.decode(payload.sublist(1), allowMalformed: true);
      return _decodeUriString('$prefix$rest');
    }

    // Absolute URI record: URI is encoded in `type` (or fallback `payload`)
    if (record.typeNameFormat == TypeNameFormat.absoluteUri) {
      final typeUri = record.type.isNotEmpty
          ? utf8.decode(record.type, allowMalformed: true)
          : '';
      if (typeUri.trim().isNotEmpty) {
        return _decodeUriString(typeUri);
      }
      if (payload.isEmpty) return null;
      return _decodeUriString(utf8.decode(payload, allowMalformed: true));
    }

    if (payload.isEmpty) return null;

    // Fallback for plain MIME text/plain records or external text payloads
    if (record.typeNameFormat == TypeNameFormat.media ||
        record.typeNameFormat == TypeNameFormat.external ||
        record.typeNameFormat == TypeNameFormat.wellKnown) {
      if (_isAndroidApplicationRecord(record)) return null;
      return utf8.decode(payload, allowMalformed: true);
    }

    return null;
  }

  /// Starts an NDEF read session and reports decoded uppercase `assetId` values.
  Future<void> startReadSession({
    required ValueChanged<String> onAssetIdRead,
    required ValueChanged<String> onStatusUpdate,
    required ValueChanged<String> onError,
  }) async {
    final state = await checkAvailability();
    if (state == NfcHardwareState.unsupported) {
      onError('NFC hardware is unavailable on this device.');
      return;
    }
    if (state == NfcHardwareState.disabled) {
      onError('NFC radio is disabled. Enable NFC in device settings.');
      return;
    }

    if (_useAndroidNative) {
      _ensureAndroidHandler();
      _onReadAssetId = onAssetIdRead;
      _onReadError = onError;
      _pendingWriteAssetId = null;
      _onWriteSuccess = null;
      _onWriteError = null;
      try {
        await _androidChannel.invokeMethod<void>('startReadSession');
        onStatusUpdate('LISTENING // HOLD TAG NEAR BACK CENTER ANTENNA');
      } on MissingPluginException {
        onError('NFC plugin unavailable in current runtime.');
      } on UnsupportedError {
        onError('NFC unsupported on this platform.');
      } catch (e) {
        onError('Unable to start NFC listener: $e');
      }
      return;
    }

    onStatusUpdate('LISTENING // HOLD NEAR NTAG213 TAG');

    try {
      await NfcManager.instance.startSession(
        pollingOptions: const <NfcPollingOption>{
          NfcPollingOption.iso14443,
          NfcPollingOption.iso15693,
        },
        alertMessageIos: 'Hold iPhone near equipment NTAG213 tag.',
        onDiscovered: (NfcTag tag) async {
          try {
            final ndef = Ndef.from(tag);
            if (ndef == null) {
              await NfcManager.instance.stopSession(
                errorMessageIos: 'Tag is not NDEF formatted.',
              );
              onError('Tag is not NDEF compatible.');
              return;
            }

            final cached = ndef.cachedMessage;
            final message = (cached != null && cached.records.isNotEmpty)
                ? cached
                : await ndef.read();
            if (message == null || message.records.isEmpty) {
              await NfcManager.instance.stopSession(
                errorMessageIos: 'Empty NDEF tag.',
              );
              onError('Tag contains no NDEF asset ID records.');
              return;
            }

            final assetId = decodeAssetIdFromMessage(message);
            if (assetId == null || assetId.isEmpty) {
              await NfcManager.instance.stopSession(
                errorMessageIos: 'Unreadable asset ID.',
              );
              onError('Unable to decode Asset ID from NDEF payload.');
              return;
            }

            HapticFeedback.heavyImpact().ignore();
            await NfcManager.instance.stopSession(
              alertMessageIos: 'Asset $assetId acquired.',
            );
            onAssetIdRead(assetId);
          } catch (e) {
            await _safeStopSession(errorMessageIos: 'NFC read error.');
            onError('NFC read failed: $e');
          }
        },
        onSessionErrorIos: (error) {
          onError('NFC session interrupted: ${error.message}');
        },
      );
    } on MissingPluginException {
      onError('NFC plugin unavailable in current runtime.');
    } on UnsupportedError {
      onError('NFC unsupported on this platform.');
    } catch (e) {
      onError('Unable to start NFC listener: $e');
    }
  }

  /// Writes an uppercase `assetId` NDEF text record onto an NTAG213 tag.
  Future<void> startWriteSession({
    required String assetId,
    required ValueChanged<String> onWriteSuccess,
    required ValueChanged<String> onError,
  }) async {
    final normalizedId = Equipment.normalizeAssetId(assetId);
    if (normalizedId.isEmpty) {
      onError('Enter a valid Asset ID before writing to tag.');
      return;
    }

    final state = await checkAvailability();
    if (state == NfcHardwareState.unsupported) {
      onError('NFC hardware is unavailable on this device.');
      return;
    }
    if (state == NfcHardwareState.disabled) {
      onError('NFC radio is disabled. Enable NFC in device settings.');
      return;
    }

    if (_useAndroidNative) {
      _ensureAndroidHandler();
      final record = encodeNdefTextRecord(normalizedId);
      _onReadAssetId = null;
      _onReadError = null;
      _pendingWriteAssetId = normalizedId;
      _onWriteSuccess = onWriteSuccess;
      _onWriteError = onError;
      try {
        await _androidChannel.invokeMethod<void>(
          'startWriteSession',
          <String, dynamic>{
            'records': <Map<String, dynamic>>[
              <String, dynamic>{
                'tnf': _tnfToAndroidInt(record.typeNameFormat),
                'type': record.type,
                'id': record.identifier,
                'payload': record.payload,
              },
            ],
          },
        );
      } on MissingPluginException {
        onError('NFC plugin unavailable in current runtime.');
      } on UnsupportedError {
        onError('NFC unsupported on this platform.');
      } catch (e) {
        onError('Unable to start NFC writer: $e');
      }
      return;
    }

    try {
      await NfcManager.instance.startSession(
        pollingOptions: const <NfcPollingOption>{
          NfcPollingOption.iso14443,
          NfcPollingOption.iso15693,
        },
        alertMessageIos:
            'Hold iPhone near blank NTAG213 tag to encode $normalizedId.',
        onDiscovered: (NfcTag tag) async {
          try {
            final ndef = Ndef.from(tag);
            if (ndef == null) {
              await NfcManager.instance.stopSession(
                errorMessageIos: 'Tag does not support NDEF.',
              );
              onError('Tag is not NDEF compatible.');
              return;
            }

            if (!ndef.isWritable) {
              await NfcManager.instance.stopSession(
                errorMessageIos: 'Tag is write-protected.',
              );
              onError('NTAG213 tag is read-only / locked.');
              return;
            }

            final message = NdefMessage(
              records: <NdefRecord>[encodeNdefTextRecord(normalizedId)],
            );

            await ndef.write(message: message);
            HapticFeedback.heavyImpact().ignore();
            await NfcManager.instance.stopSession(
              alertMessageIos: 'Encoded $normalizedId onto NTAG213 tag.',
            );
            onWriteSuccess(normalizedId);
          } catch (e) {
            await _safeStopSession(errorMessageIos: 'NFC write error.');
            onError('NFC write failed: $e');
          }
        },
        onSessionErrorIos: (error) {
          onError('NFC write session error: ${error.message}');
        },
      );
    } on MissingPluginException {
      onError('NFC plugin unavailable in current runtime.');
    } on UnsupportedError {
      onError('NFC unsupported on this platform.');
    } catch (e) {
      onError('Unable to start NFC writer: $e');
    }
  }

  Future<void> stopSession() async {
    _onReadAssetId = null;
    _onReadError = null;
    _pendingWriteAssetId = null;
    _onWriteSuccess = null;
    _onWriteError = null;

    if (_useAndroidNative) {
      _ensureAndroidHandler();
      try {
        await _androidChannel.invokeMethod<void>('stopSession');
      } catch (_) {
        // Ignore stop calls when no active session exists or in tests.
      }
      return;
    }

    await _safeStopSession();
  }

  Future<void> _safeStopSession({String? errorMessageIos}) async {
    try {
      await NfcManager.instance.stopSession(errorMessageIos: errorMessageIos);
    } catch (_) {
      // Ignore stop calls when no active session exists or platform lacks NFC.
    }
  }
}
