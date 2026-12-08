package com.giaky.familyhub

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.BatteryManager
import android.os.Bundle
import android.telecom.TelecomManager
import android.content.Context
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * SOS support (DEC-029):
 * - `call`: places the call directly when CALL_PHONE is granted (one tap in
 *   an emergency), otherwise opens the dialer with the number filled in.
 * - `requestCallPermission`: asked while family sets up the senior's phone,
 *   never during an emergency.
 * - `batteryLevel`: included in the SOS message so family knows if the phone
 *   is about to die.
 */
class MainActivity : FlutterFragmentActivity() {
    private val channelName = "familyhub/sos"
    private val callPermissionRequest = 7301
    private var pendingPermissionResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "call" -> {
                        val number = call.argument<String>("number") ?: ""
                        result.success(placeCall(number))
                    }
                    "hasCallPermission" -> result.success(hasCallPermission())
                    // Trả "granted", "denied" hoặc "blocked" (đã chọn không hỏi
                    // lại: chỉ bật được trong Cài đặt Android).
                    "requestCallPermission" -> {
                        if (hasCallPermission()) {
                            result.success("granted")
                        } else {
                            pendingPermissionResult = result
                            ActivityCompat.requestPermissions(
                                this,
                                arrayOf(Manifest.permission.CALL_PHONE),
                                callPermissionRequest,
                            )
                        }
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

    private fun hasCallPermission(): Boolean =
        ContextCompat.checkSelfPermission(this, Manifest.permission.CALL_PHONE) ==
            PackageManager.PERMISSION_GRANTED

    /** Returns "called", "dialer" or "failed". */
    private fun placeCall(number: String): String {
        val cleaned = number.filter { it.isDigit() || it == '+' }
        if (cleaned.isEmpty()) return "failed"
        val uri = Uri.parse("tel:$cleaned")
        return try {
            if (hasCallPermission()) {
                // Gọi qua bộ phận gọi điện của hệ thống (SIM). Không dùng
                // Intent.ACTION_CALL vì Zalo, Messenger... cũng nhận intent đó
                // nên Android hiện bảng hỏi "gọi bằng app nào".
                val telecom = getSystemService(Context.TELECOM_SERVICE) as TelecomManager
                telecom.placeCall(uri, Bundle())
                "called"
            } else {
                startActivity(Intent(Intent.ACTION_DIAL, uri).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                "dialer"
            }
        } catch (e: Exception) {
            "failed"
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == callPermissionRequest) {
            val granted = grantResults.isNotEmpty() &&
                grantResults[0] == PackageManager.PERMISSION_GRANTED
            val blocked = !granted && !ActivityCompat.shouldShowRequestPermissionRationale(
                this, Manifest.permission.CALL_PHONE,
            )
            pendingPermissionResult?.success(
                when {
                    granted -> "granted"
                    blocked -> "blocked"
                    else -> "denied"
                }
            )
            pendingPermissionResult = null
        }
    }
}
