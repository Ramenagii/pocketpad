package com.justinlorenzo.pocketpad

import android.Manifest
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val HID_CHANNEL = "com.justinlorenzo.pocketpad/hid"
        private const val HID_EVENTS_CHANNEL = "com.justinlorenzo.pocketpad/hid_events"
        private const val VOICE_CHANNEL = "com.justinlorenzo.pocketpad/voice"
        private const val VOICE_EVENTS_CHANNEL = "com.justinlorenzo.pocketpad/voice_events"

        private const val REQ_HID_PERMS = 2001
        private const val REQ_MIC_PERM = 2002
    }

    private var hidEventSink: EventChannel.EventSink? = null
    private var voiceEventSink: EventChannel.EventSink? = null

    private lateinit var hidManager: BluetoothHidManager
    private lateinit var voiceManager: VoiceDictationManager

    private var pendingPermResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        hidManager = BluetoothHidManager(applicationContext) { event ->
            hidEventSink?.success(event)
        }
        voiceManager = VoiceDictationManager(applicationContext) { event ->
            voiceEventSink?.success(event)
        }

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, HID_EVENTS_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    hidEventSink = events
                }

                override fun onCancel(arguments: Any?) {
                    hidEventSink = null
                }
            })

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, VOICE_EVENTS_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    voiceEventSink = events
                }

                override fun onCancel(arguments: Any?) {
                    voiceEventSink = null
                }
            })

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, HID_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "requestPermissions" -> requestHidPermissions(result)
                    "isBluetoothEnabled" -> result.success(hidManager.isBluetoothEnabled())
                    "register" -> result.success(hidManager.register())
                    "unregister" -> {
                        hidManager.unregister()
                        result.success(true)
                    }
                    "getPairedDevices" -> result.success(hidManager.getPairedDevices())
                    "connect" -> {
                        val address = call.argument<String>("address") ?: ""
                        result.success(hidManager.connect(address))
                    }
                    "disconnect" -> result.success(hidManager.disconnect())
                    "requestDiscoverable" -> {
                        val duration = call.argument<Int>("duration") ?: 120
                        hidManager.requestDiscoverable(this, duration)
                        result.success(true)
                    }
                    "sendKeyboard" -> {
                        val modifier = call.argument<Int>("modifier") ?: 0
                        val keys = call.argument<List<Int>>("keys") ?: emptyList()
                        result.success(hidManager.sendKeyboard(modifier, keys))
                    }
                    "sendMouse" -> {
                        val buttons = call.argument<Int>("buttons") ?: 0
                        val dx = call.argument<Int>("dx") ?: 0
                        val dy = call.argument<Int>("dy") ?: 0
                        val wheel = call.argument<Int>("wheel") ?: 0
                        result.success(hidManager.sendMouse(buttons, dx, dy, wheel))
                    }
                    "sendGamepad" -> {
                        val buttons = call.argument<Int>("buttons") ?: 0
                        val hat = call.argument<Int>("hat") ?: 8
                        val lx = call.argument<Int>("lx") ?: 0
                        val ly = call.argument<Int>("ly") ?: 0
                        val rx = call.argument<Int>("rx") ?: 0
                        val ry = call.argument<Int>("ry") ?: 0
                        result.success(hidManager.sendGamepad(buttons, hat, lx, ly, rx, ry))
                    }
                    "loadLocalState" -> {
                        val prefs = applicationContext.getSharedPreferences("pocketpad_prefs", MODE_PRIVATE)
                        val saved = prefs.getString("state_json", null)
                        if (saved != null) {
                            result.success(saved)
                        } else {
                            val f = java.io.File(applicationContext.filesDir, "pocketpad_state.json")
                            result.success(if (f.exists()) f.readText() else null)
                        }
                    }
                    "saveLocalState" -> {
                        val json = call.argument<String>("json") ?: "{}"
                        val prefs = applicationContext.getSharedPreferences("pocketpad_prefs", MODE_PRIVATE)
                        prefs.edit().putString("state_json", json).commit()
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, VOICE_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "requestMicPermission" -> requestMicPermission(result)
                    "isAvailable" -> result.success(voiceManager.isAvailable())
                    "start" -> {
                        val continuous = call.argument<Boolean>("continuous") ?: true
                        val noiseCancellation = call.argument<Boolean>("noiseCancellation") ?: true
                        result.success(voiceManager.start(continuous, noiseCancellation))
                    }
                    "stop" -> {
                        voiceManager.stop()
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun missingPermissions(perms: List<String>): Array<String> {
        return perms.filter {
            ContextCompat.checkSelfPermission(this, it) != PackageManager.PERMISSION_GRANTED
        }.toTypedArray()
    }

    private fun requestHidPermissions(result: MethodChannel.Result) {
        val perms = mutableListOf<String>()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            perms += Manifest.permission.BLUETOOTH_CONNECT
            perms += Manifest.permission.BLUETOOTH_ADVERTISE
            perms += Manifest.permission.BLUETOOTH_SCAN
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            perms += Manifest.permission.POST_NOTIFICATIONS
        }
        val missing = missingPermissions(perms)
        if (missing.isEmpty()) {
            result.success(true)
        } else {
            pendingPermResult = result
            ActivityCompat.requestPermissions(this, missing, REQ_HID_PERMS)
        }
    }

    private fun requestMicPermission(result: MethodChannel.Result) {
        val missing = missingPermissions(listOf(Manifest.permission.RECORD_AUDIO))
        if (missing.isEmpty()) {
            result.success(true)
        } else {
            pendingPermResult = result
            ActivityCompat.requestPermissions(this, missing, REQ_MIC_PERM)
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQ_HID_PERMS || requestCode == REQ_MIC_PERM) {
            val allGranted = grantResults.isNotEmpty() &&
                grantResults.all { it == PackageManager.PERMISSION_GRANTED }
            pendingPermResult?.success(allGranted)
            pendingPermResult = null
        }
    }

    override fun onDestroy() {
        voiceManager.destroy()
        hidManager.unregister()
        super.onDestroy()
    }
}
