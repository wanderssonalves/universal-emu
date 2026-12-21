package io.github.wanderssonalves.universal_emu

import android.content.Context
import android.hardware.input.InputManager
import android.os.Build
import android.os.CombinedVibration
import android.os.Handler
import android.os.Looper
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.view.InputDevice
import android.view.KeyEvent
import android.view.MotionEvent
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.sign

/**
 * Handles physical Android gamepads (Bluetooth / USB / OTG) for up to 4 simultaneous ports,
 * mapping Android key/motion events to Libretro RetroPad bitmasks and normalized analog axes,
 * with hotplug detection via [InputManager.InputDeviceListener] and rumble support via
 * [InputDevice.getVibratorManager] (API 31+) with optional device vibrator fallback.
 */
class AndroidGamepadHandler(
    private val context: Context,
) : MethodChannel.MethodCallHandler,
    EventChannel.StreamHandler,
    InputManager.InputDeviceListener {

    private data class PortState(
        val deviceId: Int,
        val pressedKeys: MutableSet<Int> = mutableSetOf(),
        var hatBitmask: Int = 0,
        var triggerBitmask: Int = 0,
        var lastBitmask: Int = 0,
        var lx: Float = 0f,
        var ly: Float = 0f,
        var rx: Float = 0f,
        var ry: Float = 0f,
    ) {
        fun computeBitmask(): Int {
            var mask = hatBitmask or triggerBitmask
            for (keyCode in pressedKeys) {
                mask = mask or keyCodeToRetroBit(keyCode)
            }
            return mask and 0xFFFF
        }
    }

    private val inputManager = context.getSystemService(Context.INPUT_SERVICE) as InputManager
    private val mainHandler = Handler(Looper.getMainLooper())
    private val portDeviceIds = IntArray(MAX_PORTS) { NO_DEVICE }
    private val portStates = arrayOfNulls<PortState>(MAX_PORTS)

    @Volatile
    private var deadzone: Float = DEFAULT_DEADZONE

    @Volatile
    private var fallbackToDeviceVibrator: Boolean = true

    @Volatile
    private var eventSink: EventChannel.EventSink? = null

    private var methodChannel: MethodChannel? = null
    private var eventChannel: EventChannel? = null
    private var listenerRegistered: Boolean = false

    fun attach(flutterEngine: FlutterEngine) {
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        methodChannel = MethodChannel(messenger, METHOD_CHANNEL_NAME).also {
            it.setMethodCallHandler(this)
        }
        eventChannel = EventChannel(messenger, EVENT_CHANNEL_NAME).also {
            it.setStreamHandler(this)
        }
        if (!listenerRegistered) {
            inputManager.registerInputDeviceListener(this, mainHandler)
            listenerRegistered = true
        }
        scanConnectedDevices(emitChange = false)
    }

    fun dispose() {
        for (port in 0 until MAX_PORTS) {
            stopRumbleForPort(port)
        }
        if (listenerRegistered) {
            inputManager.unregisterInputDeviceListener(this)
            listenerRegistered = false
        }
        methodChannel?.setMethodCallHandler(null)
        methodChannel = null
        eventChannel?.setStreamHandler(null)
        eventChannel = null
        eventSink = null
        for (port in 0 until MAX_PORTS) {
            portDeviceIds[port] = NO_DEVICE
            portStates[port] = null
        }
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        eventSink = events
        scanConnectedDevices(emitChange = false)
        emitDevicesEvent()
    }

    override fun onCancel(arguments: Any?) {
        eventSink = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "listDevices" -> {
                scanConnectedDevices(emitChange = false)
                result.success(buildDeviceList())
            }
            "setDeadzone" -> {
                val raw = call.argument<Number>("deadzone")?.toFloat()
                    ?: (call.arguments as? Number)?.toFloat()
                if (raw == null || raw.isNaN()) {
                    result.error("INVALID_ARG", "Missing deadzone value", null)
                    return
                }
                deadzone = raw.coerceIn(0f, 0.95f)
                result.success(true)
            }
            "setRumble" -> {
                val port = call.argument<Number>("port")?.toInt()
                val strong = call.argument<Number>("strong")?.toInt()
                val weak = call.argument<Number>("weak")?.toInt()
                val fallback = call.argument<Boolean>("fallbackToDeviceVibrator")
                if (fallback != null) {
                    fallbackToDeviceVibrator = fallback
                }
                if (port == null || strong == null || weak == null) {
                    result.error("INVALID_ARG", "Missing setRumble arguments", null)
                    return
                }
                result.success(setRumble(port, strong, weak))
            }
            else -> result.notImplemented()
        }
    }

    override fun onInputDeviceAdded(deviceId: Int) {
        val device = InputDevice.getDevice(deviceId) ?: return
        if (!isRealController(device)) return
        if (assignPortIfNeeded(deviceId) >= 0) {
            emitDevicesEvent()
        }
    }

    override fun onInputDeviceRemoved(deviceId: Int) {
        val port = findPortForDevice(deviceId)
        if (port < 0) return
        stopRumbleForPort(port)
        portDeviceIds[port] = NO_DEVICE
        portStates[port] = null
        emitInputEvent(port, 0, 0f, 0f, 0f, 0f)
        emitDevicesEvent()
    }

    override fun onInputDeviceChanged(deviceId: Int) {
        val device = InputDevice.getDevice(deviceId)
        val existingPort = findPortForDevice(deviceId)
        if (device == null || !isRealController(device)) {
            if (existingPort >= 0) {
                onInputDeviceRemoved(deviceId)
            }
            return
        }
        if (existingPort < 0) {
            if (assignPortIfNeeded(deviceId) >= 0) {
                emitDevicesEvent()
            }
        } else {
            emitDevicesEvent()
        }
    }

    fun handleKeyEvent(event: KeyEvent): Boolean {
        val device = event.device ?: InputDevice.getDevice(event.deviceId) ?: return false
        if (!isRealController(device)) return false
        val bit = keyCodeToRetroBit(event.keyCode)
        if (bit == 0) return false

        val port = assignPortIfNeeded(device.id)
        if (port < 0) return false
        val state = portStates[port] ?: return false

        when (event.action) {
            KeyEvent.ACTION_DOWN -> {
                if (event.repeatCount > 0) return true
                state.pressedKeys.add(event.keyCode)
            }
            KeyEvent.ACTION_UP -> {
                state.pressedKeys.remove(event.keyCode)
            }
            else -> return false
        }

        val nextBitmask = state.computeBitmask()
        if (nextBitmask != state.lastBitmask) {
            state.lastBitmask = nextBitmask
            emitInputEvent(port, nextBitmask, state.lx, state.ly, state.rx, state.ry)
        }
        return true
    }

    fun handleGenericMotionEvent(event: MotionEvent): Boolean {
        if (event.action != MotionEvent.ACTION_MOVE) return false
        val source = event.source
        val isJoystickSource = (source and InputDevice.SOURCE_JOYSTICK) == InputDevice.SOURCE_JOYSTICK
        val isGamepadSource = (source and InputDevice.SOURCE_GAMEPAD) == InputDevice.SOURCE_GAMEPAD
        val isDpadSource = (source and InputDevice.SOURCE_DPAD) == InputDevice.SOURCE_DPAD
        if (!isJoystickSource && !isGamepadSource && !isDpadSource) return false

        val device = event.device ?: InputDevice.getDevice(event.deviceId) ?: return false
        if (!isRealController(device)) return false

        val port = assignPortIfNeeded(device.id)
        if (port < 0) return false
        val state = portStates[port] ?: return false

        val dz = deadzone
        val lx = applyDeadzone(getCenteredAxis(event, device, MotionEvent.AXIS_X), dz)
        val ly = applyDeadzone(getCenteredAxis(event, device, MotionEvent.AXIS_Y), dz)

        val rawZ = getCenteredAxis(event, device, MotionEvent.AXIS_Z)
        val rawRx = getCenteredAxis(event, device, MotionEvent.AXIS_RX)
        val rx = applyDeadzone(if (abs(rawZ) >= abs(rawRx)) rawZ else rawRx, dz)

        val rawRz = getCenteredAxis(event, device, MotionEvent.AXIS_RZ)
        val rawRy = getCenteredAxis(event, device, MotionEvent.AXIS_RY)
        val ry = applyDeadzone(if (abs(rawRz) >= abs(rawRy)) rawRz else rawRy, dz)

        val hatX = event.getAxisValue(MotionEvent.AXIS_HAT_X)
        val hatY = event.getAxisValue(MotionEvent.AXIS_HAT_Y)
        var hatMask = 0
        if (hatX <= -HAT_THRESHOLD) hatMask = hatMask or BIT_LEFT
        if (hatX >= HAT_THRESHOLD) hatMask = hatMask or BIT_RIGHT
        if (hatY <= -HAT_THRESHOLD) hatMask = hatMask or BIT_UP
        if (hatY >= HAT_THRESHOLD) hatMask = hatMask or BIT_DOWN
        state.hatBitmask = hatMask

        val lTrigger = max(
            event.getAxisValue(MotionEvent.AXIS_LTRIGGER),
            event.getAxisValue(MotionEvent.AXIS_BRAKE),
        )
        val rTrigger = max(
            event.getAxisValue(MotionEvent.AXIS_RTRIGGER),
            event.getAxisValue(MotionEvent.AXIS_GAS),
        )
        var triggerMask = 0
        if (lTrigger >= TRIGGER_THRESHOLD) triggerMask = triggerMask or BIT_L2
        if (rTrigger >= TRIGGER_THRESHOLD) triggerMask = triggerMask or BIT_R2
        state.triggerBitmask = triggerMask

        val nextBitmask = state.computeBitmask()
        val changed = nextBitmask != state.lastBitmask ||
            abs(lx - state.lx) > AXIS_EPSILON ||
            abs(ly - state.ly) > AXIS_EPSILON ||
            abs(rx - state.rx) > AXIS_EPSILON ||
            abs(ry - state.ry) > AXIS_EPSILON

        if (changed) {
            state.lastBitmask = nextBitmask
            state.lx = lx
            state.ly = ly
            state.rx = rx
            state.ry = ry
            emitInputEvent(port, nextBitmask, lx, ly, rx, ry)
        }
        return true
    }

    fun setRumble(port: Int, strong: Int, weak: Int): Boolean {
        if (port !in 0 until MAX_PORTS) return false
        val clampedStrong = strong.coerceIn(0, MAX_RUMBLE_VALUE)
        val clampedWeak = weak.coerceIn(0, MAX_RUMBLE_VALUE)
        val deviceId = portDeviceIds[port]
        val device = if (deviceId != NO_DEVICE) InputDevice.getDevice(deviceId) else null

        if (device != null && applyControllerRumble(device, clampedStrong, clampedWeak)) {
            return true
        }
        if (fallbackToDeviceVibrator) {
            return applyDeviceFallbackRumble(clampedStrong, clampedWeak)
        }
        return false
    }

    private fun stopRumbleForPort(port: Int) {
        if (port !in 0 until MAX_PORTS) return
        val deviceId = portDeviceIds[port]
        val device = if (deviceId != NO_DEVICE) InputDevice.getDevice(deviceId) else null
        if (device != null) {
            applyControllerRumble(device, 0, 0)
        }
    }

    private fun applyControllerRumble(device: InputDevice, strong: Int, weak: Int): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val manager = device.vibratorManager
            val vibratorIds = manager.vibratorIds
            if (vibratorIds.isNotEmpty()) {
                if (strong == 0 && weak == 0) {
                    manager.cancel()
                    return true
                }
                val strongAmp = scaleRumbleToAmplitude(strong)
                val weakAmp = scaleRumbleToAmplitude(weak)
                val parallel = CombinedVibration.startParallel()
                var added = false
                if (vibratorIds.size >= 2) {
                    if (strongAmp > 0) {
                        val vib = manager.getVibrator(vibratorIds[0])
                        parallel.addVibrator(vibratorIds[0], createOneShotEffect(vib, strongAmp))
                        added = true
                    }
                    if (weakAmp > 0) {
                        val vib = manager.getVibrator(vibratorIds[1])
                        parallel.addVibrator(vibratorIds[1], createOneShotEffect(vib, weakAmp))
                        added = true
                    }
                } else {
                    val combinedAmp = max(strongAmp, weakAmp)
                    if (combinedAmp > 0) {
                        val vib = manager.getVibrator(vibratorIds[0])
                        parallel.addVibrator(vibratorIds[0], createOneShotEffect(vib, combinedAmp))
                        added = true
                    }
                }
                if (added) {
                    manager.vibrate(parallel.combine())
                } else {
                    manager.cancel()
                }
                return true
            }
        }

        @Suppress("DEPRECATION")
        val legacyVibrator = device.vibrator
        if (legacyVibrator.hasVibrator()) {
            return vibrateSingle(legacyVibrator, max(strong, weak))
        }
        return false
    }

    private fun applyDeviceFallbackRumble(strong: Int, weak: Int): Boolean {
        val vibrator = getSystemVibrator() ?: return false
        if (!vibrator.hasVibrator()) return false
        return vibrateSingle(vibrator, max(strong, weak))
    }

    private fun vibrateSingle(vibrator: Vibrator, intensity: Int): Boolean {
        if (intensity <= 0) {
            vibrator.cancel()
            return true
        }
        val amp = scaleRumbleToAmplitude(intensity)
        if (amp <= 0) {
            vibrator.cancel()
            return true
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            vibrator.vibrate(createOneShotEffect(vibrator, amp))
        } else {
            @Suppress("DEPRECATION")
            vibrator.vibrate(RUMBLE_DURATION_MS)
        }
        return true
    }

    private fun createOneShotEffect(vibrator: Vibrator, amplitude: Int): VibrationEffect {
        val effectiveAmp = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && vibrator.hasAmplitudeControl()) {
            amplitude.coerceIn(1, 255)
        } else {
            VibrationEffect.DEFAULT_AMPLITUDE
        }
        return VibrationEffect.createOneShot(RUMBLE_DURATION_MS, effectiveAmp)
    }

    private fun getSystemVibrator(): Vibrator? {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val manager = context.getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager
            manager?.defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            context.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
        }
    }

    private fun scanConnectedDevices(emitChange: Boolean) {
        var changed = false
        val activeIds = inputManager.inputDeviceIds.toSet()

        for (port in 0 until MAX_PORTS) {
            val id = portDeviceIds[port]
            if (id != NO_DEVICE && id !in activeIds) {
                portDeviceIds[port] = NO_DEVICE
                portStates[port] = null
                changed = true
            }
        }

        for (id in activeIds) {
            val device = InputDevice.getDevice(id) ?: continue
            if (!isRealController(device)) continue
            if (findPortForDevice(id) < 0 && assignPortIfNeeded(id) >= 0) {
                changed = true
            }
        }

        if (changed && emitChange) {
            emitDevicesEvent()
        }
    }

    private fun findPortForDevice(deviceId: Int): Int {
        for (port in 0 until MAX_PORTS) {
            if (portDeviceIds[port] == deviceId) return port
        }
        return -1
    }

    private fun assignPortIfNeeded(deviceId: Int): Int {
        val existing = findPortForDevice(deviceId)
        if (existing >= 0) return existing
        for (port in 0 until MAX_PORTS) {
            if (portDeviceIds[port] == NO_DEVICE) {
                portDeviceIds[port] = deviceId
                portStates[port] = PortState(deviceId = deviceId)
                return port
            }
        }
        return -1
    }

    private fun buildDeviceList(): List<Map<String, Any>> {
        val list = mutableListOf<Map<String, Any>>()
        for (port in 0 until MAX_PORTS) {
            val id = portDeviceIds[port]
            if (id == NO_DEVICE) continue
            val device = InputDevice.getDevice(id) ?: continue
            list.add(
                mapOf(
                    "port" to port,
                    "deviceId" to id,
                    "name" to (device.name ?: "Controller ${port + 1}"),
                    "vendorId" to device.vendorId,
                    "productId" to device.productId,
                    "hasVibrator" to hasControllerVibrator(device),
                ),
            )
        }
        return list
    }

    private fun hasControllerVibrator(device: InputDevice): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            if (device.vibratorManager.vibratorIds.isNotEmpty()) return true
        }
        @Suppress("DEPRECATION")
        return device.vibrator.hasVibrator()
    }

    private fun emitInputEvent(
        port: Int,
        bitmask: Int,
        lx: Float,
        ly: Float,
        rx: Float,
        ry: Float,
    ) {
        val payload = mapOf(
            "type" to "input",
            "port" to port,
            "bitmask" to (bitmask and 0xFFFF),
            "lx" to lx.toDouble(),
            "ly" to ly.toDouble(),
            "rx" to rx.toDouble(),
            "ry" to ry.toDouble(),
        )
        postEvent(payload)
    }

    private fun emitDevicesEvent() {
        val payload = mapOf(
            "type" to "devices",
            "devices" to buildDeviceList(),
        )
        postEvent(payload)
    }

    private fun postEvent(payload: Map<String, Any>) {
        if (Looper.myLooper() == Looper.getMainLooper()) {
            eventSink?.success(payload)
        } else {
            mainHandler.post { eventSink?.success(payload) }
        }
    }

    companion object {
        const val METHOD_CHANNEL_NAME = "universal_emu/android_gamepad"
        const val EVENT_CHANNEL_NAME = "universal_emu/android_gamepad_events"

        private const val MAX_PORTS = 4
        private const val NO_DEVICE = -1
        private const val DEFAULT_DEADZONE = 0.12f
        private const val HAT_THRESHOLD = 0.5f
        private const val TRIGGER_THRESHOLD = 0.25f
        private const val AXIS_EPSILON = 0.002f
        private const val MAX_RUMBLE_VALUE = 65535
        private const val RUMBLE_DURATION_MS = 250L

        // Libretro RETRO_DEVICE_ID_JOYPAD_* bit positions
        private const val BIT_B = 1 shl 0
        private const val BIT_Y = 1 shl 1
        private const val BIT_SELECT = 1 shl 2
        private const val BIT_START = 1 shl 3
        private const val BIT_UP = 1 shl 4
        private const val BIT_DOWN = 1 shl 5
        private const val BIT_LEFT = 1 shl 6
        private const val BIT_RIGHT = 1 shl 7
        private const val BIT_A = 1 shl 8
        private const val BIT_X = 1 shl 9
        private const val BIT_L = 1 shl 10
        private const val BIT_R = 1 shl 11
        private const val BIT_L2 = 1 shl 12
        private const val BIT_R2 = 1 shl 13
        private const val BIT_L3 = 1 shl 14
        private const val BIT_R3 = 1 shl 15

        private fun isRealController(device: InputDevice): Boolean {
            if (device.isVirtual || device.id <= 0) return false
            val sources = device.sources
            val isGamepad = (sources and InputDevice.SOURCE_GAMEPAD) == InputDevice.SOURCE_GAMEPAD
            val isJoystick = (sources and InputDevice.SOURCE_JOYSTICK) == InputDevice.SOURCE_JOYSTICK
            val isDpad = (sources and InputDevice.SOURCE_DPAD) == InputDevice.SOURCE_DPAD
            return isGamepad || isJoystick || isDpad
        }

        private fun keyCodeToRetroBit(keyCode: Int): Int = when (keyCode) {
            KeyEvent.KEYCODE_BUTTON_A -> BIT_B
            KeyEvent.KEYCODE_BUTTON_B -> BIT_A
            KeyEvent.KEYCODE_BUTTON_X -> BIT_Y
            KeyEvent.KEYCODE_BUTTON_Y -> BIT_X
            KeyEvent.KEYCODE_BUTTON_L1 -> BIT_L
            KeyEvent.KEYCODE_BUTTON_R1 -> BIT_R
            KeyEvent.KEYCODE_BUTTON_L2 -> BIT_L2
            KeyEvent.KEYCODE_BUTTON_R2 -> BIT_R2
            KeyEvent.KEYCODE_BUTTON_THUMBL -> BIT_L3
            KeyEvent.KEYCODE_BUTTON_THUMBR -> BIT_R3
            KeyEvent.KEYCODE_BUTTON_START -> BIT_START
            KeyEvent.KEYCODE_BUTTON_SELECT -> BIT_SELECT
            KeyEvent.KEYCODE_BUTTON_MODE -> BIT_SELECT or BIT_START
            KeyEvent.KEYCODE_DPAD_UP -> BIT_UP
            KeyEvent.KEYCODE_DPAD_DOWN -> BIT_DOWN
            KeyEvent.KEYCODE_DPAD_LEFT -> BIT_LEFT
            KeyEvent.KEYCODE_DPAD_RIGHT -> BIT_RIGHT
            else -> 0
        }

        private fun getCenteredAxis(event: MotionEvent, device: InputDevice, axis: Int): Float {
            val range = device.getMotionRange(axis, event.source) ?: return 0f
            val value = event.getAxisValue(axis)
            return if (abs(value) > range.flat) value else 0f
        }

        private fun applyDeadzone(value: Float, deadzone: Float): Float {
            val magnitude = abs(value)
            if (magnitude <= deadzone) return 0f
            val denom = (1f - deadzone).coerceAtLeast(0.001f)
            val scaled = ((magnitude - deadzone) / denom).coerceIn(0f, 1f)
            return sign(value) * scaled
        }

        private fun scaleRumbleToAmplitude(value: Int): Int {
            if (value <= 0) return 0
            return ((value * 255) / MAX_RUMBLE_VALUE).coerceIn(1, 255)
        }
    }
}
