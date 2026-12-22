package com.takatracker.app

import android.Manifest
import android.app.Activity
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * In-process MethodChannel for SMS ingestion. Isolated from MainActivity so
 * the SMS permission surface is easy to strip for Play Store builds.
 *
 * Security invariants enforced natively (cannot be bypassed by Dart callers
 * and unreachable by other apps because MethodChannel is strictly in-process):
 *  1. Hardcoded sender allowlist — only bKash, DBBL/Rocket/Nexus, and Meghna
 *     Bank senders are ever read; arbitrary/empty sender filters are ignored.
 *  2. Native OTP/PIN/security-code blocker — any OTP or verification message
 *     (English or Bangla) is dropped here and NEVER crosses into Dart memory
 *     or touches SQLite.
 *  3. Native 30-day pre-install floor — messages older than
 *     (firstInstallTime - 30 days) are never returned.
 *  4. Least privilege — requests READ_SMS only (no RECEIVE_SMS, no exported
 *     BroadcastReceiver/ContentProvider/Service).
 *  5. Zero logging of SMS bodies.
 */
class SmsChannel(private val activity: Activity) {
    private var pending: MethodChannel.Result? = null

    fun register(engine: FlutterEngine) {
        MethodChannel(engine.dartExecutor.binaryMessenger, "com.takatracker.app/sms")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "hasPermission" -> result.success(granted())
                    "requestPermission" -> {
                        if (granted()) {
                            result.success(true)
                        } else if (pending != null) {
                            result.error("BUSY", "Permission request in progress", null)
                        } else {
                            pending = result
                            ActivityCompat.requestPermissions(
                                activity,
                                arrayOf(Manifest.permission.READ_SMS),
                                REQ
                            )
                        }
                    }
                    "firstInstallTime" -> result.success(getFirstInstallTimeMs())
                    "readSince" -> {
                        if (!granted()) {
                            result.error("NO_PERMISSION", "READ_SMS not granted", null)
                            return@setMethodCallHandler
                        }
                        val requestedSince = (call.argument<Number>("sinceMs") ?: 0).toLong()
                        val installMs = getFirstInstallTimeMs()
                        val minAllowedSince = if (installMs != null) {
                            maxOf(0L, installMs - LOOKBACK_MS)
                        } else {
                            0L
                        }
                        val effectiveSince = maxOf(requestedSince, minAllowedSince)

                        // Restrict any caller hints strictly to our hardcoded bank/wallet allowlist.
                        val callerHints = (call.argument<List<String>>("senders") ?: emptyList())
                            .map { it.lowercase().trim() }
                            .filter { it in ALLOWED_SENDERS }
                        val activeHints = if (callerHints.isNotEmpty()) callerHints else ALLOWED_SENDERS

                        Thread {
                            try {
                                val out = readSince(effectiveSince, activeHints)
                                activity.runOnUiThread { result.success(out) }
                            } catch (e: Exception) {
                                // Never include SMS content in error messages.
                                activity.runOnUiThread {
                                    result.error("READ_ERROR", "Failed to read SMS inbox", null)
                                }
                            }
                        }.start()
                    }
                    else -> result.notImplemented()
                }
            }
    }

    fun onPermissionResult(requestCode: Int, grantResults: IntArray) {
        if (requestCode != REQ) return
        val ok = grantResults.isNotEmpty() &&
            grantResults.all { it == PackageManager.PERMISSION_GRANTED }
        pending?.success(ok)
        pending = null
    }

    private fun granted() = ContextCompat.checkSelfPermission(
        activity, Manifest.permission.READ_SMS
    ) == PackageManager.PERMISSION_GRANTED

    private fun getFirstInstallTimeMs(): Long? = try {
        val info = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            activity.packageManager.getPackageInfo(
                activity.packageName,
                PackageManager.PackageInfoFlags.of(0)
            )
        } else {
            @Suppress("DEPRECATION")
            activity.packageManager.getPackageInfo(activity.packageName, 0)
        }
        info.firstInstallTime
    } catch (_: Exception) {
        null
    }

    private fun readSince(since: Long, hints: List<String>): List<Map<String, Any>> {
        val rows = mutableListOf<Map<String, Any>>()
        activity.contentResolver.query(
            Uri.parse("content://sms/inbox"),
            arrayOf("address", "body", "date"),
            "date >= ?",
            arrayOf(since.toString()),
            "date ASC"
        )?.use { c ->
            while (c.moveToNext()) {
                val addr = c.getString(0) ?: ""
                val normalizedAddr = addr.lowercase()
                if (hints.none { normalizedAddr.contains(it) }) continue

                val body = c.getString(1) ?: ""
                if (isOtpMessage(body)) continue

                rows.add(
                    mapOf(
                        "sender" to addr,
                        "body" to body,
                        "date" to c.getLong(2)
                    )
                )
            }
        }
        return rows
    }

    private companion object {
        const val REQ = 7421
        const val LOOKBACK_MS = 30L * 24L * 60L * 60L * 1000L

        val ALLOWED_SENDERS = listOf(
            "bkash",
            "rocket",
            "dbbl",
            "nexus",
            "16216",
            "meghna",
            "mgbl",
            "16735"
        )

        // Mirrors SmsParser.isOtpMessage in Dart. Fail-closed: any OTP, PIN,
        // CVV, verification code, or "do not share" security text (English or
        // Bangla) is dropped natively before crossing into Dart.
        val OTP_REGEX = Regex(
            pattern = "(" +
                "\\botp\\b|\\botp(?=\\d)|" +
                "one[\\s\\-]*time|" +
                "verification\\s*code|verify\\s*code|" +
                "security\\s*code|pass\\s*code|passcode|" +
                "login\\s*code|auth(?:entication)?\\s*code|" +
                "secret\\s*code|confirmation\\s*code|" +
                "\\b[mt]?pin\\b|\\bcvv\\b|\\bcvc\\b|" +
                "do\\s*not\\s*share|don'?t\\s*share|never\\s*share|" +
                "your\\s*code\\s*(?:is|:)|code\\s*(?:is|:)\\s*[0-9০-৯]{4,8}|" +
                "valid\\s*for\\s*[0-9০-৯]+\\s*(?:min|sec)|" +
                "expires?\\s*in\\s*[0-9০-৯]+\\s*(?:min|sec)|" +
                "ওটিপি|ভেরিফিকেশন\\s*কোড|গোপন\\s*কোড|নিরাপত্তা\\s*কোড|" +
                "পিন|শে[য়য]ার\\s*করবেন\\s*না|কাউকে\\s*(?:বলবেন|দেবেন)\\s*না" +
                ")",
            option = RegexOption.IGNORE_CASE
        )

        fun isOtpMessage(body: String): Boolean = OTP_REGEX.containsMatchIn(body)
    }
}
