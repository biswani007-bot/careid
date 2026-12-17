package com.careid.doctor

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.OpenableColumns
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "com.careid.doctor/navigation"
    private val permissionsChannelName = "com.careid.doctor/permissions"
    private val filePickerChannelName = "com.careid.doctor/file_picker"
    private val appInfoChannelName = "com.careid.doctor/app_info"
    private val cameraRequestCode = 1001
    private val filePickerRequestCode = 1002

    private var navigationChannel: MethodChannel? = null
    private var pendingCameraPermissionResult: MethodChannel.Result? = null
    private var pendingFilePickerResult: MethodChannel.Result? = null

    override fun getInitialRoute(): String? {
        val route = intent?.getStringExtra("route")
        if (!route.isNullOrEmpty()) {
            return route
        }
        return super.getInitialRoute()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        navigationChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)

        val route = intent?.getStringExtra("route")
        val args = intent?.getStringExtra("args")
        if (!route.isNullOrEmpty()) {
            navigationChannel?.invokeMethod("navigate", mapOf("route" to route, "args" to args))
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, appInfoChannelName)
            .setMethodCallHandler { call, result ->
                if (call.method == "getAppVersion") {
                    try {
                        val packageInfo = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                            packageManager.getPackageInfo(
                                packageName,
                                PackageManager.PackageInfoFlags.of(0)
                            )
                        } else {
                            @Suppress("DEPRECATION")
                            packageManager.getPackageInfo(packageName, 0)
                        }
                        val versionName = packageInfo.versionName ?: ""
                        val buildNumber = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                            packageInfo.longVersionCode.toString()
                        } else {
                            @Suppress("DEPRECATION")
                            packageInfo.versionCode.toString()
                        }
                        result.success(
                            mapOf(
                                "version" to versionName,
                                "buildNumber" to buildNumber
                            )
                        )
                    } catch (e: Exception) {
                        result.error("APP_INFO_ERROR", e.message, null)
                    }
                } else {
                    result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, permissionsChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "checkCameraPermission" -> {
                        val granted = ContextCompat.checkSelfPermission(
                            this,
                            Manifest.permission.CAMERA
                        ) == PackageManager.PERMISSION_GRANTED
                        if (granted) {
                            result.success("granted")
                        } else {
                            result.success("denied")
                        }
                    }
                    "requestCameraPermission" -> {
                        val granted = ContextCompat.checkSelfPermission(
                            this,
                            Manifest.permission.CAMERA
                        ) == PackageManager.PERMISSION_GRANTED
                        if (granted) {
                            result.success("granted")
                        } else {
                            pendingCameraPermissionResult = result
                            ActivityCompat.requestPermissions(
                                this,
                                arrayOf(Manifest.permission.CAMERA),
                                cameraRequestCode
                            )
                        }
                    }
                    "openAppSettings" -> {
                        val intent = Intent(
                            Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                            Uri.fromParts("package", packageName, null)
                        )
                        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(intent)
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, filePickerChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "pickCredentialDocument" -> {
                        if (pendingFilePickerResult != null) {
                            result.error("ALREADY_ACTIVE", "File picker is already open", null)
                            return@setMethodCallHandler
                        }
                        pendingFilePickerResult = result
                        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = "*/*"
                            putExtra(
                                Intent.EXTRA_MIME_TYPES,
                                arrayOf("application/pdf", "image/jpeg", "image/png")
                            )
                        }
                        startActivityForResult(intent, filePickerRequestCode)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == filePickerRequestCode) {
            val pending = pendingFilePickerResult
            pendingFilePickerResult = null
            if (pending == null) return

            if (resultCode != Activity.RESULT_OK || data?.data == null) {
                pending.success(null)
                return
            }

            val uri: Uri = data.data!!
            try {
                var displayName = "credential_document"
                var fileSize = 0L
                contentResolver.query(uri, null, null, null, null)?.use { cursor ->
                    val nameIdx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                    val sizeIdx = cursor.getColumnIndex(OpenableColumns.SIZE)
                    if (cursor.moveToFirst()) {
                        if (nameIdx >= 0) {
                            val n = cursor.getString(nameIdx)
                            if (!n.isNullOrBlank()) displayName = n
                        }
                        if (sizeIdx >= 0 && !cursor.isNull(sizeIdx)) {
                            fileSize = cursor.getLong(sizeIdx)
                        }
                    }
                }
                val mimeType = contentResolver.getType(uri) ?: "application/octet-stream"
                val bytes = contentResolver.openInputStream(uri)?.use { it.readBytes() }
                if (bytes == null || bytes.isEmpty()) {
                    pending.error("EMPTY_FILE", "Selected file could not be read or is empty", null)
                    return
                }
                if (bytes.size > 10 * 1024 * 1024) {
                    pending.error("FILE_TOO_LARGE", "Selected file exceeds 10MB limit", null)
                    return
                }
                pending.success(
                    mapOf(
                        "name" to displayName,
                        "mimeType" to mimeType,
                        "bytes" to bytes,
                        "size" to (if (fileSize > 0) fileSize else bytes.size.toLong())
                    )
                )
            } catch (e: Exception) {
                pending.error("READ_FAILED", e.message ?: "Failed to read selected file", null)
            }
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == cameraRequestCode) {
            val pending = pendingCameraPermissionResult
            pendingCameraPermissionResult = null
            if (pending != null) {
                val granted = grantResults.isNotEmpty() &&
                    grantResults[0] == PackageManager.PERMISSION_GRANTED
                if (granted) {
                    pending.success("granted")
                } else {
                    val showRationale = ActivityCompat.shouldShowRequestPermissionRationale(
                        this,
                        Manifest.permission.CAMERA
                    )
                    pending.success(if (showRationale) "denied" else "permanentlyDenied")
                }
            }
        }
    }
}
