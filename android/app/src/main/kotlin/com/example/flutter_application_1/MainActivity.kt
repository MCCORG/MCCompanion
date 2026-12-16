package net.netherdev.netherLink

import android.content.pm.PackageManager
import android.os.Build
import com.google.android.gms.common.ConnectionResult
import com.google.android.gms.common.GoogleApiAvailability
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "net.netherdev.netherLink/android_env",
        ).setMethodCallHandler { call, result ->
            if (call.method == "getEnvironment") {
                val hasGms = try {
                    val status = GoogleApiAvailability.getInstance()
                        .isGooglePlayServicesAvailable(this)
                    status == ConnectionResult.SUCCESS ||
                        status == ConnectionResult.SERVICE_UPDATING
                } catch (_: Throwable) {
                    false
                }
                result.success(
                    mapOf(
                        "hasGooglePlayServices" to hasGms,
                        "hasAppGallery" to isPackageInstalled("com.huawei.appmarket"),
                    ),
                )
            } else {
                result.notImplemented()
            }
        }
    }

    private fun isPackageInstalled(packageName: String): Boolean = try {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            packageManager.getPackageInfo(
                packageName,
                PackageManager.PackageInfoFlags.of(0),
            )
        } else {
            @Suppress("DEPRECATION")
            packageManager.getPackageInfo(packageName, 0)
        }
        true
    } catch (_: PackageManager.NameNotFoundException) {
        false
    }
}
