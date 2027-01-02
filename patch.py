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
