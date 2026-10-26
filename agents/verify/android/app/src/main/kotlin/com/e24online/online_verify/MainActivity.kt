package com.e24online.online_verify

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import android.app.KeyguardManager
import android.content.Context

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.e24online.verify/posture")
            .setMethodCallHandler { call, result ->
                if (call.method != "collect") { result.notImplemented(); return@setMethodCallHandler }
                val values = mutableMapOf("FIREWALL" to "UNKNOWN", "DISK_ENCRYPTION" to "UNKNOWN",
                    "ANTIVIRUS" to "UNKNOWN", "SECURITY_PATCH" to "UNKNOWN", "SCREEN_LOCK" to "UNKNOWN",
                    "OS_RELEASE_METADATA" to "UNKNOWN")
                try {
                    val keyguard = getSystemService(Context.KEYGUARD_SERVICE) as? KeyguardManager
                    if (keyguard != null) values["SCREEN_LOCK"] = if (keyguard.isDeviceSecure) "PASS" else "FAIL"
                } catch (_: SecurityException) { /* Unknown evidence is retained. */ }
                result.success(values)
            }
    }
}
