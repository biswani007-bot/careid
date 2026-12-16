package com.example.care_id_doctor_app

import android.content.Intent
import android.provider.CalendarContract
import androidx.annotation.NonNull
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val CALENDAR_CHANNEL = "com.careid.patient/calendar"
    private val APP_INFO_CHANNEL = "com.careid.patient/app_info"

    override fun getInitialRoute(): String? {
        return intent.getStringExtra("route") ?: super.getInitialRoute()
    }

    override fun configureFlutterEngine(@NonNull flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, APP_INFO_CHANNEL).setMethodCallHandler { call, result ->
            if (call.method == "getVersionName") {
                try {
                    val info = packageManager.getPackageInfo(packageName, 0)
                    result.success(info.versionName ?: "")
                } catch (e: Exception) {
                    result.error("PACKAGE_INFO_ERROR", e.message, null)
                }
            } else {
                result.notImplemented()
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CALENDAR_CHANNEL).setMethodCallHandler { call, result ->
            if (call.method == "insertCalendarEvent") {
                val title = call.argument<String>("title")
                val description = call.argument<String>("description")
                val location = call.argument<String>("location")
                val startMillis = call.argument<Long>("startMillis")
                val endMillis = call.argument<Long>("endMillis")

                try {
                    val intent = Intent(Intent.ACTION_INSERT)
                        .setData(CalendarContract.Events.CONTENT_URI)
                        .putExtra(CalendarContract.Events.TITLE, title)
                        .putExtra(CalendarContract.Events.DESCRIPTION, description)
                        .putExtra(CalendarContract.Events.EVENT_LOCATION, location)

                    if (startMillis != null) {
                        intent.putExtra(CalendarContract.EXTRA_EVENT_BEGIN_TIME, startMillis)
                    }
                    if (endMillis != null) {
                        intent.putExtra(CalendarContract.EXTRA_EVENT_END_TIME, endMillis)
                    }

                    startActivity(intent)
                    result.success(true)
                } catch (e: Exception) {
                    result.error("CALENDAR_ERROR", e.message, null)
                }
            } else {
                result.notImplemented()
            }
        }
    }
}
