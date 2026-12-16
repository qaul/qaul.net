// Copyright (c) 2023 Open Community Project Association https://ocpa.ch
// This software is published under the AGPLv3 license.

package net.qaul.ble.core

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.location.LocationManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.util.Log
import android.widget.Toast
import androidx.core.app.ActivityCompat
import androidx.lifecycle.LifecycleService
import com.google.protobuf.ByteString
import net.qaul.ble.AppLog
import net.qaul.ble.BLEUtils
import net.qaul.ble.RemoteLog
import net.qaul.ble.callback.BleRequestCallback
import qaul.sys.ble.BleOuterClass
// qaul BLE engine (transport layer). NOTE: these still declare the net.qaul.ble.test.* package
// even though the files moved into net/qaul/ble/ — rename later and update these imports.
import net.qaul.ble.test.ble.manager.BleManager
import net.qaul.ble.test.ble.util.toHexKey
import net.qaul.ble.test.ble.metrics.SessionLogger
import net.qaul.ble.test.ble.metrics.GpsProvider
import net.qaul.ble.test.ble.util.hexKeyToBytes
import net.qaul.ble.test.ble.server.GattServer
import net.qaul.ble.test.ble.advertiser.BleAdvertiser
import net.qaul.ble.test.ble.scanner.BleScanner
import net.qaul.ble.test.ble.debug.BleDebugOverlay
import net.qaul.ble.test.ble.util.toHexString
import net.qaul.ble.BleConstants
import kotlin.random.Random

@SuppressLint("MissingPermission")
open class BleWrapperClass(context: Activity) {
    private val TAG: String = "BleWrapperClass"
    private val context = context
    private var errorText = ""
    private var noRights = false
    private var bleCallback: BleRequestCallback? = null
    private var qaulId: ByteArray? = null
    private var advertMode = "low_latency"
    private var bleStarted = false

    public var mHandler: Handler? = null

    /**
     * Constructor of BleWrapperClass
     */
    init {
        this.also { sInstance = it }
        mHandler = Handler(Looper.getMainLooper())

        net.qaul.libqaul.loadLibqaul()
        nativeSetCallback(object : ILibqaulCallback {
            override fun OnLibqaulMessage(data: ByteArray) {
                AppLog.i("===libqaul===", "This was called from libqaul.  :-)")

                mHandler?.post {
                    sInstance.receiveRequest(ByteString.copyFrom(data), null)
                }
            }
        })
    }

    /**
     * Static Member Declaration
     */
    companion object {
        val serviceManager = this
        lateinit var sInstance: BleWrapperClass

        const val LOCATION_PERMISSION_REQ_CODE = 111
        const val LOCATION_ENABLE_REQ_CODE = 112
        const val REQUEST_ENABLE_BT = 113
        const val BLE_PERMISSION_REQ_CODE_12 = 114
    }

    interface ILibqaulCallback {
        fun OnLibqaulMessage(data: ByteArray)
    }

    external fun nativeSetCallback(callback: ILibqaulCallback)

    /**
     * This Method set BleRequestCallback
     */
    open fun setBleRequestCallback(callback: BleRequestCallback?) {
        bleCallback = callback
    }

    /**
     * This Method get BLERequest from UI & Return BLEResponse by Callback Interface Method
     */
    open fun receiveRequest(data: ByteString, callback: BleRequestCallback?) {
        val bleReq: BleOuterClass.Ble = BleOuterClass.Ble.parseFrom(data)
        if (bleReq.isInitialized) {
            if (callback != null) bleCallback = callback

            Log.i(TAG, bleReq.messageCase.toString())
            when (bleReq.messageCase) {
                BleOuterClass.Ble.MessageCase.INFO_REQUEST -> {
                    getDeviceInfo()
                }
                BleOuterClass.Ble.MessageCase.START_REQUEST -> {
                    qaulId = bleReq.startRequest.qaulId.toByteArray()
                    AppLog.i(TAG, "BLE starting — my q8id: ${qaulId?.toHexString()}")
                    advertMode = bleReq.startRequest.powerSetting.toString()
                    if (qaulId != null) {
                        startService(context = context)
                    } else {
                        val bleRes = BleOuterClass.Ble.newBuilder()
                        val startResult = BleOuterClass.BleStartResult.newBuilder()
                        startResult.success = false
                        startResult.errorReason = BleOuterClass.BleError.UNKNOWN_ERROR
                        startResult.errorMessage = "qaul id is required"
                        bleRes.startResult = startResult.build()
                        sendResponse(bleRes)
                    }
                }
                BleOuterClass.Ble.MessageCase.STOP_REQUEST -> {
                    stopService()
                }

                BleOuterClass.Ble.MessageCase.DIRECT_SEND -> {
                    val bleDirectSend = bleReq.directSend
                    BleManager.sendMessage(
                        bleDirectSend.receiverId.toByteArray(),
                        bleDirectSend.data.toByteArray(),
                        bleDirectSend.messageId.toByteArray().toHexKey()
                    )
                }
                else -> {}
            }
        }
    }

