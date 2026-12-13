import 'dart:convert';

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
class NfcService {
  static const String _defaultLangCode = 'en';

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

  /// Checks whether device NFC is supported and enabled without throwing on
  /// simulators, desktop, or unsupported hardware.
  Future<NfcHardwareState> checkAvailability() async {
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

  /// Extracts and normalizes the first valid `assetId` string from an [NdefMessage].
  String? decodeAssetIdFromMessage(NdefMessage message) {
    for (final record in message.records) {
      final decoded = _decodeRecordText(record);
      if (decoded != null && decoded.trim().isNotEmpty) {
        return Equipment.normalizeAssetId(decoded);
      }
    }
    return null;
  }

  String? _decodeRecordText(NdefRecord record) {
    final payload = record.payload;
    if (payload.isEmpty) return null;

    // Standard NFC Forum Well-Known RTD-Text ('T' = 0x54)
    if (record.typeNameFormat == TypeNameFormat.wellKnown &&
        record.type.length == 1 &&
        record.type.first == 0x54) {
      final statusByte = payload.first;
      final isUtf16 = (statusByte & 0x80) != 0;
      final langCodeLength = statusByte & 0x3F;
      final textStart = 1 + langCodeLength;
      if (textStart >= payload.length) return null;
      final textBytes = payload.sublist(textStart);
      if (isUtf16) {
        return String.fromCharCodes(textBytes);
      }
      return utf8.decode(textBytes, allowMalformed: true);
    }

    // Standard NFC Forum Well-Known RTD-URI ('U' = 0x55)
    if (record.typeNameFormat == TypeNameFormat.wellKnown &&
        record.type.length == 1 &&
        record.type.first == 0x55) {
      final prefixCode = payload.first;
      final prefix = prefixCode < _uriPrefixes.length
          ? _uriPrefixes[prefixCode]
          : '';
      final rest = utf8.decode(payload.sublist(1), allowMalformed: true);
      final fullUri = '$prefix$rest';
      final parsed = Uri.tryParse(fullUri);
      if (parsed != null) {
        final fromUri = DeepLinkService.extractAssetIdFromUri(parsed);
        if (fromUri != null) return fromUri;
      }
      return fullUri.trim().isEmpty ? null : fullUri;
    }

    // Fallback for plain MIME text/plain records or external text payloads
    if (record.typeNameFormat == TypeNameFormat.media ||
        record.typeNameFormat == TypeNameFormat.external ||
        record.typeNameFormat == TypeNameFormat.wellKnown) {
      return utf8.decode(payload, allowMalformed: true);
    }

    return null;
  }

  /// Starts an NDEF read session and returns the decoded uppercase `assetId`.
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

            final message = ndef.cachedMessage ?? await ndef.read();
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

    try {
      await NfcManager.instance.startSession(
        pollingOptions: const <NfcPollingOption>{
          NfcPollingOption.iso14443,
          NfcPollingOption.iso15693,
        },
        alertMessageIos: 'Hold iPhone near blank NTAG213 tag to encode $normalizedId.',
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

  Future<void> stopSession() => _safeStopSession();

  Future<void> _safeStopSession({String? errorMessageIos}) async {
    try {
      await NfcManager.instance.stopSession(errorMessageIos: errorMessageIos);
    } catch (_) {
      // Ignore stop calls when no active session exists or platform lacks NFC.
    }
  }
}
