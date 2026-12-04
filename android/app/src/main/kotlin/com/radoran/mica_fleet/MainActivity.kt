package com.radoran.mica_fleet

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.widget.Toast
import androidx.core.content.FileProvider
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.android.FlutterActivity
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    private val updateChannel = "net.radoran.mica/app_update"
    private val trackingChannel = "net.radoran.mica/trip_tracking"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, updateChannel)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getVersion" -> {
                        val info = packageManager.getPackageInfo(packageName, 0)
                        val build = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                            info.longVersionCode
                        } else {
                            @Suppress("DEPRECATION") info.versionCode.toLong()
                        }
                        result.success(mapOf("version" to info.versionName, "build" to build))
                    }
                    "installApk" -> {
                        val path = call.argument<String>("path")
                        if (path.isNullOrBlank()) {
                            result.error("invalid_path", "Chemin APK absent", null)
                            return@setMethodCallHandler
                        }
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
                            !packageManager.canRequestPackageInstalls()
                        ) {
                            startActivity(
                                Intent(
                                    Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                                    Uri.parse("package:$packageName")
                                )
                            )
                            result.success("permission_required")
                            return@setMethodCallHandler
                        }
                        val apk = File(path)
                        val uri = FileProvider.getUriForFile(
                            this,
                            "$packageName.fileprovider",
                            apk
                        )
                        val intent = Intent(Intent.ACTION_INSTALL_PACKAGE).apply {
                            data = uri
                            flags = Intent.FLAG_GRANT_READ_URI_PERMISSION
                            putExtra(Intent.EXTRA_RETURN_RESULT, false)
                        }
                        startActivity(intent)
                        result.success("installer_opened")
                    }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, trackingChannel)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "start" -> {
                        val id = call.argument<String>("chargementId")
                        if (id.isNullOrBlank()) {
                            result.error("invalid_session", "Session de trajet absente", null)
                        } else {
                            TripTrackingService.start(this, id)
                            requestBackgroundLocation()
                            result.success(null)
                        }
                    }
                    "stop" -> {
                        TripTrackingService.stop(this)
                        result.success(null)
                    }
                    "isRunning" -> result.success(TripTrackingService.hasActiveSession(this))
                    else -> result.notImplemented()
                }
            }
    }

    // Sans « Toujours autoriser », un service relancé par Android (app fermée,
    // redémarrage du téléphone) affiche sa notification mais ne reçoit aucune
    // position.
    private fun requestBackgroundLocation() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return
        val permission = Manifest.permission.ACCESS_BACKGROUND_LOCATION
        if (checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED) return
        Toast.makeText(
            this,
            "Choisissez « Toujours autoriser » pour suivre le trajet application fermée",
            Toast.LENGTH_LONG,
        ).show()
        requestPermissions(arrayOf(permission), 7542)
    }
}