    /**
     * This Method Will send response message to App & libqaul library
     */
    private fun sendResponse(bleRes: BleOuterClass.Ble.Builder) {
//        AppLog.e("TAG", "sendResponse()-----------> ${bleRes.messageCase} $bleRes")
        mHandler?.post {
            //callback response for App

            bleCallback?.bleResponse(bleRes.build().toByteString())
//            AppLog.e(TAG, "sendResponse:: $bleRes")
            //callback response for libqaul
            net.qaul.libqaul.syssend(bleRes.build().toByteArray())
        }

    }

    /**
     * This Method Will Stop the Service & Advertisement.
     */
    private fun stopService() {
        Log.i(TAG, "stopService()")

        unregisterBtStateReceiver()
        stopEngine()
        bleStarted = false
        BleConstants.ENGINE_READY = false

        val bleRes = BleOuterClass.Ble.newBuilder()
        val stopResult = BleOuterClass.BleStopResult.newBuilder()
        stopResult.success = true
        bleRes.stopResult = stopResult.build()
        sendResponse(bleRes)
    }

    /**
     * Bring up the BLE engine: manager, GATT server, then the staged advertiser + scanner, plus the
     * debug overlay. Shared by startService and the Bluetooth on  path. Staged so we don't
     * fire connectGatt into a half initialised stack.
     */
    private fun startEngine(appContext: Context) {
        BleManager.start(appContext)
        GattServer.start(appContext)          // register our service first (immediate)

        val handler = Handler(Looper.getMainLooper())
        handler.postDelayed(
            {
                BleAdvertiser.start(appContext)
                // Inbound connections are accepted from here on. Gated on the advertiser rather
                // than the scanner: advertising is what makes us legitimately discoverable.
                BleConstants.ENGINE_READY = true
            },
            BleConstants.STARTUP_ADVERTISE_DELAY_MS
        )
        val scanDelay = Random.nextLong(
            BleConstants.STARTUP_SCAN_DELAY_MIN_MS,
            BleConstants.STARTUP_SCAN_DELAY_MAX_MS
        ) //TODO: This is very likely unnecessary
        handler.postDelayed({ BleScanner.start(appContext) }, scanDelay)
        AppLog.i(TAG, "BLE engine staging: advertise in ${BleConstants.STARTUP_ADVERTISE_DELAY_MS}ms, scan in ${scanDelay}ms")

        // On device debug overlay (needs the Activity context to request the overlay permission)
        if (BleConstants.DEBUG_OVERLAY) BleDebugOverlay.show(context)
    }

    /** Tear down the BLE engine (reverse of [startEngine]). BleManager.stop force closes all GATT
     *  client handles, so this also releases the resources that, if leaked, eventually can block the entire bluetooth stack.
     **/
    private fun stopEngine() {
        runCatching { BleDebugOverlay.hide() }
        runCatching { BleScanner.stop() }
        runCatching { BleAdvertiser.stop() }
        runCatching { GattServer.stop() }
        runCatching { BleManager.stop() }
    }

    // Bluetooth on/off recovery
    // The app holds GATT server, advertisers, scanners and GATT client handles. If the user toggles
    // Bluetooth (or the OS resets the stack) and we don't release them, those handles become zombies
    // that block the stack from coming back up. So we release everything when BT goes off and re-acquire when it comes back.

    private var btReceiverRegistered = false

    private val btStateReceiver = object : BroadcastReceiver() {
        override fun onReceive(ctx: Context?, intent: Intent?) {
            if (intent?.action != BluetoothAdapter.ACTION_STATE_CHANGED) return
            when (intent.getIntExtra(BluetoothAdapter.EXTRA_STATE, BluetoothAdapter.ERROR)) {
                BluetoothAdapter.STATE_TURNING_OFF, BluetoothAdapter.STATE_OFF -> {
                    AppLog.i(TAG, "Bluetooth going off - releasing BLE resources")
                    stopEngine()
                }
                BluetoothAdapter.STATE_ON -> {
                    if (bleStarted) {
                        AppLog.i(TAG, "Bluetooth back on - re-acquiring BLE")
                        // Small delay so the restarted stack is ready, stopEngine first
                        // guards against starting the engine twice.
                        mHandler?.postDelayed({
                            stopEngine()
                            startEngine(context.applicationContext)
                        }, 1_000)
                    }
                }
            }
        }
    }

