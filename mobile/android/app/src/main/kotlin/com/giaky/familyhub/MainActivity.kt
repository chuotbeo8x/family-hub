package com.giaky.familyhub

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.BatteryManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Native device helpers:
 * - `call`: opens the system dialer with the number filled in (no CALL_PHONE permission).
 * - `openAppSettings`: opens Android app details settings so the user can re-enable
 *   a previously blocked permission (notifications, location).
 * - `keepScreenOn`: keeps the screen on while reading a prayer (DEC-015).
 * - `batteryLevel`: included in the SOS alert/message so family knows if the phone
 *   is about to die.
 */
class MainActivity : FlutterFragmentActivity() {
    private val channelName = "familyhub/sos"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "call" -> {
                        val number = call.argument<String>("number") ?: ""
                        result.success(openDialer(number))
                    }
                    "openAppSettings" -> {
                        try {
                            startActivity(
                                Intent(
                                    android.provider.Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                    Uri.fromParts("package", packageName, null),
                                ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            )
                            result.success(true)
                        } catch (e: Exception) {
                            result.success(false)
                        }
                    }
                    // Keep the screen on while reading a prayer (DEC-015).
                    "keepScreenOn" -> {
                        val on = call.argument<Boolean>("on") ?: false
                        if (on) {
                            window.addFlags(android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        } else {
                            window.clearFlags(android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        }
                        result.success(true)
                    }
                    "batteryLevel" -> {
                        val bm = getSystemService(Context.BATTERY_SERVICE) as BatteryManager
                        result.success(bm.getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY))
                    }
                    else -> result.notImplemented()
                }
            }
    }

    /** Returns "dialer" or "failed". */
    private fun openDialer(number: String): String {
        val cleaned = number.filter { it.isDigit() || it == '+' }
        if (cleaned.isEmpty()) return "failed"
        val uri = Uri.parse("tel:$cleaned")
        return try {
            startActivity(Intent(Intent.ACTION_DIAL, uri).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            "dialer"
        } catch (e: Exception) {
            "failed"
        }
    }
}
