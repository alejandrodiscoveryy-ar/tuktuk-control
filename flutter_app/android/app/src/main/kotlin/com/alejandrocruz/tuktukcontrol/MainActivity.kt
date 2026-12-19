package com.alejandrocruz.tuktukcontrol

import com.android.installreferrer.api.InstallReferrerClient
import com.android.installreferrer.api.InstallReferrerStateListener
import com.google.android.play.core.appupdate.AppUpdateManagerFactory
import com.google.android.play.core.install.model.UpdateAvailability
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.atomic.AtomicBoolean
import android.os.Handler
import android.os.Looper

class MainActivity : FlutterActivity() {
    companion object {
        private const val REFERRAL_CHANNEL = "com.alejandrocruz.tuktukcontrol/referrals"
        private const val GET_INSTALL_REFERRER = "getInstallReferrer"
        private const val UPDATE_CHANNEL = "com.alejandrocruz.tuktukcontrol/version"
    }

    override fun onStart() {
        super.onStart()
        DriverFloatingShortcut.hostVisibilityChanged(true)
    }

    override fun onStop() {
        DriverFloatingShortcut.hostVisibilityChanged(false)
        super.onStop()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        DriverAlertDiagnostics.register(this, flutterEngine)
        DriverFloatingShortcut.register(this, flutterEngine)
        // Do not instantiate Mapbox's native renderer on unsupported GPUs.
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.alejandrocruz.tuktukcontrol/map_capability",
        ).setMethodCallHandler { call, result ->
            if (call.method == "supportsNativeMap") {
                val supported = try {
                    val manager = getSystemService(ACTIVITY_SERVICE) as android.app.ActivityManager
                    manager.deviceConfigurationInfo.reqGlEsVersion >= 0x00030000
                } catch (_: Exception) {
                    false
                }
                result.success(supported)
            } else {
                result.notImplemented()
            }
        }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            UPDATE_CHANNEL,
        ).setMethodCallHandler { call, result ->
            if (call.method == "getInstalledVersion") {
                try {
                    val pkg = if (android.os.Build.VERSION.SDK_INT >= 33) {
                        packageManager.getPackageInfo(
                            packageName,
                            android.content.pm.PackageManager.PackageInfoFlags.of(0)
                        )
                    } else {
                        packageManager.getPackageInfo(packageName, 0)
                    }
                    val number = if (android.os.Build.VERSION.SDK_INT >= 28) {
                        pkg.longVersionCode
                    } else {
                        pkg.versionCode.toLong()
                    }
                    result.success(mapOf("name" to (pkg.versionName ?: ""), "build" to number))
                } catch (error: Exception) {
                    result.error("VERSION_UNAVAILABLE", error.message, null)
                }
            } else if (call.method == "getPlayUpdateAvailability") {
                try {
                    AppUpdateManagerFactory.create(this).appUpdateInfo
                        .addOnSuccessListener { info ->
                            result.success(when (info.updateAvailability()) {
                                UpdateAvailability.UPDATE_AVAILABLE -> "available"
                                UpdateAvailability.UPDATE_NOT_AVAILABLE -> "current"
                                else -> "unavailable"
                            })
                        }
                        .addOnFailureListener { result.success("unavailable") }
                        .addOnCanceledListener { result.success("unavailable") }
                } catch (_: Exception) {
                    result.success("unavailable")
                }
            } else {
                result.notImplemented()
            }
        }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            REFERRAL_CHANNEL,
        ).setMethodCallHandler { call, result ->
            if (call.method == GET_INSTALL_REFERRER) {
                readInstallReferrer(result)
            } else {
                result.notImplemented()
            }
        }
    }

    override fun onNewIntent(intent: android.content.Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        DriverFloatingShortcut.handleIntent(intent)
    }
    private fun readInstallReferrer(result: MethodChannel.Result) {
        val client = try {
            InstallReferrerClient.newBuilder(this).build()
        } catch (_: Exception) {
            result.success(mapOf("status" to "platform_error"))
            return
        }
        val completed = AtomicBoolean(false)
        val handler = Handler(Looper.getMainLooper())
        var timeout: Runnable? = null

        fun complete(status: String, installReferrer: String? = null) {
            if (!completed.compareAndSet(false, true)) return
            timeout?.let { handler.removeCallbacks(it) }
            try {
                val payload = mutableMapOf<String, Any?>("status" to status)
                if (installReferrer != null) {
                    payload["installReferrer"] = installReferrer
                }
                result.success(payload)
            } finally {
                try {
                    client.endConnection()
                } catch (_: Exception) {
                    // Google Play may already have disconnected the service.
                }
            }
        }

        val timeoutTask = Runnable { complete("service_unavailable") }
        timeout = timeoutTask
        handler.postDelayed(timeoutTask, 10_000)

        try {
            client.startConnection(object : InstallReferrerStateListener {
                override fun onInstallReferrerSetupFinished(responseCode: Int) {
                    when (responseCode) {
                        InstallReferrerClient.InstallReferrerResponse.OK -> {
                            try {
                                complete("ok", client.installReferrer.installReferrer)
                            } catch (_: Exception) {
                                complete("platform_error")
                            }
                        }
                        InstallReferrerClient.InstallReferrerResponse.FEATURE_NOT_SUPPORTED ->
                            complete("feature_not_supported")
                        InstallReferrerClient.InstallReferrerResponse.SERVICE_UNAVAILABLE ->
                            complete("service_unavailable")
                        InstallReferrerClient.InstallReferrerResponse.SERVICE_DISCONNECTED ->
                            complete("service_disconnected")
                        else -> complete("platform_error")
                    }
                }

                override fun onInstallReferrerServiceDisconnected() {
                    complete("service_disconnected")
                }
            })
        } catch (_: Exception) {
            complete("platform_error")
        }
    }
}
