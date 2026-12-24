package com.ramenagii.pocketpad

import android.annotation.SuppressLint
import android.app.Activity
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothHidDevice
import android.bluetooth.BluetoothHidDeviceAppSdpSettings
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothProfile
import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.Looper
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Low-latency BluetoothHidDevice manager with lock-free latest-state coalescing
 * and pre-allocated report buffers so Bluetooth never builds a stale queue.
 */
@SuppressLint("MissingPermission")
class BluetoothHidManager(
    private val context: Context,
    private val onEvent: (Map<String, Any?>) -> Unit
) {
    private val mainHandler = Handler(Looper.getMainLooper())
    private val executor = Executors.newSingleThreadExecutor { r ->
        Thread(r, "PocketPad-HID").apply { priority = Thread.MAX_PRIORITY }
    }
    private val bluetoothManager =
        context.getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager
    private val bluetoothAdapter: BluetoothAdapter? = bluetoothManager?.adapter

    @Volatile private var hidDevice: BluetoothHidDevice? = null
    @Volatile private var connectedHost: BluetoothDevice? = null
    @Volatile private var isRegistered = false
    @Volatile private var lastHostAddress: String? = null
    @Volatile private var pendingConnectAddress: String? = null
    @Volatile private var userDisconnected = false
    @Volatile private var lastReportTimeMs: Long = 0L
    private var reconnectAttempt = 0

    // Keep-alive heartbeat prevents Windows/Android L2CAP idle sniff disconnects (~60s).
    private val keepAliveRunnable = object : Runnable {
        override fun run() {
            val host = connectedHost
            val proxy = hidDevice
            if (host != null && proxy != null) {
                val now = System.currentTimeMillis()
                if (now - lastReportTimeMs >= 14_000L) {
                    executor.execute {
                        try {
                            mousePayload[0] = (latestMouseButtons and 0x07).toByte()
                            mousePayload[1] = 0
                            mousePayload[2] = 0
                            mousePayload[3] = 0
                            proxy.sendReport(host, HidDescriptors.REPORT_ID_MOUSE, mousePayload)
                            lastReportTimeMs = System.currentTimeMillis()
                        } catch (_: Exception) {
                        }
                    }
                }
                mainHandler.postDelayed(this, 15_000L)
            }
        }
    }

    private fun startKeepAlive() {
        mainHandler.removeCallbacks(keepAliveRunnable)
        lastReportTimeMs = System.currentTimeMillis()
        mainHandler.postDelayed(keepAliveRunnable, 15_000L)
    }

    private fun stopKeepAlive() {
        mainHandler.removeCallbacks(keepAliveRunnable)
    }

    private val autoReconnectRunnable = Runnable {
        if (userDisconnected || connectedHost != null) return@Runnable
        val addr = lastHostAddress ?: return@Runnable
        if (hidDevice == null || !isRegistered) {
            pendingConnectAddress = addr
            register()
        } else {
            connect(addr)
        }
    }

    private fun scheduleAutoReconnect() {
        if (userDisconnected || lastHostAddress == null || reconnectAttempt >= 4) return
        val delayMs = when (reconnectAttempt) {
            0 -> 1200L
            1 -> 2500L
            2 -> 5000L
            else -> 8000L
        }
        reconnectAttempt++
        mainHandler.removeCallbacks(autoReconnectRunnable)
        mainHandler.postDelayed(autoReconnectRunnable, delayMs)
    }

    // Pre-allocated report buffers (only accessed on executor thread)
    private val kbPayload = ByteArray(8)
    private val mousePayload = ByteArray(4)
    private val gamepadPayload = ByteArray(7)

    // Mouse coalescing state
    private val mouseLock = Any()
    private var pendingDx = 0
    private var pendingDy = 0
    private var pendingWheel = 0
    private var latestMouseButtons = 0
    private var mouseButtonsDirty = false
    private val mouseFlushScheduled = AtomicBoolean(false)

    // Gamepad coalescing state
    private val gamepadLock = Any()
    private var gpButtons = 0
    private var gpHat = 8
    private var gpLx = 0
    private var gpLy = 0
    private var gpRx = 0
    private var gpRy = 0
    private val gamepadFlushScheduled = AtomicBoolean(false)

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
                if (pluggedDevice != null &&
                    hidDevice?.getConnectionState(pluggedDevice) == BluetoothProfile.STATE_CONNECTED
                ) {
                    connectedHost = pluggedDevice
                    lastHostAddress = pluggedDevice.address
                    reconnectAttempt = 0
                    startKeepAlive()
                    emit(
                        mapOf(
                            "type" to "connectionState",
                            "state" to "connected",
                            "deviceName" to (pluggedDevice.name ?: pluggedDevice.address),
                            "deviceAddress" to pluggedDevice.address
                        )
                    )
                } else {
                    val pending = pendingConnectAddress
                    if (pending != null) {
                        pendingConnectAddress = null
                        connect(pending)
                    }
                }
            } else {
                stopKeepAlive()
                HidForegroundService.stop(context)
            }
        }

        override fun onGetReport(device: BluetoothDevice, type: Byte, id: Byte, bufferSize: Int) {
            val reply = when (id.toInt()) {
                HidDescriptors.REPORT_ID_KEYBOARD -> ByteArray(8)
                HidDescriptors.REPORT_ID_MOUSE -> ByteArray(4)
                HidDescriptors.REPORT_ID_GAMEPAD -> byteArrayOf(
                    0x00, 0x00, 0x08, // buttons=0, hat=neutral (8)
                    0x80.toByte(), 0x80.toByte(), 0x80.toByte(), 0x80.toByte() // sticks centered (128)
                )
                else -> null
            }
            if (reply != null) {
                hidDevice?.replyReport(device, type, id, reply)
            } else {
                hidDevice?.reportError(device, BluetoothHidDevice.ERROR_RSP_INVALID_RPT_ID)
            }
        }

        override fun onSetReport(device: BluetoothDevice, type: Byte, id: Byte, data: ByteArray?) {
            // Acknowledge host output/feature reports (e.g. Caps/Num Lock LEDs) cleanly.
            hidDevice?.reportError(device, BluetoothHidDevice.ERROR_RSP_SUCCESS)
        }

        override fun onSetProtocol(device: BluetoothDevice, protocol: Byte) {
            hidDevice?.reportError(device, BluetoothHidDevice.ERROR_RSP_SUCCESS)
        }

        override fun onVirtualCableUnplug(device: BluetoothDevice) {
            if (connectedHost?.address == device.address) {
                connectedHost = null
            }
            emit(
                mapOf(
                    "type" to "connectionState",
                    "state" to "disconnected",
                    "deviceName" to (device.name ?: device.address),
                    "deviceAddress" to device.address
                )
            )
        }

        override fun onConnectionStateChanged(device: BluetoothDevice, state: Int) {
            when (state) {
                BluetoothProfile.STATE_CONNECTED -> {
                    connectedHost = device
                    lastHostAddress = device.address
                    userDisconnected = false
                    reconnectAttempt = 0
                    mainHandler.removeCallbacks(autoReconnectRunnable)
                    startKeepAlive()
                    // Send an initial neutral centered gamepad report (128,128,128,128) so
                    // Windows/DirectInput/browsers never start with axes stuck at 0 (-1.00787).
                    sendGamepad(0, 8, 0, 0, 0, 0)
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
                    stopKeepAlive()
                    HidForegroundService.start(context, "Ready to connect via Bluetooth")
                    emit(
                        mapOf(
                            "type" to "connectionState",
                            "state" to "disconnected",
                            "deviceName" to (device.name ?: device.address),
                            "deviceAddress" to device.address
                        )
                    )
                    if (!userDisconnected) {
                        scheduleAutoReconnect()
                    }
                }
            }
        }
    }

    private fun buildSdpSettings(): BluetoothHidDeviceAppSdpSettings =
        BluetoothHidDeviceAppSdpSettings(
            "PocketPad",
            "Bluetooth Keyboard, Mouse & Gamepad",
            "PocketPad",
            BluetoothHidDevice.SUBCLASS1_COMBO,
            HidDescriptors.COMPOSITE_DESCRIPTOR
        )

    private fun registerHidApp(deviceProxy: BluetoothHidDevice, attempt: Int = 0) {
        if (isRegistered) return
        val ok = try {
            deviceProxy.registerApp(buildSdpSettings(), null, null, executor, hidCallback)
        } catch (_: Exception) {
            false
        }
        if (!ok) {
            if (attempt < 3) {
                // Clear any stale HID registration from a previous session and retry.
                try {
                    deviceProxy.unregisterApp()
                } catch (_: Exception) {
                }
                mainHandler.postDelayed({
                    val current = hidDevice
                    if (current != null && !isRegistered) {
                        registerHidApp(current, attempt + 1)
                    }
                }, 350L * (attempt + 1))
            } else {
                emit(
                    mapOf(
                        "type" to "error",
                        "message" to "Bluetooth HID busy — toggle Bluetooth off/on or close other remote apps"
                    )
                )
            }
        }
    }

    private val profileListener = object : BluetoothProfile.ServiceListener {
        override fun onServiceConnected(profile: Int, proxy: BluetoothProfile) {
            if (profile != BluetoothProfile.HID_DEVICE) return
            val deviceProxy = proxy as? BluetoothHidDevice ?: return
            hidDevice = deviceProxy
            registerHidApp(deviceProxy, 0)
        }

        override fun onServiceDisconnected(profile: Int) {
            if (profile == BluetoothProfile.HID_DEVICE) {
                hidDevice = null
                connectedHost = null
                isRegistered = false
                stopKeepAlive()
                emit(mapOf("type" to "connectionState", "state" to "disconnected"))
            }
        }
    }

    fun register(): Boolean {
        val adapter = bluetoothAdapter ?: return false
        if (!adapter.isEnabled) return false
        val existing = hidDevice
        if (existing != null) {
            if (isRegistered) return true
            registerHidApp(existing, 0)
            return true
        }
        return adapter.getProfileProxy(context, profileListener, BluetoothProfile.HID_DEVICE)
    }

    fun unregister() {
        userDisconnected = true
        stopKeepAlive()
        mainHandler.removeCallbacks(autoReconnectRunnable)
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
        userDisconnected = false
        lastHostAddress = address
        val proxy = hidDevice
        if (proxy == null || !isRegistered) {
            pendingConnectAddress = address
            return register()
        }
        return proxy.connect(device)
    }

    fun disconnect(): Boolean {
        userDisconnected = true
        stopKeepAlive()
        mainHandler.removeCallbacks(autoReconnectRunnable)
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
        executor.execute {
            kbPayload.fill(0)
            kbPayload[0] = (modifier and 0xFF).toByte()
            for (i in 0 until minOf(6, keys.size)) {
                kbPayload[2 + i] = (keys[i] and 0xFF).toByte()
            }
            try {
                proxy.sendReport(host, HidDescriptors.REPORT_ID_KEYBOARD, kbPayload)
                lastReportTimeMs = System.currentTimeMillis()
            } catch (_: Exception) {
            }
        }
        return true
    }

    fun sendMouse(buttons: Int, dx: Int, dy: Int, wheel: Int): Boolean {
        if (connectedHost == null || hidDevice == null) return false
        synchronized(mouseLock) {
            if (buttons != latestMouseButtons) {
                latestMouseButtons = buttons
                mouseButtonsDirty = true
            }
            pendingDx += dx
            pendingDy += dy
            pendingWheel += wheel
        }
        if (mouseFlushScheduled.compareAndSet(false, true)) {
            executor.execute(flushMouseRunnable)
        }
        return true
    }

    private val flushMouseRunnable = object : Runnable {
        override fun run() {
            val host = connectedHost
            val proxy = hidDevice
            if (host == null || proxy == null) {
                mouseFlushScheduled.set(false)
                return
            }
            var buttons: Int
            var dx: Int
            var dy: Int
            var wheel: Int
            var hasMore: Boolean

            synchronized(mouseLock) {
                buttons = latestMouseButtons
                dx = pendingDx.coerceIn(-127, 127)
                dy = pendingDy.coerceIn(-127, 127)
                wheel = pendingWheel.coerceIn(-127, 127)
                pendingDx -= dx
                pendingDy -= dy
                pendingWheel -= wheel
                val dirty = mouseButtonsDirty
                mouseButtonsDirty = false
                hasMore = pendingDx != 0 || pendingDy != 0 || pendingWheel != 0
                if (!dirty && dx == 0 && dy == 0 && wheel == 0) {
                    mouseFlushScheduled.set(false)
                    return
                }
            }

            mousePayload[0] = (buttons and 0x07).toByte()
            mousePayload[1] = dx.toByte()
            mousePayload[2] = dy.toByte()
            mousePayload[3] = wheel.toByte()
            try {
                proxy.sendReport(host, HidDescriptors.REPORT_ID_MOUSE, mousePayload)
                lastReportTimeMs = System.currentTimeMillis()
            } catch (_: Exception) {
            }

            if (hasMore) {
                executor.execute(this)
            } else {
                mouseFlushScheduled.set(false)
                // Re-check in case new input arrived right before clearing flag
                val needsRetry = synchronized(mouseLock) {
                    mouseButtonsDirty || pendingDx != 0 || pendingDy != 0 || pendingWheel != 0
                }
                if (needsRetry && mouseFlushScheduled.compareAndSet(false, true)) {
                    executor.execute(this)
                }
            }
        }
    }

    fun sendGamepad(buttons: Int, hat: Int, lx: Int, ly: Int, rx: Int, ry: Int): Boolean {
        if (connectedHost == null || hidDevice == null) return false
        synchronized(gamepadLock) {
            gpButtons = buttons
            gpHat = hat
            gpLx = lx
            gpLy = ly
            gpRx = rx
            gpRy = ry
        }
        if (gamepadFlushScheduled.compareAndSet(false, true)) {
            executor.execute(flushGamepadRunnable)
        }
        return true
    }

    private val flushGamepadRunnable = Runnable {
        gamepadFlushScheduled.set(false)
        val host = connectedHost ?: return@Runnable
        val proxy = hidDevice ?: return@Runnable
        synchronized(gamepadLock) {
            gamepadPayload[0] = (gpButtons and 0xFF).toByte()
            gamepadPayload[1] = ((gpButtons shr 8) and 0xFF).toByte()
            gamepadPayload[2] = (gpHat and 0x0F).toByte()
            // Map signed -127..127 from Flutter to canonical unsigned 0..255 (center = 128)
            gamepadPayload[3] = (gpLx.coerceIn(-127, 127) + 128).toByte()
            gamepadPayload[4] = (gpLy.coerceIn(-127, 127) + 128).toByte()
            gamepadPayload[5] = (gpRx.coerceIn(-127, 127) + 128).toByte()
            gamepadPayload[6] = (gpRy.coerceIn(-127, 127) + 128).toByte()
        }
        try {
            proxy.sendReport(host, HidDescriptors.REPORT_ID_GAMEPAD, gamepadPayload)
            lastReportTimeMs = System.currentTimeMillis()
        } catch (_: Exception) {
        }
    }
}
