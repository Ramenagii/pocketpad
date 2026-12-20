package com.justinlorenzo.pocketpad

import android.annotation.SuppressLint
import android.app.Activity
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothHidDevice
import android.bluetooth.BluetoothHidDeviceAppQosSettings
import android.bluetooth.BluetoothHidDeviceAppSdpSettings
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothProfile
import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.Looper
import java.util.concurrent.Executors

/**
 * Manages BluetoothHidDevice registration, host connection, and HID report transmission.
 */
@SuppressLint("MissingPermission")
class BluetoothHidManager(
    private val context: Context,
    private val onEvent: (Map<String, Any?>) -> Unit
) {
    private val mainHandler = Handler(Looper.getMainLooper())
    private val executor = Executors.newSingleThreadExecutor()
    private val bluetoothManager =
        context.getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager
    private val bluetoothAdapter: BluetoothAdapter? = bluetoothManager?.adapter

    private var hidDevice: BluetoothHidDevice? = null
    private var connectedHost: BluetoothDevice? = null
    private var isRegistered = false

    private fun emit(event: Map<String, Any?>) {
        mainHandler.post { onEvent(event) }
    }

    private val hidCallback = object : BluetoothHidDevice.Callback() {
        override fun onAppStatusChanged(pluggedDevice: BluetoothDevice?, registered: Boolean) {
            isRegistered = registered
            emit(
                mapOf(
                    "type" to "appStatus",
                    "registered" to registered,
                    "deviceName" to pluggedDevice?.name,
                    "deviceAddress" to pluggedDevice?.address
                )
            )
            if (registered) {
                HidForegroundService.start(context, "Ready to connect via Bluetooth")
            } else {
                HidForegroundService.stop(context)
            }
        }

        override fun onGetReport(device: BluetoothDevice, type: Byte, id: Byte, bufferSize: Int) {
            val size = when (id.toInt()) {
                HidDescriptors.REPORT_ID_KEYBOARD -> 8
                HidDescriptors.REPORT_ID_MOUSE -> 4
                HidDescriptors.REPORT_ID_GAMEPAD -> 7
                else -> 0
            }
            if (size > 0) {
                hidDevice?.replyReport(device, type, id, ByteArray(size))
            } else {
                hidDevice?.reportError(device, BluetoothHidDevice.ERROR_RSP_INVALID_RPT_ID)
            }
        }

        override fun onSetProtocol(device: BluetoothDevice, protocol: Byte) {
            // Accept protocol changes cleanly so Windows never stalls.
        }

        override fun onConnectionStateChanged(device: BluetoothDevice, state: Int) {
            when (state) {
                BluetoothProfile.STATE_CONNECTED -> {
                    connectedHost = device
                    HidForegroundService.start(context, "Connected to ${device.name ?: device.address}")
                    emit(
                        mapOf(
                            "type" to "connectionState",
                            "state" to "connected",
                            "deviceName" to (device.name ?: device.address),
                            "deviceAddress" to device.address
                        )
                    )
                }
                BluetoothProfile.STATE_CONNECTING -> {
                    emit(
                        mapOf(
                            "type" to "connectionState",
                            "state" to "connecting",
                            "deviceName" to (device.name ?: device.address),
                            "deviceAddress" to device.address
                        )
                    )
                }
                BluetoothProfile.STATE_DISCONNECTED -> {
                    if (connectedHost?.address == device.address) {
                        connectedHost = null
                    }
                    HidForegroundService.start(context, "Ready to connect via Bluetooth")
                    emit(
                        mapOf(
                            "type" to "connectionState",
                            "state" to "disconnected",
                            "deviceName" to (device.name ?: device.address),
                            "deviceAddress" to device.address
                        )
                    )
                }
            }
        }
    }

    private val profileListener = object : BluetoothProfile.ServiceListener {
        override fun onServiceConnected(profile: Int, proxy: BluetoothProfile) {
            if (profile != BluetoothProfile.HID_DEVICE) return
            val deviceProxy = proxy as? BluetoothHidDevice ?: return
            hidDevice = deviceProxy

            val sdp = BluetoothHidDeviceAppSdpSettings(
                "PocketPad",
                "Bluetooth Keyboard, Mouse & Gamepad",
                "PocketPad",
                BluetoothHidDevice.SUBCLASS1_COMBO,
                HidDescriptors.COMPOSITE_DESCRIPTOR
            )
            // Pass null QoS so the Bluetooth stack uses full native HID bandwidth without throttling.
            val ok = deviceProxy.registerApp(sdp, null, null, executor, hidCallback)
            if (!ok) {
                emit(mapOf("type" to "error", "message" to "registerApp returned false"))
            }
        }

        override fun onServiceDisconnected(profile: Int) {
            if (profile == BluetoothProfile.HID_DEVICE) {
                hidDevice = null
                connectedHost = null
                isRegistered = false
                emit(mapOf("type" to "connectionState", "state" to "disconnected"))
            }
        }
    }

    fun register(): Boolean {
        val adapter = bluetoothAdapter ?: return false
        if (!adapter.isEnabled) return false
        if (hidDevice != null && isRegistered) return true
        return adapter.getProfileProxy(context, profileListener, BluetoothProfile.HID_DEVICE)
    }

    fun unregister() {
        try {
            hidDevice?.unregisterApp()
        } catch (_: Exception) {
        }
        try {
            hidDevice?.let { bluetoothAdapter?.closeProfileProxy(BluetoothProfile.HID_DEVICE, it) }
        } catch (_: Exception) {
        }
        hidDevice = null
        connectedHost = null
        isRegistered = false
        HidForegroundService.stop(context)
    }

    fun isBluetoothEnabled(): Boolean = bluetoothAdapter?.isEnabled == true

    fun getPairedDevices(): List<Map<String, String>> {
        val bonded = bluetoothAdapter?.bondedDevices ?: return emptyList()
        return bonded.map { d ->
            mapOf(
                "name" to (d.name ?: "Unknown"),
                "address" to d.address
            )
        }.sortedBy { it["name"] }
    }

    fun connect(address: String): Boolean {
        val device = bluetoothAdapter?.getRemoteDevice(address) ?: return false
        val proxy = hidDevice ?: return false
        return proxy.connect(device)
    }

    fun disconnect(): Boolean {
        val host = connectedHost ?: return false
        val proxy = hidDevice ?: return false
        return proxy.disconnect(host)
    }

    fun requestDiscoverable(activity: Activity, durationSeconds: Int = 120) {
        val intent = Intent(BluetoothAdapter.ACTION_REQUEST_DISCOVERABLE).apply {
            putExtra(BluetoothAdapter.EXTRA_DISCOVERABLE_DURATION, durationSeconds)
        }
        activity.startActivity(intent)
    }

    fun sendKeyboard(modifier: Int, keys: List<Int>): Boolean {
        val host = connectedHost ?: return false
        val proxy = hidDevice ?: return false
        val payload = ByteArray(8)
        payload[0] = (modifier and 0xFF).toByte()
        payload[1] = 0x00
        for (i in 0 until minOf(6, keys.size)) {
            payload[2 + i] = (keys[i] and 0xFF).toByte()
        }
        executor.execute {
            try {
                proxy.sendReport(host, HidDescriptors.REPORT_ID_KEYBOARD, payload)
            } catch (_: Exception) {
            }
        }
        return true
    }

    fun sendMouse(buttons: Int, dx: Int, dy: Int, wheel: Int): Boolean {
        val host = connectedHost ?: return false
        val proxy = hidDevice ?: return false
        val payload = byteArrayOf(
            (buttons and 0x07).toByte(),
            dx.coerceIn(-127, 127).toByte(),
            dy.coerceIn(-127, 127).toByte(),
            wheel.coerceIn(-127, 127).toByte()
        )
        executor.execute {
            try {
                proxy.sendReport(host, HidDescriptors.REPORT_ID_MOUSE, payload)
            } catch (_: Exception) {
            }
        }
        return true
    }

    fun sendGamepad(buttons: Int, hat: Int, lx: Int, ly: Int, rx: Int, ry: Int): Boolean {
        val host = connectedHost ?: return false
        val proxy = hidDevice ?: return false
        val payload = byteArrayOf(
            (buttons and 0xFF).toByte(),
            ((buttons shr 8) and 0xFF).toByte(),
            (hat and 0x0F).toByte(),
            lx.coerceIn(-127, 127).toByte(),
            ly.coerceIn(-127, 127).toByte(),
            rx.coerceIn(-127, 127).toByte(),
            ry.coerceIn(-127, 127).toByte()
        )
        executor.execute {
            try {
                proxy.sendReport(host, HidDescriptors.REPORT_ID_GAMEPAD, payload)
            } catch (_: Exception) {
            }
        }
        return true
    }
}
