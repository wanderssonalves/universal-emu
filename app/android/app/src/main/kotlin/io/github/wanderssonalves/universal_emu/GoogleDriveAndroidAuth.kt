package io.github.wanderssonalves.universal_emu

import android.app.Activity
import androidx.activity.ComponentActivity
import androidx.activity.result.ActivityResult
import androidx.activity.result.ActivityResultLauncher
import androidx.activity.result.IntentSenderRequest
import com.google.android.gms.auth.api.identity.AuthorizationRequest
import com.google.android.gms.auth.api.identity.AuthorizationResult
import com.google.android.gms.auth.api.identity.Identity
import com.google.android.gms.common.ConnectionResult
import com.google.android.gms.common.GoogleApiAvailability
import com.google.android.gms.common.api.Scope
import io.flutter.plugin.common.MethodChannel

/**
 * Native Android Google Drive OAuth2 authorization using Google Identity Services (GIS)
 * [Identity.getAuthorizationClient]. Eliminates deprecated Custom URI Scheme flows on Android.
 */
class GoogleDriveAndroidAuth(
    private val activity: ComponentActivity,
    private val intentSenderLauncher: ActivityResultLauncher<IntentSenderRequest>,
) {
    companion object {
        private const val DRIVE_FILE_SCOPE = "https://www.googleapis.com/auth/drive.file"
    }

    private var pendingResult: MethodChannel.Result? = null

    fun authorize(interactive: Boolean, result: MethodChannel.Result) {
        val playServicesStatus =
            GoogleApiAvailability.getInstance().isGooglePlayServicesAvailable(activity)
        if (playServicesStatus != ConnectionResult.SUCCESS) {
            result.error(
                "PLAY_SERVICES_UNAVAILABLE",
                "Google Play Services unavailable on this device.",
                null,
            )
            return
        }

        val request = AuthorizationRequest.Builder()
            .setRequestedScopes(listOf(Scope(DRIVE_FILE_SCOPE)))
            .build()

        Identity.getAuthorizationClient(activity)
            .authorize(request)
            .addOnSuccessListener { authorizationResult ->
                if (authorizationResult.hasResolution()) {
                    if (!interactive) {
                        result.error(
                            "RESOLUTION_REQUIRED",
                            "Interactive sign-in required.",
                            null,
                        )
                        return@addOnSuccessListener
                    }

                    val pendingIntent = authorizationResult.pendingIntent
                    if (pendingIntent == null) {
                        result.error(
                            "GIS_AUTH_FAILED",
                            "Missing resolution PendingIntent from Google Play Services.",
                            null,
                        )
                        return@addOnSuccessListener
                    }

                    pendingResult?.error(
                        "CANCELLED",
                        "Superseded by a new Google Drive authorization request.",
                        null,
                    )
                    pendingResult = result
                    try {
                        val senderRequest =
                            IntentSenderRequest.Builder(pendingIntent.intentSender).build()
                        intentSenderLauncher.launch(senderRequest)
                    } catch (e: Exception) {
                        pendingResult = null
                        result.error(
                            "GIS_AUTH_FAILED",
                            e.message ?: "Failed to launch Google Drive consent UI.",
                            null,
                        )
                    }
                } else {
                    deliverAuthorizationResult(authorizationResult, result)
                }
            }
            .addOnFailureListener { e ->
                result.error(
                    "GIS_AUTH_FAILED",
                    e.message ?: "Google Drive authorization failed",
                    null,
                )
            }
    }

    fun handleIntentSenderResult(activityResult: ActivityResult) {
        val callback = pendingResult ?: return
        pendingResult = null

        if (activityResult.resultCode != Activity.RESULT_OK || activityResult.data == null) {
            callback.error("CANCELLED", "User cancelled Google Drive sign-in.", null)
            return
        }

        try {
            val authorizationResult = Identity.getAuthorizationClient(activity)
                .getAuthorizationResultFromIntent(activityResult.data)
            deliverAuthorizationResult(authorizationResult, callback)
        } catch (e: Exception) {
            callback.error(
                "GIS_AUTH_FAILED",
                e.message ?: "Google Drive authorization failed",
                null,
            )
        }
    }

    fun dispose() {
        pendingResult?.error(
            "CANCELLED",
            "Activity destroyed before Google Drive authorization completed.",
            null,
        )
        pendingResult = null
    }

    private fun deliverAuthorizationResult(
        authorizationResult: AuthorizationResult,
        callback: MethodChannel.Result,
    ) {
        val accessToken = authorizationResult.accessToken
        val grantedScopes = authorizationResult.grantedScopes.toList()
        val accountEmail = authorizationResult.toGoogleSignInAccount()?.email

        if (accessToken.isNullOrBlank()) {
            callback.error(
                "NO_ACCESS_TOKEN",
                "Google Drive authorization returned no access token.",
                null,
            )
            return
        }

        callback.success(
            mapOf(
                "accessToken" to accessToken,
                "grantedScopes" to grantedScopes,
                "accountEmail" to accountEmail,
            ),
        )
    }
}
