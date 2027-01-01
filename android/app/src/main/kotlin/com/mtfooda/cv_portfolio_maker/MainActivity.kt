package com.mtfooda.cv_portfolio_maker

import android.app.usage.StorageStatsManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.ApplicationInfo
import android.os.Build
import android.os.Process
import android.os.storage.StorageManager
import android.util.Log
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterFragmentActivity() {
    private var deviceEvents: MethodChannel? = null
    private val screenReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            if (intent.action == Intent.ACTION_SCREEN_OFF) {
                deviceEvents?.invokeMethod("screenOff", null)
            }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        deviceEvents = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "cv/device")
        // SCREEN_OFF is a system-only broadcast. Remain registered while a picker is open.
        registerReceiver(screenReceiver, IntentFilter(Intent.ACTION_SCREEN_OFF))
        if (applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE == 0) {
            val app = applicationContext
            Thread { retireDebugArtifacts(app) }.start()
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        unregisterReceiver(screenReceiver)
        deviceEvents = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}

// Flutter's debug runner can leave a second copy of the Dart kernel and
// isolate snapshot on upgrade. AOT releases load neither from this directory.
private fun retireDebugArtifacts(app: Context) {
    val assets = File(app.getDir("flutter", Context.MODE_PRIVATE), "flutter_assets")
    val retired = listOf("kernel_blob.bin", "isolate_snapshot_data").sumOf { name ->
        val file = File(assets, name)
        val bytes = file.length()
        if (file.isFile && file.delete()) bytes else 0L
    }
    if (retired == 0L || Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
    // One migration measurement. The OS includes cacheBytes in dataBytes.
    runCatching {
        val volume = app.getSystemService(StorageManager::class.java).getUuidForPath(app.dataDir)
        val stats = app.getSystemService(StorageStatsManager::class.java)
            .queryStatsForPackage(volume, app.packageName, Process.myUserHandle())
        Log.i("CvStorage", "retired=$retired app=${stats.appBytes} data=${stats.dataBytes} cache=${stats.cacheBytes}")
    }
}
