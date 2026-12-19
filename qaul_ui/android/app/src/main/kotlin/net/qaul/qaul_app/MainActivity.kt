package net.qaul.qaul_app

import android.Manifest
import android.content.ClipData
import android.content.ClipboardManager
import android.content.ContentValues
import android.content.DialogInterface
import android.content.Intent
import android.content.pm.PackageManager
import android.media.MediaScannerConnection
import android.os.Environment
import android.provider.MediaStore
import android.webkit.MimeTypeMap
import java.io.File

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

import net.qaul.ble.AppLog
import net.qaul.ble.core.BleWrapperClass
import net.qaul.libqaul.*

import android.os.Build
import android.os.Bundle

import com.google.android.material.dialog.MaterialAlertDialogBuilder

import androidx.annotation.NonNull
import androidx.annotation.RequiresApi
import androidx.appcompat.app.AppCompatActivity
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider

class MainActivity : FlutterActivity() {
    private val CHANNEL = "libqaul"
    private val ATTACHMENT_CLIPBOARD_CHANNEL = "qaul/attachment_clipboard"
    private val ATTACHMENT_SAVER_CHANNEL = "qaul/attachment_saver"
    private var bleWrapperClass: BleWrapperClass? = null
    private var flutterEngine: FlutterEngine? = null

    companion object {
        const val LOCATION_PERMISSION_REQ_CODE = 111
        const val LOCATION_ENABLE_REQ_CODE = 112
        const val REQUEST_ENABLE_BT = 113
        const val BLE_PERMISSION_REQ_CODE_12 = 114
        const val NOTIFICATION_PERMISSION_REQ_CODE = 115
        const val STORAGE_PERMISSION_REQ_CODE = 116

        lateinit var permissionHandler: PermissionHandler
        private var libqaulStarted = false
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        permissionHandler = PermissionHandler(this)
        if (!PreferenceManager.hasShownLocationPermissionDialog(this)) {
            showLocationPermissionDialog()
        } else {
            // Permissions dialog was already shown in a previous session;
            // request notification permission if needed, then start the service
            requestNotificationPermissionThenStartService()
        }
    }

    // Root back backgrounds the app: finishing would discard the flutter engine while the node keeps running.
    override fun popSystemNavigator(): Boolean = moveTaskToBack(true)

