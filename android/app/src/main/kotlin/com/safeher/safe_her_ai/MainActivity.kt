package com.safeher.safe_her_ai

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.provider.ContactsContract
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val CONTACTS_CHANNEL = "com.safeher.ai/contacts"
        private const val REQUEST_PICK_CONTACT = 1001
    }

    private var pendingContactResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            CONTACTS_CHANNEL
        ).setMethodCallHandler { call, result ->
            if (call.method == "pickContact") {
                if (pendingContactResult != null) {
                    result.error("BUSY", "Contact picker is already open.", null)
                    return@setMethodCallHandler
                }
                launchContactPicker(result)
            } else {
                result.notImplemented()
            }
        }
    }

    private fun launchContactPicker(result: MethodChannel.Result) {
        val intent = Intent(
            Intent.ACTION_PICK,
            ContactsContract.CommonDataKinds.Phone.CONTENT_URI
        )
        val contactsPackage = resolveContactsPackage(intent)
        if (contactsPackage != null) {
            intent.setPackage(contactsPackage)
        }

        pendingContactResult = result
        try {
            @Suppress("DEPRECATION")
            startActivityForResult(intent, REQUEST_PICK_CONTACT)
        } catch (e: ActivityNotFoundException) {
            pendingContactResult = null
            result.error("UNAVAILABLE", "Contacts app is not available on this device.", null)
        }
    }

    private fun resolveContactsPackage(intent: Intent): String? {
        val candidates = packageManager.queryIntentActivities(intent, 0)
        val preferred = listOf(
            "com.google.android.contacts",
            "com.android.contacts",
            "com.samsung.android.app.contacts",
            "com.miui.contacts"
        )
        for (pkg in preferred) {
            if (candidates.any { it.activityInfo.packageName == pkg }) {
                return pkg
            }
        }
        return candidates.firstOrNull {
            it.activityInfo.packageName.contains("contacts", ignoreCase = true)
        }?.activityInfo?.packageName
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)

        if (requestCode != REQUEST_PICK_CONTACT) return

        val callback = pendingContactResult ?: return
        pendingContactResult = null

        if (resultCode != Activity.RESULT_OK || data?.data == null) {
            callback.success(null)
            return
        }

        val contactUri = data.data!!
        val projection = arrayOf(
            ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME,
            ContactsContract.CommonDataKinds.Phone.NUMBER
        )

        try {
            contentResolver.query(contactUri, projection, null, null, null)?.use { cursor ->
                if (cursor.moveToFirst()) {
                    val nameIndex = cursor.getColumnIndex(
                        ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME
                    )
                    val numberIndex = cursor.getColumnIndex(
                        ContactsContract.CommonDataKinds.Phone.NUMBER
                    )
                    val name = if (nameIndex >= 0) cursor.getString(nameIndex) ?: "" else ""
                    val phone = if (numberIndex >= 0) cursor.getString(numberIndex) ?: "" else ""
                    callback.success(mapOf("name" to name, "phone" to phone))
                    return
                }
            }
            callback.success(null)
        } catch (e: Exception) {
            callback.error("QUERY_FAILED", e.message ?: "Failed to read selected contact.", null)
        }
    }
}
