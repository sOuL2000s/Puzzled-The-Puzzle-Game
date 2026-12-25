package com.puzzled.puzzled

import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageInstaller
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * Installs updates that the app has downloaded, using Android's own installer.
 *
 * `flutter create` writes a plain MainActivity; the pipeline puts this one in its place.
 * The Dart side is lib/platform/app_installer_io.dart.
 */
class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val installer = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "puzzled/installer")
        channel = installer
        installer.setMethodCallHandler { call, result ->
            when (call.method) {
                "canInstall" -> result.success(canInstall())
                "openSettings" -> try {
                    openInstallSettings()
                    result.success(null)
                } catch (e: Exception) {
                    result.error("settings", e.message, null)
                }
                "install" -> {
                    val path = call.argument<String>("path")
                    if (path == null) {
                        result.error("install", "No file was given.", null)
                    } else {
                        install(File(path), result)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    /** Android 8 and later ask the player to allow installs from each app separately. */
    private fun canInstall(): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.O || packageManager.canRequestPackageInstalls()

    private fun openInstallSettings() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:$packageName")))
        }
    }

    /** Hands the APK to Android. Copying it takes a moment, so it runs off the main thread. */
    private fun install(apk: File, result: MethodChannel.Result) {
        Thread {
            var sessionId = -1
            val installer = packageManager.packageInstaller
            try {
                val params = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL)
                params.setAppPackageName(packageName)
                sessionId = installer.createSession(params)
                installer.openSession(sessionId).use { session ->
                    session.openWrite("puzzled.apk", 0, apk.length()).use { out ->
                        apk.inputStream().use { it.copyTo(out) }
                        session.fsync(out)
                    }
                    // Android fills in the result, so this has to be changeable.
                    var flags = PendingIntent.FLAG_UPDATE_CURRENT
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) flags = flags or PendingIntent.FLAG_MUTABLE
                    val reply = Intent(ACTION_INSTALL_STATUS).setPackage(packageName)
                    session.commit(PendingIntent.getBroadcast(this, sessionId, reply, flags).intentSender)
                }
                runOnUiThread { result.success(null) }
            } catch (e: Exception) {
                if (sessionId != -1) {
                    try {
                        installer.abandonSession(sessionId)
                    } catch (_: Exception) {
                        // Already closed.
                    }
                }
                runOnUiThread { result.error("install", e.message, null) }
            }
        }.start()
    }

    /** Android reports on the install here: first to ask for the player's go-ahead, then with the outcome. */
    private val installStatus = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            when (intent.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE)) {
                PackageInstaller.STATUS_PENDING_USER_ACTION -> {
                    // Android's "Do you want to update this app?" screen.
                    @Suppress("DEPRECATION")
                    val confirm = intent.getParcelableExtra<Intent>(Intent.EXTRA_INTENT)
                    try {
                        startActivity(confirm!!)
                    } catch (e: Exception) {
                        channel?.invokeMethod("failed", e.message)
                    }
                }
                PackageInstaller.STATUS_SUCCESS -> Unit // the new version replaces this one
                PackageInstaller.STATUS_FAILURE_ABORTED -> channel?.invokeMethod("cancelled", null)
                else -> channel?.invokeMethod(
                    "failed",
                    intent.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE),
                )
            }
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val filter = IntentFilter(ACTION_INSTALL_STATUS)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            registerReceiver(installStatus, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            @Suppress("UnspecifiedRegisterReceiverFlag")
            registerReceiver(installStatus, filter)
        }
    }

    override fun onDestroy() {
        unregisterReceiver(installStatus)
        super.onDestroy()
    }

    private companion object {
        const val ACTION_INSTALL_STATUS = "com.puzzled.puzzled.INSTALL_STATUS"
    }
}