    override fun configureFlutterEngine(@NonNull FlutterEngine: FlutterEngine) {
        super.configureFlutterEngine(FlutterEngine)
        this.flutterEngine = FlutterEngine

        // load libqaul
        libqaulLoad()

        //initialize BleModule initialize -- must be before startLibqaul()
        bleWrapperClass = BleWrapperClass(context = this)

        // setup message channel between flutter and android
        MethodChannel(
                FlutterEngine.dartExecutor.binaryMessenger, CHANNEL
        ).setMethodCallHandler { call, result ->
            when {
                // utility methods
                call.method == "isBackgroundExecutionEnabled" -> {
                    result.success(PreferenceManager.isBackgroundServiceEnabled(this))
                }

                call.method == "enableBackgroundExecution" -> {
                    if (!PreferenceManager.isBackgroundServiceEnabled(this)) {
                        startBackgroundService()
                        PreferenceManager.setBackgroundServiceEnabled(this, true)
                    }
                    result.success(true)
                }

                call.method == "disableBackgroundExecution" -> {
                    if (PreferenceManager.isBackgroundServiceEnabled(this)) {
                        stopBackgroundService()
                        PreferenceManager.setBackgroundServiceEnabled(this, false)
                    }
                    result.success(true)
                }

                // libqaul adapter methods
                call.method == "getPlatformVersion" -> {
                    val res = getSystemVersion()
                    result.success(res)
                }

                call.method == "loadlibrary" -> {
                    libqaulLoad()
                    result.success(true)
                }

                call.method == "hello" -> {
                    val res = getHello()
                    result.success(res)
                }

                call.method == "start" -> {
                    startLibqaul()
                    result.success(true)
                }

                call.method == "initialized" -> {
                    val res = initializedLibqaul()
                    result.success(res)
                }

                call.method == "sendcounter" -> {
                    val res = getSendCounter()
                    result.success(res)
                }

                call.method == "receivequeue" -> {
                    val res = getReceiveCounter()
                    result.success(res)
                }

                call.method == "sendRpcMessage" -> {
                    // get argument
                    val message = call.argument<ByteArray>("message")
                    val bytes = message ?: byteArrayOf()
                    // send it to libqaul
                    sendRpcMessage(bytes)
                    result.success(true)
                }

                call.method == "receiveRpcMessage" -> {
                    val res = receiveRpcMessage()
                    result.success(res)
                }

                else -> result.notImplemented()
            }
        }

        MethodChannel(
                FlutterEngine.dartExecutor.binaryMessenger, ATTACHMENT_CLIPBOARD_CHANNEL
        ).setMethodCallHandler { call, result ->
            if (call.method != "copyFile") {
                result.notImplemented()
                return@setMethodCallHandler
            }

            val path = call.argument<String>("path")
            val name = call.argument<String>("name")
            if (path.isNullOrBlank() || name.isNullOrBlank()) {
                result.error("invalid_arguments", "A file path and name are required", null)
                return@setMethodCallHandler
            }

            val file = File(path)
            if (!file.isFile) {
                result.error("file_not_found", "The attachment is no longer available", null)
                return@setMethodCallHandler
            }

            val uri = FileProvider.getUriForFile(
                    this,
                    "${applicationContext.packageName}.attachmentprovider",
                    file
            )
            val clipboard = getSystemService(CLIPBOARD_SERVICE) as ClipboardManager
            clipboard.setPrimaryClip(ClipData.newUri(contentResolver, name, uri))
            result.success(null)
        }

        MethodChannel(
                FlutterEngine.dartExecutor.binaryMessenger, ATTACHMENT_SAVER_CHANNEL
        ).setMethodCallHandler { call, result ->
            if (call.method != "saveFile") {
                result.notImplemented()
                return@setMethodCallHandler
            }

            val path = call.argument<String>("path")
            val name = call.argument<String>("name")?.let { File(it).name }
            val kind = call.argument<String>("kind") ?: "file"
            if (path.isNullOrBlank() || name.isNullOrBlank()) {
                result.error("invalid_arguments", "A file path and name are required", null)
                return@setMethodCallHandler
            }

            // Copying a large video can take a while; keep it off the UI thread.
            Thread {
                val error = saveAttachment(File(path), name, kind)
                runOnUiThread {
                    if (error == null) {
                        result.success("saved")
                    } else {
                        result.error(error.first, error.second, null)
                    }
                }
            }.start()
        }
    }

