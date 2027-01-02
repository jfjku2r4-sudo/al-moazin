import re
m='android/app/src/main/AndroidManifest.xml'
s=open(m).read().replace('android:label="al_moazin"','android:label="المؤذن"')
perms=''.join(f'<uses-permission android:name="android.permission.{x}"/>' for x in 'INTERNET ACCESS_FINE_LOCATION ACCESS_COARSE_LOCATION POST_NOTIFICATIONS USE_EXACT_ALARM RECEIVE_BOOT_COMPLETED USE_FULL_SCREEN_INTENT WAKE_LOCK'.split())
s=s.replace('<application',perms+'<application',1)
n='com.dexterous.flutterlocalnotifications.'
s=s.replace('</application>',f'<receiver android:exported="false" android:name="{n}ScheduledNotificationReceiver"/><receiver android:exported="false" android:name="{n}ScheduledNotificationBootReceiver"><intent-filter><action android:name="android.intent.action.BOOT_COMPLETED"/><action android:name="android.intent.action.MY_PACKAGE_REPLACED"/></intent-filter></receiver></application>')
s=s.replace('<activity','<activity android:showWhenLocked="true" android:turnScreenOn="true"',1)
open(m,'w').write(s)
open('android/app/build.gradle.kts','a').write('''
android { compileOptions { isCoreLibraryDesugaringEnabled = true } }
dependencies { coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4") }
''')

# open the adhan screen over other apps and the lock screen
import glob
main=glob.glob('android/app/src/main/kotlin/**/MainActivity.kt', recursive=True)[0]
pkg=open(main).readline().strip()
open(main,'w').write(pkg+"""

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class AdhanReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        context.startActivity(Intent(context, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_REORDER_TO_FRONT))
    }
}

class MainActivity : FlutterActivity() {
    private fun pending(id: Int) = PendingIntent.getBroadcast(this, id, Intent(this, AdhanReceiver::class.java),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "adhan").setMethodCallHandler { call, result ->
            val manager = getSystemService(Context.ALARM_SERVICE) as AlarmManager
            when (call.method) {
                "clear" -> { for (id in 1..70) manager.cancel(pending(id)); result.success(null) }
                "at" -> {
                    val at = call.argument<Number>("time")!!.toLong()
                    manager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pending(call.argument<Int>("id")!!))
                    result.success(null)
                }
                "awake" -> {
                    val flag = android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
                    if (call.arguments == true) window.addFlags(flag) else window.clearFlags(flag)
                    result.success(null)
                }
                "allowed" -> result.success(Settings.canDrawOverlays(this))
                "ask" -> {
                    startActivity(Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, Uri.parse("package:" + packageName)))
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }
}
""")
s=open(m).read()
s=s.replace('<application','<uses-permission android:name="android.permission.SYSTEM_ALERT_WINDOW"/><application',1)
s=s.replace('</application>','<receiver android:name=".AdhanReceiver" android:exported="false"/></application>')
open(m,'w').write(s)
