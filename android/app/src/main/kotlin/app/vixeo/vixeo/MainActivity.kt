package app.vixeo.vixeo

import android.Manifest
import android.app.UiModeManager
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.net.Uri
import android.os.Build
import android.provider.ContactsContract
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    /** « Retrouver mes amis »: the answer to give once the person answered the permission. */
    private var contactsResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // « Retrouver mes amis » (lib/features/social/find_friends.dart): the addresses and numbers
        // of the contacts, hashed by the app before they are sent; never the names.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app.vixeo/contacts")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "request" -> requestContacts(result)
                    "read" -> readContacts(result)
                    "openSettings" -> result.success(openAppSettings())
                    else -> result.notImplemented()
                }
            }

        // Tells Flutter whether it runs on Android TV / Google TV (DeviceInfo.isTv).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app.vixeo/device")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isTv" -> result.success(isTv())
                    else -> result.notImplemented()
                }
            }

        // Updates without a store (lib/features/updates/apk_installer.dart).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app.vixeo/updates")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "canInstall" -> result.success(canInstallPackages())
                    "openInstallSettings" -> result.success(openInstallSettings())
                    "install" -> {
                        val path = call.argument<String>("path")
                        if (path == null) result.error("bad_args", "path missing", null)
                        else result.success(install(File(path)))
                    }
                    else -> result.notImplemented()
                }
            }

        // « Partager » (lib/core/share.dart): Android's share sheet.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app.vixeo/share")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "share" -> {
                        val text = call.argument<String>("text")
                        if (text == null) result.error("bad_args", "text missing", null)
                        else result.success(share(text, call.argument<String>("subject")))
                    }
                    // « Partager en image » (lib/features/network/share_image.dart).
                    "shareImage" -> {
                        val path = call.argument<String>("path")
                        if (path == null) result.error("bad_args", "path missing", null)
                        else result.success(shareImage(File(path), call.argument<String>("text")))
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun hasContacts(): Boolean =
        ContextCompat.checkSelfPermission(this, Manifest.permission.READ_CONTACTS) == PackageManager.PERMISSION_GRANTED

    /** Asks to read the contacts: "granted", "denied" or "permanentlyDenied" (« Ne plus demander »). */
    private fun requestContacts(result: MethodChannel.Result) {
        if (hasContacts()) {
            result.success("granted")
            return
        }
        if (contactsResult != null) {
            result.error("busy", "Already asking", null)
            return
        }
        contactsResult = result
        ActivityCompat.requestPermissions(this, arrayOf(Manifest.permission.READ_CONTACTS), CONTACTS_REQUEST)
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != CONTACTS_REQUEST) return
        val result = contactsResult ?: return
        contactsResult = null
        result.success(
            when {
                grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED -> "granted"
                ActivityCompat.shouldShowRequestPermissionRationale(this, Manifest.permission.READ_CONTACTS) -> "denied"
                else -> "permanentlyDenied"
            }
        )
    }

    /** The numbers (as written, and in E.164 when Android knows it) and addresses of the contacts. */
    private fun readContacts(result: MethodChannel.Result) {
        if (!hasContacts()) {
            result.error("denied", "READ_CONTACTS not granted", null)
            return
        }
        Thread {
            val phones = LinkedHashSet<String>()
            val emails = LinkedHashSet<String>()
            try {
                contentResolver.query(
                    ContactsContract.CommonDataKinds.Phone.CONTENT_URI,
                    arrayOf(
                        ContactsContract.CommonDataKinds.Phone.NUMBER,
                        ContactsContract.CommonDataKinds.Phone.NORMALIZED_NUMBER,
                    ),
                    null,
                    null,
                    null,
                )?.use { cursor ->
                    while (cursor.moveToNext()) {
                        cursor.getString(0)?.let { phones.add(it) }
                        cursor.getString(1)?.let { phones.add(it) }
                    }
                }
                contentResolver.query(
                    ContactsContract.CommonDataKinds.Email.CONTENT_URI,
                    arrayOf(ContactsContract.CommonDataKinds.Email.ADDRESS),
                    null,
                    null,
                    null,
                )?.use { cursor ->
                    while (cursor.moveToNext()) {
                        cursor.getString(0)?.let { emails.add(it) }
                    }
                }
                runOnUiThread { result.success(mapOf("phones" to phones.toList(), "emails" to emails.toList())) }
            } catch (e: Exception) {
                runOnUiThread { result.error("read_failed", e.message, null) }
            }
        }.start()
    }

    /** The app's page of Android's settings (permissions). */
    private fun openAppSettings(): Boolean =
        try {
            startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName")))
            true
        } catch (e: ActivityNotFoundException) {
            false
        }

    /** Opens Android's share sheet with a text (a profile's link). */
    private fun share(text: String, subject: String?): Boolean {
        val send = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, text)
        if (subject != null) send.putExtra(Intent.EXTRA_SUBJECT, subject)
        return try {
            startActivity(Intent.createChooser(send, null))
            true
        } catch (e: ActivityNotFoundException) {
            false
        }
    }

    /** Opens Android's share sheet with a PNG image of our cache (a review, a top 10, a year). */
    private fun shareImage(image: File, text: String?): Boolean {
        val shared = File(cacheDir, "shared").canonicalFile
        // Only the images « Partager en image » made.
        if (!image.canonicalFile.startsWith(shared) || !image.exists()) return false
        val uri = FileProvider.getUriForFile(this, "$packageName.updates", image)
        val send = Intent(Intent.ACTION_SEND)
            .setType("image/png")
            .putExtra(Intent.EXTRA_STREAM, uri)
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        if (text != null) send.putExtra(Intent.EXTRA_TEXT, text)
        return try {
            startActivity(Intent.createChooser(send, null).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION))
            true
        } catch (e: ActivityNotFoundException) {
            false
        }
    }

    private fun isTv(): Boolean {
        val uiMode = getSystemService(Context.UI_MODE_SERVICE) as UiModeManager
        return uiMode.currentModeType == Configuration.UI_MODE_TYPE_TELEVISION ||
            packageManager.hasSystemFeature(PackageManager.FEATURE_LEANBACK) ||
            !packageManager.hasSystemFeature(PackageManager.FEATURE_TOUCHSCREEN)
    }

    /** Android 8+: the person allows Vixeo to install apps once ("Installer des applis inconnues"). */
    private fun canInstallPackages(): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.O || packageManager.canRequestPackageInstalls()

    private fun openInstallSettings(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return false
        return try {
            startActivity(
                Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:$packageName"))
            )
            true
        } catch (e: ActivityNotFoundException) {
            false
        }
    }

    /** Opens Android's installer on a downloaded APK, which asks the person to confirm. */
    private fun install(apk: File): Boolean {
        val updates = File(cacheDir, "updates").canonicalFile
        // Only files of our own update folder.
        if (!apk.canonicalFile.startsWith(updates) || !apk.exists()) return false
        val uri = FileProvider.getUriForFile(this, "$packageName.updates", apk)
        val intent = Intent(Intent.ACTION_VIEW)
            .setDataAndType(uri, "application/vnd.android.package-archive")
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
        return try {
            startActivity(intent)
            true
        } catch (e: ActivityNotFoundException) {
            false
        }
    }

    private companion object {
        const val CONTACTS_REQUEST = 4201
    }
}