    /**
     * Saves [file] as [name] (already reduced to a bare file name in Dart) into the media
     * collection for [kind], or Downloads. Returns an error code and message, or null.
     */
    private fun saveAttachment(file: File, name: String, kind: String): Pair<String, String>? {
        if (!file.isFile) return Pair("file_not_found", "The attachment is no longer available")

        val extension = MimeTypeMap.getFileExtensionFromUrl(name).lowercase()
        val mimeType = MimeTypeMap.getSingleton().getMimeTypeFromExtension(extension)
                ?: "application/octet-stream"

        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
            if (ContextCompat.checkSelfPermission(this, Manifest.permission.WRITE_EXTERNAL_STORAGE)
                    != PackageManager.PERMISSION_GRANTED) {
                return Pair("storage_permission_denied", "Storage access is required to save attachments")
            }
            val downloads = Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS)
            if (!downloads.exists() && !downloads.mkdirs()) {
                return Pair("save_failed", "Could not create the Downloads directory")
            }
            return try {
                val destination = availableDestination(downloads, name)
                file.copyTo(destination, overwrite = false)
                MediaScannerConnection.scanFile(this, arrayOf(destination.path), arrayOf(mimeType), null)
                null
            } catch (error: Exception) {
                Pair("save_failed", "Could not save the attachment: ${error.message}")
            }
        }

        val (collection, directory) = when (kind) {
            "image" -> Pair(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, Environment.DIRECTORY_PICTURES)
            "video" -> Pair(MediaStore.Video.Media.EXTERNAL_CONTENT_URI, Environment.DIRECTORY_MOVIES)
            "audio" -> Pair(MediaStore.Audio.Media.EXTERNAL_CONTENT_URI, Environment.DIRECTORY_MUSIC)
            else -> Pair(MediaStore.Downloads.EXTERNAL_CONTENT_URI, Environment.DIRECTORY_DOWNLOADS)
        }
        val values = ContentValues().apply {
            put(MediaStore.MediaColumns.DISPLAY_NAME, name)
            put(MediaStore.MediaColumns.MIME_TYPE, mimeType)
            put(MediaStore.MediaColumns.RELATIVE_PATH, "$directory/qaul")
            put(MediaStore.MediaColumns.IS_PENDING, 1)
        }
        val uri = contentResolver.insert(collection, values)
                ?: return Pair("save_failed", "Could not create the saved attachment")

        return try {
            contentResolver.openOutputStream(uri).use { output ->
                requireNotNull(output)
                file.inputStream().use { input -> input.copyTo(output) }
            }
            values.clear()
            values.put(MediaStore.MediaColumns.IS_PENDING, 0)
            contentResolver.update(uri, values, null, null)
            null
        } catch (error: Exception) {
            contentResolver.delete(uri, null, null)
            Pair("save_failed", "Could not save the attachment: ${error.message}")
        }
    }

    /** "name.ext", then "name (1).ext", ... so an existing download is never overwritten. */
    private fun availableDestination(directory: File, name: String): File {
        val base = name.substringBeforeLast('.', name)
        val extension = if (name.contains('.')) "." + name.substringAfterLast('.') else ""
        var candidate = File(directory, name)
        var index = 1
        while (candidate.exists()) {
            candidate = File(directory, "$base ($index)$extension")
            index++
        }
        return candidate
    }

    /**
     * FIELD-TEST: ask for background location once foreground location is in place
     */
    override fun onResume() {
        super.onResume()
        permissionHandler.requestBackgroundLocationIfNeeded()
    }

    private fun requestNotificationPermissionThenStartService() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
            ActivityCompat.requestPermissions(this, arrayOf(Manifest.permission.POST_NOTIFICATIONS), NOTIFICATION_PERMISSION_REQ_CODE)
        } else {
            // Permission already granted or not needed (pre-Android 13)
            requestLegacyStoragePermissionIfNeeded()
            if (PreferenceManager.isBackgroundServiceEnabled(this)) {
                startBackgroundService()
            }
        }
    }

    /**
     * WRITE_EXTERNAL_STORAGE, for API 26-28 only.
     *
     * SessionLogger mirrors its field-test logs into public Downloads so a participant can send
     * them on without adb or any in-app action. On API 29+ that goes through MediaStore and needs
     * no permission at all; below 29 public storage is still a plain filesystem and does.
     *

     * Nothing is gated on the answer ,if it's declined, the mirror logs and skips, and the internal log (and the adb
     * pull path) is unaffected.
     */
    private fun requestLegacyStoragePermissionIfNeeded() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) return
        if (ContextCompat.checkSelfPermission(this, Manifest.permission.WRITE_EXTERNAL_STORAGE)
            == PackageManager.PERMISSION_GRANTED) return
        ActivityCompat.requestPermissions(
            this, arrayOf(Manifest.permission.WRITE_EXTERNAL_STORAGE), STORAGE_PERMISSION_REQ_CODE
        )
    }

    private fun startBackgroundService() {
        val serviceIntent = Intent(this, FlutterBackgroundService::class.java)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            startForegroundService(serviceIntent)
        } else {
            startService(serviceIntent)
        }
    }

    private fun stopBackgroundService() {
        val serviceIntent = Intent(this, FlutterBackgroundService::class.java)
        stopService(serviceIntent)
    }

    /// get android system version
    private fun getSystemVersion(): String {
        return "Android ${android.os.Build.VERSION.RELEASE}"
    }

    /// Load shared libqaul library
    /// this needs to be invoked before any other function
    private fun libqaulLoad() {
        loadLibqaul()
    }

    /// get dummy hello function from libqaul
    private fun getHello(): String {
        return hello()
    }

    /// start libqaul
    private fun startLibqaul() {
        // libqaul outlives the activity, and a second start in the same process aborts it.
        if (libqaulStarted) return
        libqaulStarted = true

        // get path to storage directory
        val storagePath = context.filesDir.absolutePath

        println("Initialize libqaul with storage path: $storagePath")

        // start libqaul
        start(storagePath)
    }

    /// check if libqaul has finished initializing
    private fun initializedLibqaul(): Boolean {
        return initialized()
    }

    /// get message send counter from libqaul
    private fun getSendCounter(): Int {
        return sendcounter()
    }

    /// get message receive counter from libqaul
    private fun getReceiveCounter(): Int {
        return receivequeue()
    }

    /// send an RPC message to libqaul
    private fun sendRpcMessage(message: ByteArray) {
        send(message)
    }

    /// receive an RPC message from libqaul
    private fun receiveRpcMessage(): ByteArray {
        return receive()
    }

    @RequiresApi(Build.VERSION_CODES.M)
    private fun showLocationPermissionDialog() {
        val builder: MaterialAlertDialogBuilder = MaterialAlertDialogBuilder(context)
        builder.setTitle("Permissions")
        builder.setMessage("""
            This app uses Bluetooth Low Energy to find and connect with nearby devices, and runs in the background to ensure you receive messages and notifications even when the app is not in the foreground.

            Up to Android 11, this app requires location permissions in order to use Bluetooth Low Energy.

            These permissions are only used to communicate via Bluetooth Low Energy, no location data is used by this app. However, other devices might use the Bluetooth Low Energy beacons to detect your location.

            You will see a persistent notification while the app is running in the background. You can manage these permissions in the Android settings.
        """.trimIndent())
        builder.setPositiveButton(
                "OK"
        ) { dialog: DialogInterface, _: Int ->
            dialog.dismiss()
            PreferenceManager.markLocationPermissionDialogAsShown(this)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                permissionHandler.requestBLEPermission()
            } else {
                permissionHandler.requestLocationPermission()
            }
            // Notification permission will be requested after BLE/location result in onRequestPermissionsResult
        }
        builder.setCancelable(false)
        builder.show()
    }

    override fun onRequestPermissionsResult(
            requestCode: Int,
            permissions: Array<out String>,
            grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        permissionHandler.onRequestPermissionsResult(requestCode, permissions, grantResults)

        if (requestCode == LOCATION_PERMISSION_REQ_CODE) {
            AppLog.e(
                    "MainActivity", "REQ CODED -  " + requestCode + "  Size  " + grantResults.size
            )
            if (grantResults.isNotEmpty()) {
                for (grantResult in grantResults) {
                    if (grantResult == PackageManager.PERMISSION_DENIED) {
                        AppLog.e("MainActivity", "grantResults- IF $grantResult")
                        bleWrapperClass?.onResult(requestCode = requestCode, status = false)
                        break
                    }
                }
                bleWrapperClass?.onResult(requestCode = requestCode, status = true)
            }
            // Chain: request notification permission after location permission
            requestNotificationPermissionThenStartService()
        } else if (requestCode == BLE_PERMISSION_REQ_CODE_12) {
            AppLog.e(
                    "MainActivity", "REQ CODED -  " + requestCode + "  Size  " + grantResults.size
            )
            if (grantResults.isNotEmpty()) {
                for (grantResult in grantResults) {
                    if (grantResult == PackageManager.PERMISSION_DENIED) {
                        AppLog.e("MainActivity", "grantResults- IF $grantResult")
                        bleWrapperClass?.onResult(requestCode = requestCode, status = false)
                        break
                    }
                }
                bleWrapperClass?.onResult(requestCode = requestCode, status = true)
            }
            // Chain: request notification permission after BLE permission
            requestNotificationPermissionThenStartService()
        } else if (requestCode == NOTIFICATION_PERMISSION_REQ_CODE) {
            // Notification permission resolved; start the background service
            if (PreferenceManager.isBackgroundServiceEnabled(this)) {
                startBackgroundService()
            }
        }
    }

    /**
     * This Method Will Be Called When User Accept/Decline Asked to Turn On
     * Bluetooth and/or Location(GPS) From BLEModule
     * After Response It Will Send User's Response to BLEModule
     */
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        AppLog.e(
                "MainActivity", "onActivityResult requestCode=$requestCode | resultCode=$resultCode"
        )
        if (requestCode == LOCATION_ENABLE_REQ_CODE) {
            if (resultCode == RESULT_OK) {
                AppLog.e("MainActivity", "Location Yes")
                bleWrapperClass?.onResult(requestCode = requestCode, status = true)
            } else {
                AppLog.e("MainActivity", "Location No")
                bleWrapperClass?.onResult(requestCode = requestCode, status = false)
            }
        } else if (requestCode == REQUEST_ENABLE_BT) {
            if (resultCode == RESULT_OK) {
                AppLog.e("MainActivity", "BT Yes")
                bleWrapperClass?.onResult(requestCode = requestCode, status = true)
            } else {
                AppLog.e("MainActivity", "BT No")
                bleWrapperClass?.onResult(requestCode = requestCode, status = false)
            }
        }
    }
}