    private fun registerBtStateReceiver(ctx: Context) {
        if (btReceiverRegistered) return
        val filter = IntentFilter(BluetoothAdapter.ACTION_STATE_CHANGED)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            ctx.applicationContext.registerReceiver(btStateReceiver, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            @Suppress("UnspecifiedRegisterReceiverFlag")
            ctx.applicationContext.registerReceiver(btStateReceiver, filter)
        }
        btReceiverRegistered = true
    }

    private fun unregisterBtStateReceiver() {
        if (!btReceiverRegistered) return
        try { context.applicationContext.unregisterReceiver(btStateReceiver) } catch (_: Exception) {}
        btReceiverRegistered = false
    }

    /**
     * One-time dump of this device's BLE capabilities at engine start — for the test roster and to
     * see at a glance which phones can do long-range (Coded PHY) / extended advertising. The PHY/
     * extended-advert flags require API 26+; older devices report them as unavailable.
     */
    private fun logDeviceCapabilities(context: Context) {
        try {
            val adapter = (context.getSystemService(Context.BLUETOOTH_SERVICE) as BluetoothManager).adapter
            if (adapter == null) {
                AppLog.i(TAG, "BLE CAPS: no BluetoothAdapter")
                return
            }
            val sb = StringBuilder("BLE CAPS  ${Build.MANUFACTURER} ${Build.MODEL} / Android ${Build.VERSION.RELEASE} (SDK ${Build.VERSION.SDK_INT}) | ")
            sb.append("q8id=${qaulId?.toHexString()} ")
            sb.append("multiAdv=${adapter.isMultipleAdvertisementSupported} ")
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                sb.append("2M=${adapter.isLe2MPhySupported} ")
                sb.append("coded=${adapter.isLeCodedPhySupported} ")        // long range
                sb.append("extAdv=${adapter.isLeExtendedAdvertisingSupported} ")
                sb.append("periodicAdv=${adapter.isLePeriodicAdvertisingSupported} ")
                sb.append("maxAdvLen=${adapter.leMaximumAdvertisingDataLength}")
            } else {
                sb.append("(2M/coded/extAdv require API 26+)")
            }
            AppLog.i(TAG, sb.toString())
        } catch (e: Exception) {
            AppLog.e(TAG, "BLE CAPS log failed $e")
        }
    }

    /**
     * This Method Will Start BLEService
     */
    private fun startService(context: Context) {
        Log.i(TAG, "startService()")

        if (!isBleScanConditionSatisfy()) return
        val id = qaulId ?: return

        if(!bleStarted) {
            bleStarted = true
            BleConstants.LOCAL_QAUL_ID = id
            // Field-test recording starts automatically here (first point the real qaul ID is known,
            // so the session is labelled correctly). Resumes the current file if the app was
            // restarted mid run, see SessionLogger.SESSION_RESUME_GAP_MS.
            SessionLogger[context].startSession(BleConstants.LOCAL_QAUL_ID.toHexKey(), 0L)
            // Location is acquired ONLY for field test telemetry — the mesh itself never needs a
            // position. If it where left on, permissions would be required and its only ever used
            // for creating logs stored ONLY on the local device
            if (BleConstants.FIELD_TEST) GpsProvider.start(context)
            logDeviceCapabilities(context)
            wireBleManagerCallbacks()
            registerBtStateReceiver(context)      // auto recover the engine across Bluetooth toggles
            startEngine(context.applicationContext)

            val bleRes = BleOuterClass.Ble.newBuilder()
            val startResult = BleOuterClass.BleStartResult.newBuilder()
            startResult.success = true
            bleRes.startResult = startResult.build()
            sendResponse(bleRes)
        }
        else {
            AppLog.e(TAG, "Already Started")
            val bleRes = BleOuterClass.Ble.newBuilder()
            val startResult = BleOuterClass.BleStartResult.newBuilder()
            startResult.success = true
            startResult.errorReason = BleOuterClass.BleError.UNKNOWN_ERROR
            startResult.errorMessage = "Ble Module already Started"
            bleRes.startResult = startResult.build()
            sendResponse(bleRes)
        }

    }

    private fun wireBleManagerCallbacks() {
        BleManager.onMessageReceived = { fromQaulId, data ->
            val bleRes = BleOuterClass.Ble.newBuilder()
            val directReceived = BleOuterClass.BleDirectReceived.newBuilder()
            directReceived.from = ByteString.copyFrom(fromQaulId)
            directReceived.data = ByteString.copyFrom(data)
            bleRes.directReceived = directReceived.build()
            sendResponse(bleRes)
        }
        BleManager.onMessageResult = { messageId, success ->
            val bleRes = BleOuterClass.Ble.newBuilder()
            val directSendResult = BleOuterClass.BleDirectSendResult.newBuilder()
            // messageId is the hex key of libqaul's original byte message_id, reconstruct the bytes.
            directSendResult.id = ByteString.copyFrom(messageId.hexKeyToBytes())
            directSendResult.success = success
            directSendResult.errorMessage = if (success) "delivered" else "delivery failed"
            bleRes.directSendResult = directSendResult.build()
            sendResponse(bleRes)
        }
        BleManager.onNeighbourUp = { qaulId ->
            val bleRes = BleOuterClass.Ble.newBuilder()
            val deviceDiscovered = BleOuterClass.BleDeviceDiscovered.newBuilder()
            deviceDiscovered.qaulId = ByteString.copyFrom(qaulId)
            // TODO: surface real RSSI (and transport: 1M vs Coded) once onNeighbourUp carries them.
            deviceDiscovered.rssi = 0
            bleRes.deviceDiscovered = deviceDiscovered.build()
            sendResponse(bleRes)
        }
        BleManager.onNeighbourDown = { qaulId ->
            val bleRes = BleOuterClass.Ble.newBuilder()
            val deviceUnavailable = BleOuterClass.BleDeviceUnavailable.newBuilder()
            deviceUnavailable.qaulId = ByteString.copyFrom(qaulId)
            bleRes.deviceUnavailable = deviceUnavailable.build()
            sendResponse(bleRes)
        }
    }

    /**
     * This Method Return Device Information Regarding BLE Functionality & Permissions
     */
    private fun getDeviceInfo() {
        Log.i(TAG, "getDeviceInfo()")

        val bluetoothManager =
            context.getSystemService(LifecycleService.BLUETOOTH_SERVICE) as BluetoothManager
        val adapter = bluetoothManager.adapter
        val bleRes: BleOuterClass.Ble.Builder = BleOuterClass.Ble.newBuilder()
        val bleResInfoResponse = BleOuterClass.BleInfoResponse.newBuilder()
        if (bleRes.isInitialized) {
            if (bleResInfoResponse.isInitialized) {
                val deviceInfoBuilder: BleOuterClass.BleDeviceInfo.Builder =
                    BleOuterClass.BleDeviceInfo.newBuilder()
                deviceInfoBuilder.bluetoothOn = isBluetoothEnable()
                deviceInfoBuilder.id = ""
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    if (ActivityCompat.checkSelfPermission(
                            context, Manifest.permission.BLUETOOTH_CONNECT
                        ) == PackageManager.PERMISSION_GRANTED
                    ) {
                        deviceInfoBuilder.name = adapter.name
                    } else {
                        deviceInfoBuilder.name = getDeviceName()
                    }
                } else {
                    deviceInfoBuilder.name = adapter.name
                }
                deviceInfoBuilder.bleSupport = isBLeSupported()
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    deviceInfoBuilder.advExtended = adapter.isLeExtendedAdvertisingSupported
                    deviceInfoBuilder.le2M = adapter.isLe2MPhySupported
                    deviceInfoBuilder.leCoded = adapter.isLeCodedPhySupported
                    deviceInfoBuilder.advExtendedBytes = adapter.leMaximumAdvertisingDataLength

                    //Return true if LE Periodic Advertising feature is supported.
                    deviceInfoBuilder.lePeriodicAdvSupport =
                        adapter.isLePeriodicAdvertisingSupported
                    //Return true if the multi advertisement is supported by the chipset
                    deviceInfoBuilder.leMultipleAdvSupport =
                        adapter.isMultipleAdvertisementSupported
                }
                //Return true if offloaded filters are supported true if chipset supports on-chip filtering
                deviceInfoBuilder.offloadFilterSupport = adapter.isOffloadedFilteringSupported

                //Return true if offloaded scan batching is supported true if chipset supports on-chip scan batching
                deviceInfoBuilder.offloadScanBatchingSupport =
                    adapter.isOffloadedScanBatchingSupported
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    deviceInfoBuilder.leAudio = isClass("android.bluetooth.BluetoothLeAudio")
                }
                bleResInfoResponse.device = deviceInfoBuilder.build()
            }
            bleRes.infoResponse = bleResInfoResponse.build()
            sendResponse(bleRes)
        }
    }

    /**
     * This Method Checks if inputted Class Exist or Not
     */
    private fun isClass(className: String): Boolean {
        return try {
            Class.forName(className)
            true
        } catch (e: ClassNotFoundException) {
            false
        }
    }

    /**
     * Checks if BLE Feature is Supported or Not
     */
    private fun isBLeSupported(): Boolean {
        return context.packageManager.hasSystemFeature(PackageManager.FEATURE_BLUETOOTH_LE)
    }

    /**
     * Checks if Bluetooth is Enabled or Not
     */
    private fun isBluetoothEnable(): Boolean {
        val bluetoothManager =
            context.getSystemService(Context.BLUETOOTH_SERVICE) as BluetoothManager
        val bluetoothAdapter = bluetoothManager.adapter
        return if (bluetoothAdapter != null) {
            bluetoothAdapter.isEnabled
        } else {
            AppLog.e(TAG, "Bluetooth Not Supported")
            RemoteLog[context]!!.addDebugLog("$TAG:Bluetooth Not Supported::")
            false
        }
    }

    /**
     * Checks if Location is Enabled or Not
     */
    private fun isLocationEnable(): Boolean {
        val lm = context.getSystemService(Context.LOCATION_SERVICE) as LocationManager
        return try {
            lm.isProviderEnabled(LocationManager.GPS_PROVIDER)
        } catch (ex: Exception) {
            AppLog.e(TAG, "isLocationEnable() Exception :$ex")
            RemoteLog[context]!!.addDebugLog("$TAG:isLocationEnable() Exception :$ex")
            false
        }
    }

    /**
     * Return the Current OS SDK Version
     */
    private fun getOsVersion(): Int {
        return Build.VERSION.SDK_INT
    }

    /**
     * Returns Device Manufacturer & Model Name/Number
     */
    private fun getDeviceName(): String? {
        val manufacturer = Build.MANUFACTURER
        val model = Build.MODEL
        return if (model.lowercase().startsWith(manufacturer.lowercase())) {
            capitalize(model)
        } else {
            capitalize(manufacturer).toString() + " " + model
        }
    }

    /**
     * Capitalize 1st Letter of String
     */
    private fun capitalize(s: String?): String {
        if (s == null || s.isEmpty()) {
            return ""
        }
        val first = s[0]
        return if (Character.isUpperCase(first)) {
            s
        } else {
            Character.toUpperCase(first).toString() + s.substring(1)
        }
    }

    /**
     * Request User to Enable Bluetooth
     */
    private fun enableBluetooth(context: Activity, requestCode: Int): Boolean {
        Log.i(TAG, "enableBluetooth()")

        val bluetoothManager =
            context.getSystemService(Context.BLUETOOTH_SERVICE) as BluetoothManager
        val bluetoothAdapter = bluetoothManager.adapter
        return if (bluetoothAdapter != null) {
            if (!bluetoothAdapter.isEnabled) {
                val enableBtIntent = Intent(BluetoothAdapter.ACTION_REQUEST_ENABLE)
                context.startActivityForResult(enableBtIntent, requestCode)
                false
            } else {
                true
            }
        } else {
            Toast.makeText(context, "Bluetooth Not Supported", Toast.LENGTH_SHORT).show()
            false
        }
    }

    /**
     * Disable Bluetooth
     */
    private fun disableBluetooth(): Boolean {
        Log.i(TAG, "disableBluetooth()")

        val bluetoothManager =
            context.getSystemService(Context.BLUETOOTH_SERVICE) as BluetoothManager
        val bluetoothAdapter = bluetoothManager.adapter
        bluetoothAdapter?.disable()
        return false
    }

    /**
     * Checks if Bluetooth Permission is Allowed or Not for Android 12 & Above
     */
    private fun isBluetoothPermissionAllowed(): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            Log.i(TAG, "isBluetoothPermissionAllowed() Yes")

            return hasPermission(
                arrayOf(
                    Manifest.permission.BLUETOOTH_SCAN,
                    Manifest.permission.BLUETOOTH_CONNECT,
                    Manifest.permission.BLUETOOTH_ADVERTISE
                )
            )
        }
        Log.i(TAG, "isBluetoothPermissionAllowed() No")
        return false
    }

    /**
     * Checks if Location Permission is Allowed or Not
     */
    private fun isLocationPermissionAllowed(): Boolean {
        Log.i(TAG, "isLocationPermissionAllowed()")

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M && Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
            return hasPermission(
                arrayOf(
                    Manifest.permission.ACCESS_FINE_LOCATION
                )
            )
        }
        return hasPermission(
            arrayOf()
        )
    }

    /**
     * Checks if Given Permissions (input as array) are Allowed or Not
     */
    private fun hasPermission(permissions: Array<String>?): Boolean {
        Log.i(TAG, "hasPermission()")

        if (permissions != null) {
            for (permission in permissions) {
                if (ActivityCompat.checkSelfPermission(
                        context, permission
                    ) != PackageManager.PERMISSION_GRANTED
                ) return false
            }
        }
        return true
    }

    /**
     * Request User to Turn On Location
     */
    private fun enableLocation(context: Activity, locationReqCode: Int) {
        Log.i(TAG, "enableLocation()")

        val intent = Intent(
            Settings.ACTION_LOCATION_SOURCE_SETTINGS
        )
        context.startActivityForResult(intent, locationReqCode)
    }

    /**
     * Checks if BLE Regarding All the Requirements Are Satisfied or Not
     */
    private fun isBleScanConditionSatisfy(): Boolean {
        Log.i(TAG, "isBleScanConditionsSatisfy()")

        var isBleScanConditionSatisfy = true
        if (!isBLeSupported()) {
            AppLog.e(TAG, "isBLeSupport : false")
            RemoteLog[context]!!.addDebugLog("$TAG:isBLeSupport : false")
            isBleScanConditionSatisfy = false
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            if (!isBluetoothPermissionAllowed()) {
                AppLog.e(TAG, "isBluetoothPermissionGranted() : false")
                RemoteLog[context]!!.addDebugLog("$TAG:isBluetoothPermissionGranted() : false")
                isBleScanConditionSatisfy = false
                return false
            }
        } else {
            if (!isLocationPermissionAllowed()) {
                AppLog.e(TAG, "isLocationPermissionGranted() : false")
                RemoteLog[context]!!.addDebugLog("$TAG:isLocationPermissionGranted() : false")
                isBleScanConditionSatisfy = false
                return false
            }
        }
        // Location services only need to be on below Android 12. From 12 we scan with BLUETOOTH_SCAN
        // which doesnt require location permissions.
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S && !isLocationEnable()) {
            AppLog.e(TAG, "isLocationEnable : false")
            RemoteLog[context]!!.addDebugLog("$TAG:isLocationEnable : false")
            isBleScanConditionSatisfy = false
            enableLocation(context, LOCATION_ENABLE_REQ_CODE)
            return false
        }
        if (!isBluetoothEnable()) {
            AppLog.e(TAG, "isBluetoothEnable : false")
            RemoteLog[context]!!.addDebugLog("$TAG:isBluetoothEnable : false")
            isBleScanConditionSatisfy = false
            enableBluetooth(context, REQUEST_ENABLE_BT)
            return false
        }
        return isBleScanConditionSatisfy
    }

    fun onResult(requestCode: Int, status: Boolean) {
        Log.i(TAG, "onResult()")

        when {
            !status -> {
                when (requestCode) {
                    LOCATION_PERMISSION_REQ_CODE -> {
                        errorText = "Location permission is not granted"
                        noRights = true
                    }
                    BLE_PERMISSION_REQ_CODE_12 -> {
                        errorText = "BLE permissions are not granted"
                        noRights = true
                    }
                    LOCATION_ENABLE_REQ_CODE -> {
                        errorText = "Location is not enabled"
                        noRights = true
                    }
                    REQUEST_ENABLE_BT -> {
                        errorText = "Bluetooth is not enabled"
                        noRights = true
                    }
                }
                val bleRes = BleOuterClass.Ble.newBuilder()
                val startResult = BleOuterClass.BleStartResult.newBuilder()
                startResult.success = false
                if (noRights) {
                    startResult.errorReason = BleOuterClass.BleError.RIGHTS_MISSING
                } else {
                    startResult.errorReason = BleOuterClass.BleError.UNKNOWN_ERROR
                }
                startResult.errorMessage = errorText
                bleRes.startResult = startResult.build()
                sendResponse(bleRes)
            }
            else -> {
                startService(context = context)
            }
        }
    }
}

