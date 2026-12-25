package com.assetkey.facility

import android.app.PendingIntent
import android.content.Intent
import android.nfc.NdefMessage
import android.nfc.NdefRecord
import android.nfc.NfcAdapter
import android.nfc.Tag
import android.nfc.TagLostException
import android.nfc.tech.Ndef
import android.nfc.tech.NdefFormatable
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.IOException
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    companion object {
        private const val NFC_CHANNEL = "com.assetkey.facility/nfc"
        private const val READER_PRESENCE_CHECK_DELAY_MS = 250
        private const val READ_DEBOUNCE_MS = 800L
    }

    private enum class NfcMode {
        IDLE,
        READ,
        WRITE,
    }

    private var nfcChannel: MethodChannel? = null
    private var nfcAdapter: NfcAdapter? = null
    private var nfcMode: NfcMode = NfcMode.IDLE
    private var isActivityResumed: Boolean = false
    private var pendingWriteMessage: NdefMessage? = null
    private var pendingInitialTagPayload: Map<String, Any?>? = null
    private var lastReadUid: String? = null
    private var lastReadTimestampMs: Long = 0L
    private val nfcExecutor: ExecutorService = Executors.newSingleThreadExecutor()

    private val readerCallback = NfcAdapter.ReaderCallback { tag ->
        if (tag == null) return@ReaderCallback
        when (nfcMode) {
            NfcMode.WRITE -> {
                val message = pendingWriteMessage ?: return@ReaderCallback
                writeTagMessage(tag, message)
            }
            NfcMode.READ -> {
                val uid = formatTagUid(tag)
                val now = System.currentTimeMillis()
                if (uid.isNotEmpty() && uid == lastReadUid && (now - lastReadTimestampMs) < READ_DEBOUNCE_MS) {
                    return@ReaderCallback
                }
                lastReadUid = uid
                lastReadTimestampMs = now
                val payload = readTagPayload(tag = tag, intentMessages = null, source = "readerMode")
                dispatchTagRead(payload, isLaunch = false)
            }
            NfcMode.IDLE -> Unit
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        nfcAdapter = NfcAdapter.getDefaultAdapter(this)
        handleNfcIntent(intent, isLaunch = true)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        nfcAdapter = NfcAdapter.getDefaultAdapter(this)
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, NFC_CHANNEL)
        channel.setMethodCallHandler(::handleMethodCall)
        nfcChannel = channel
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleNfcIntent(intent, isLaunch = false)
    }

    override fun onResume() {
        super.onResume()
        isActivityResumed = true
        nfcAdapter = NfcAdapter.getDefaultAdapter(this)
        // Post onto the decor view queue to avoid Android 10 / Xperia XZ3
        // foreground-observer race conditions when enabling reader mode.
        window.decorView.post {
            if (isActivityResumed) {
                applyNfcMode()
            }
        }
    }

    override fun onPause() {
        isActivityResumed = false
        val adapter = nfcAdapter
        if (adapter != null) {
            runCatching { adapter.disableReaderMode(this) }
            runCatching { adapter.disableForegroundDispatch(this) }
        }
        super.onPause()
    }

    override fun onDestroy() {
        nfcExecutor.shutdownNow()
        super.onDestroy()
    }

    private fun handleMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "checkAvailability" -> {
                val adapter = NfcAdapter.getDefaultAdapter(this)
                nfcAdapter = adapter
                val status = when {
                    adapter == null -> "unsupported"
                    adapter.isEnabled -> "enabled"
                    else -> "disabled"
                }
                result.success(status)
            }

            "startReadSession" -> {
                nfcMode = NfcMode.READ
                pendingWriteMessage = null
                lastReadUid = null
                lastReadTimestampMs = 0L
                applyNfcModeIfResumed()
                result.success(true)
            }

            "startWriteSession" -> {
                val parsed = parseWriteMessage(call)
                if (parsed == null) {
                    result.error("invalid_args", "Missing or invalid NDEF records for write session.", null)
                    return
                }
                pendingWriteMessage = parsed
                nfcMode = NfcMode.WRITE
                applyNfcModeIfResumed()
                result.success(true)
            }

            "stopSession" -> {
                nfcMode = NfcMode.IDLE
                pendingWriteMessage = null
                applyNfcModeIfResumed()
                result.success(true)
            }

            "openNfcSettings" -> {
                openNfcSettings()
                result.success(true)
            }

            "consumeInitialTag" -> {
                val payload = pendingInitialTagPayload
                pendingInitialTagPayload = null
                result.success(payload)
            }

            else -> result.notImplemented()
        }
    }

    private fun parseWriteMessage(call: MethodCall): NdefMessage? {
        val rawRecords = call.argument<List<*>>("records") ?: return null
        if (rawRecords.isEmpty()) return null
        val records = ArrayList<NdefRecord>(rawRecords.size)
        for (entry in rawRecords) {
            val map = entry as? Map<*, *> ?: continue
            val tnf = ((map["tnf"] as? Number)?.toInt() ?: NdefRecord.TNF_EMPTY.toInt()).toShort()
            val type = map["type"] as? ByteArray ?: ByteArray(0)
            val id = map["id"] as? ByteArray ?: ByteArray(0)
            val payload = map["payload"] as? ByteArray ?: ByteArray(0)
            records.add(NdefRecord(tnf, type, id, payload))
        }
        if (records.isEmpty()) return null
        return NdefMessage(records.toTypedArray())
    }

    private fun openNfcSettings() {
        val nfcIntent = Intent(Settings.ACTION_NFC_SETTINGS)
        val started = runCatching {
            startActivity(nfcIntent)
            true
        }.getOrDefault(false)
        if (!started) {
            runCatching {
                startActivity(Intent(Settings.ACTION_WIRELESS_SETTINGS))
            }
        }
    }

    private fun applyNfcModeIfResumed() {
        if (!isActivityResumed) return
        applyNfcMode()
    }

    private fun applyNfcMode() {
        if (!isActivityResumed) return
        val adapter = nfcAdapter ?: return
        if (!adapter.isEnabled) return

        runCatching { adapter.disableReaderMode(this) }
        runCatching { adapter.disableForegroundDispatch(this) }

        if (nfcMode == NfcMode.READ || nfcMode == NfcMode.WRITE) {
            val flags = NfcAdapter.FLAG_READER_NFC_A or
                NfcAdapter.FLAG_READER_NFC_B or
                NfcAdapter.FLAG_READER_NFC_F or
                NfcAdapter.FLAG_READER_NFC_V or
                NfcAdapter.FLAG_READER_NFC_BARCODE
            val extras = Bundle().apply {
                putInt(NfcAdapter.EXTRA_READER_PRESENCE_CHECK_DELAY, READER_PRESENCE_CHECK_DELAY_MS)
            }
            val enabled = runCatching {
                adapter.enableReaderMode(this, readerCallback, flags, extras)
                true
            }.getOrDefault(false)
            if (!enabled) {
                enableForegroundDispatchCompat(adapter)
            }
        } else {
            enableForegroundDispatchCompat(adapter)
        }
    }

    private fun enableForegroundDispatchCompat(adapter: NfcAdapter) {
        val piFlags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            PendingIntent.FLAG_MUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }
        val intent = Intent(this, javaClass).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP)
        val pendingIntent = PendingIntent.getActivity(this, 0, intent, piFlags)
        runCatching {
            adapter.enableForegroundDispatch(this, pendingIntent, null, null)
        }
    }

    private fun handleNfcIntent(intent: Intent?, isLaunch: Boolean) {
        if (intent == null) return
        val action = intent.action ?: return
        if (
            action != NfcAdapter.ACTION_NDEF_DISCOVERED &&
            action != NfcAdapter.ACTION_TECH_DISCOVERED &&
            action != NfcAdapter.ACTION_TAG_DISCOVERED
        ) {
            return
        }

        val tag = extractTag(intent)
        val intentMessages = extractNdefMessages(intent)

        if (nfcMode == NfcMode.WRITE && tag != null) {
            val message = pendingWriteMessage
            if (message != null && !nfcExecutor.isShutdown) {
                nfcExecutor.execute {
                    writeTagMessage(tag, message)
                }
                return
            }
        }

        if (tag == null && intentMessages.isNullOrEmpty()) return

        if (nfcExecutor.isShutdown) return
        nfcExecutor.execute {
            val payload = readTagPayload(tag = tag, intentMessages = intentMessages, source = "intent")
            dispatchTagRead(payload, isLaunch = isLaunch)
        }
    }

    private fun dispatchTagRead(payload: Map<String, Any?>, isLaunch: Boolean) {
        runOnUiThread {
            if (isLaunch) {
                pendingInitialTagPayload = payload
            } else {
                nfcChannel?.invokeMethod("onTagRead", payload)
            }
        }
    }

    private fun readTagPayload(
        tag: Tag?,
        intentMessages: Array<NdefMessage>?,
        source: String,
    ): Map<String, Any?> {
        return try {
            val uid = tag?.let(::formatTagUid) ?: ""
            val techList = tag?.techList?.map { it.substringAfterLast('.') } ?: emptyList()
            val ndef = tag?.let { runCatching { Ndef.get(it) }.getOrNull() }
            val isFormatable = tag?.let { runCatching { NdefFormatable.get(it) != null }.getOrDefault(false) } ?: false
            val isWritable = ndef?.let { runCatching { it.isWritable }.getOrDefault(false) } ?: false

            val records = mutableListOf<Map<String, Any?>>()
            var readError: String? = null

            if (!intentMessages.isNullOrEmpty()) {
                for (message in intentMessages) {
                    for (record in message.records) {
                        records.add(recordToMap(record))
                    }
                }
            } else if (ndef != null) {
                val cached = runCatching { ndef.cachedNdefMessage }.getOrNull()
                if (cached != null && cached.records.isNotEmpty()) {
                    for (record in cached.records) {
                        records.add(recordToMap(record))
                    }
                } else {
                    try {
                        ndef.connect()
                        val liveMessage = ndef.ndefMessage
                        if (liveMessage != null) {
                            for (record in liveMessage.records) {
                                records.add(recordToMap(record))
                            }
                        }
                    } catch (e: TagLostException) {
                        readError = "Tag moved too quickly. Hold it steady against the back center of your phone and try again."
                    } catch (e: IOException) {
                        readError = "Unable to read tag: ${e.message ?: "I/O error"}. Hold steady and try again."
                    } catch (e: Exception) {
                        readError = "NFC read failed: ${e.message ?: e.javaClass.simpleName}"
                    } finally {
                        runCatching { ndef.close() }
                    }
                }
            }

            mapOf(
                "isNdef" to (ndef != null || !intentMessages.isNullOrEmpty()),
                "isFormatable" to isFormatable,
                "isWritable" to isWritable,
                "uid" to uid,
                "techList" to techList,
                "records" to records,
                "readError" to readError,
                "source" to source,
            )
        } catch (t: Throwable) {
            mapOf(
                "isNdef" to false,
                "isFormatable" to false,
                "isWritable" to false,
                "uid" to "",
                "techList" to emptyList<String>(),
                "records" to emptyList<Map<String, Any?>>(),
                "readError" to "NFC read error: ${t.message ?: t.javaClass.simpleName}",
                "source" to source,
            )
        }
    }

    private fun writeTagMessage(tag: Tag, message: NdefMessage) {
        val resultMap: Map<String, Any?> = try {
            val ndef = runCatching { Ndef.get(tag) }.getOrNull()
            if (ndef != null) {
                val isWritable = runCatching { ndef.isWritable }.getOrDefault(false)
                if (!isWritable) {
                    mapOf(
                        "success" to false,
                        "formatted" to false,
                        "error" to "Tag is read-only / write-protected.",
                    )
                } else {
                    val maxSize = runCatching { ndef.maxSize }.getOrDefault(0)
                    val requiredSize = message.toByteArray().size
                    if (maxSize > 0 && requiredSize > maxSize) {
                        mapOf(
                            "success" to false,
                            "formatted" to false,
                            "error" to "Tag capacity ($maxSize bytes) is too small for this Asset ID.",
                        )
                    } else {
                        try {
                            ndef.connect()
                            ndef.writeNdefMessage(message)
                            mapOf(
                                "success" to true,
                                "formatted" to false,
                                "error" to null,
                            )
                        } finally {
                            runCatching { ndef.close() }
                        }
                    }
                }
            } else {
                val formatable = runCatching { NdefFormatable.get(tag) }.getOrNull()
                if (formatable != null) {
                    try {
                        formatable.connect()
                        formatable.format(message)
                        mapOf(
                            "success" to true,
                            "formatted" to true,
                            "error" to null,
                        )
                    } finally {
                        runCatching { formatable.close() }
                    }
                } else {
                    mapOf(
                        "success" to false,
                        "formatted" to false,
                        "error" to "Tag is not NDEF compatible or formatable.",
                    )
                }
            }
        } catch (e: TagLostException) {
            mapOf(
                "success" to false,
                "formatted" to false,
                "error" to "Tag moved too quickly. Hold it steady against the back center of your phone and try again.",
            )
        } catch (e: IOException) {
            mapOf(
                "success" to false,
                "formatted" to false,
                "error" to "NFC write failed: ${e.message ?: "I/O error"}. Hold steady and try again.",
            )
        } catch (t: Throwable) {
            mapOf(
                "success" to false,
                "formatted" to false,
                "error" to "NFC write failed: ${t.message ?: t.javaClass.simpleName}",
            )
        }

        runOnUiThread {
            nfcChannel?.invokeMethod("onWriteResult", resultMap)
        }
    }

    private fun recordToMap(record: NdefRecord): Map<String, Any?> {
        return mapOf(
            "tnf" to record.tnf.toInt(),
            "type" to record.type,
            "id" to record.id,
            "payload" to record.payload,
        )
    }

    private fun formatTagUid(tag: Tag): String {
        val id = tag.id ?: return ""
        return id.joinToString(":") { "%02X".format(it) }
    }

    private fun extractTag(intent: Intent): Tag? {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableExtra(NfcAdapter.EXTRA_TAG, Tag::class.java)
        } else {
            @Suppress("DEPRECATION")
            intent.getParcelableExtra(NfcAdapter.EXTRA_TAG)
        }
    }

    private fun extractNdefMessages(intent: Intent): Array<NdefMessage>? {
        val rawArray = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableArrayExtra(NfcAdapter.EXTRA_NDEF_MESSAGES, NdefMessage::class.java)
        } else {
            @Suppress("DEPRECATION")
            intent.getParcelableArrayExtra(NfcAdapter.EXTRA_NDEF_MESSAGES)
        } ?: return null

        val messages = rawArray.filterIsInstance<NdefMessage>()
        return if (messages.isEmpty()) null else messages.toTypedArray()
    }
}
