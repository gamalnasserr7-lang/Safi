package com.safi.safi_app

import android.app.Activity
import android.app.KeyguardManager
import android.content.Context
import android.content.Intent
import android.hardware.biometrics.BiometricManager
import android.hardware.biometrics.BiometricPrompt
import android.os.Build
import android.os.CancellationSignal
import android.provider.Settings
import android.view.WindowManager
import androidx.annotation.RequiresApi
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * قفل الخزنة: قفل شاشة الهاتف نفسه، مش كلمة مرور جوه التطبيق.
 *
 * الطلب: مفيش كلمة مرور خاصة بالتطبيق، ومفيش كود استرجاع، ومفيش بريد ولا
 * سيرفر. اللي بيفتح الخزنة هو قفل الشاشة (رقم/نمط/كلمة) أو البصمة عن طريق
 * النظام نفسه، فالخزنة بتتفتح بنفس الحاجة اللي بتفتح بيها التليفون.
 *
 * مفيش تشفير ملفات ولا CryptoObject: الملفات جوّه مساحة التطبيق الخاصة
 * (filesDir/vault) وخلاص. يعني أي حد يعرف رقم قفل التليفون يقدر يفتح
 * الخزنة، وده مكتوب للمستخدم جوّه الخزنة بالحرف.
 *
 * - أندرويد ١١ (API 30) وأعلى: BiometricPrompt من النظام بـ
 *   BIOMETRIC_WEAK | DEVICE_CREDENTIAL، فالبصمة والوش ورقم/نمط الشاشة
 *   كلهم شغالين في نفس النافذة. مش بنمرر CryptoObject (مفيش تشفير)، ومش
 *   بنمرر setNegativeButtonText (النظام بيرمي IllegalArgumentException لو
 *   اتجمع مع DEVICE_CREDENTIAL، وبيعمل زرار إلغاء بنفسه).
 * - أندرويد ١٠ (API 29) وأقل: BiometricPrompt بتاع النظام مابيعرفش يجمع
 *   الاتنين دول، فبنستخدم KeyguardManager.createConfirmDeviceCredentialIntent
 *   اللي بيعرض شاشة قفل الجهاز الرسمية. نفس الطريقة اللي صفحة الأدمن
 *   بتستخدمها من زمان، وبتشتغل على minSdk 24.
 *
 * الحارس: أي شاشة نظام بنفتحها بسبب التطبيق (قفل الشاشة، منتقي مجلد، شاشة
 * إذن التثبيت) بتوقف الـActivity، والرجوع منها مش خروج من التطبيق. فبنعلّم
 * externalInProgress قبل ما نفتحها، والقفل التلقائي بيتخطاها. من غير كده
 * الخزنة كانت هتقفل وهي بتتفتح وترجع تطلب القفل تاني في حلقة.
 */
class VaultLock(
    private val activity: Activity,
    messenger: BinaryMessenger,
) {
    private val channel = MethodChannel(messenger, "safi/vaultlock")

    private var pending: MethodChannel.Result? = null
    private var prompt: BiometricPrompt? = null

    /// نافذة البصمة مفتوحة دلوقتي. بتفرّق بين «البرومبت هو اللي وقّف
    /// النشاط» و«المستخدم راح لتطبيق تاني»، وبتشيل الطلب المعلّق لو ضاع
    /// ردّه (النشاط اتقفل والنافذة اتلغت من غير callback).
    private var promptActive: Boolean = false

    /// وقت آخر طلب فتح. الطلب المعلّق الأقدم من ده بيتشال ويتبدّل بدل ما
    /// يخلّي زرار الخزنة ميّت للأبد.
    private var pendingSince: Long = 0L
    private val credentialRequestCode = 4421

    /// شاشة نظام مفتوحة بسببنا: الرجوع منها مش خروج من التطبيق.
    var externalInProgress: Boolean = false
        private set

    fun register() {
        channel.setMethodCallHandler { call, result -> handle(call, result) }
    }

    /// بينادى عليه قبل أي شاشة نظام بنفتحها بسبب التطبيق (منتقي مجلد،
    /// شاشة إذن التثبيت). القفل التلقائي بيتخطاها لحد ما المستخدم يرجع.
    fun markExternal() {
        externalInProgress = true
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "deviceSecure" -> {
                val secure = deviceSecure()
                PlayTraceNative.mark("VAULT_DEVICE", mapOf("secure" to (if (secure) "1" else "0")))
                result.success(secure)
            }
            "unlock" -> authenticate(result)
            "setSecure" -> {
                val secure = call.argument<Boolean>("secure") ?: false
                applySecure(secure)
                result.success(true)
            }
            "openSecuritySettings" -> result.success(openSecuritySettings())
            else -> result.notImplemented()
        }
    }

    private fun deviceSecure(): Boolean {
        val keyguard = activity.getSystemService(Context.KEYGUARD_SERVICE) as? KeyguardManager
            ?: return false
        return keyguard.isDeviceSecure
    }

    /// فتح الخزنة: شاشة قفل الجهاز أو البصمة.
    private fun authenticate(result: MethodChannel.Result) {
        val waiting = pending
        if (waiting != null) {
            val age = System.currentTimeMillis() - pendingSince
            if (promptActive && age < STALE_PENDING_MS) {
                // طلب شغّال فعلًا: مفيش اتنين في نفس الوقت.
                result.success(false)
                return
            }
            // طلب ضايع من محاولة قديمة (النافذة اتلغت من غير رد): بنقفله
            // وبنكمّل، بدل ما كل دوسة ترجع فشل صامت.
            finish(false)
        }
        val keyguard = activity.getSystemService(Context.KEYGUARD_SERVICE) as? KeyguardManager
        if (keyguard == null || !keyguard.isDeviceSecure) {
            // مفيش قفل على الجهاز: الخزنة ماتفتحش من غير قفل.
            PlayTraceNative.mark("VAULT_NO_DEVICE_LOCK")
            result.success(false)
            return
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            showPrompt(result)
            return
        }
        val intent = try {
            keyguard.createConfirmDeviceCredentialIntent(
                "\u0627\u0644\u062e\u0632\u0646\u0629",
                "\u0627\u0641\u062a\u062d \u0627\u0644\u062e\u0632\u0646\u0629 \u0628\u0642\u0641\u0644 \u0627\u0644\u0647\u0627\u062a\u0641",
            )
        } catch (t: Throwable) {
            null
        }
        if (intent == null) {
            result.success(false)
            return
        }
        pending = result
        pendingSince = System.currentTimeMillis()
        externalInProgress = true
        try {
            activity.startActivityForResult(intent, credentialRequestCode)
        } catch (t: Throwable) {
            pending = null
            externalInProgress = false
            result.success(false)
        }
    }

    /// أندرويد ١١ وأعلى: نافذة النظام بتحتوي البصمة والوش ورقم/نمط الشاشة.
    @RequiresApi(Build.VERSION_CODES.R)
    private fun showPrompt(result: MethodChannel.Result) {
        pending = result
        pendingSince = System.currentTimeMillis()
        // نافذة النظام بتوقّف النشاط: من غير العلم ده القفل التلقائي كان
        // بيقفل الخزنة وهي بتتفتح، فالدوسة تبان كأنها مابتفتحش.
        externalInProgress = true
        promptActive = true
        val callback = object : BiometricPrompt.AuthenticationCallback() {
            override fun onAuthenticationSucceeded(
                authResult: BiometricPrompt.AuthenticationResult,
            ) {
                finish(true)
            }

            override fun onAuthenticationError(errorCode: Int, errString: CharSequence) {
                PlayTraceNative.mark(
                    "VAULT_PROMPT_ERROR",
                    mapOf("code" to errorCode.toString(), "msg" to errString.toString().take(120)),
                )
                finish(false)
            }

            override fun onAuthenticationFailed() {
                // بصمة مش متطابقة: النافذة بتفضل مفتوحة، والمستخدم بيجرّب تاني.
            }
        }
        try {
            val allowed = BiometricManager.Authenticators.BIOMETRIC_WEAK or
                BiometricManager.Authenticators.DEVICE_CREDENTIAL
            val built = BiometricPrompt.Builder(activity)
                .setTitle("\u0627\u0644\u062e\u0632\u0646\u0629")
                .setSubtitle(
                    "\u0627\u0641\u062a\u062d \u0628\u0642\u0641\u0644 \u0627\u0644\u0647\u0627\u062a\u0641 \u0623\u0648 \u0627\u0644\u0628\u0635\u0645\u0629",
                )
                .setAllowedAuthenticators(allowed)
                .build()
            prompt = built
            built.authenticate(CancellationSignal(), activity.mainExecutor, callback)
        } catch (t: Throwable) {
            // النافذة مارضيتش تفتح (جهاز بيقفل بالبصمة بس، أو نشاط مش
            // جاهز): بنسجّل السبب وبنروح لشاشة قفل الجهاز بدل ما الدوسة
            // تبقى فاضية. الاتنين بيفتحوا بنفس قفل الجهاز.
            PlayTraceNative.mark(
                "VAULT_PROMPT_FAIL",
                mapOf("err" to (t.javaClass.simpleName + ": " + (t.message ?: "")).take(200)),
            )
            // الطلب بيفضل معلّق: شاشة قفل الجهاز هي اللي هترد عليه من
            // onActivityResult. finish(false) هنا كانت بتقفل الطلب قبل ما
            // الشاشة تفتح، فالرد كان بيضيع والدوسة تبان كأنها فشلت.
            prompt = null
            promptActive = false
            authenticateWithKeyguard()
        }
    }

    /// شاشة قفل الجهاز الرسمية: نفس اللي بتستخدمها الأجهزة الأقدم.
    private fun authenticateWithKeyguard() {
        val keyguard = activity.getSystemService(Context.KEYGUARD_SERVICE) as? KeyguardManager
        val intent = if (keyguard == null) {
            null
        } else {
            try {
                keyguard.createConfirmDeviceCredentialIntent(
                    "\u0627\u0644\u062e\u0632\u0646\u0629",
                    "\u0627\u0641\u062a\u062d \u0627\u0644\u062e\u0632\u0646\u0629 \u0628\u0642\u0641\u0644 \u0627\u0644\u0647\u0627\u062a\u0641",
                )
            } catch (_: Throwable) {
                null
            }
        }
        if (intent == null) {
            // مفيش شاشة قفل نقدر نفتحها: الطلب المعلّق بيتقفل بفشل، وإلا
            // الواجهة تفضل مستنية للأبد.
            finish(false)
            return
        }
        PlayTraceNative.mark("VAULT_KEYGUARD_FALLBACK")
        externalInProgress = true
        try {
            activity.startActivityForResult(intent, credentialRequestCode)
        } catch (_: Throwable) {
            // الشاشة مارضيتش تفتح: هنا بس بنقول فشل.
            externalInProgress = false
            finish(false)
        }
    }

    private fun finish(ok: Boolean) {
        PlayTraceNative.mark("VAULT_PROMPT_RESULT", mapOf("ok" to (if (ok) "1" else "0")))
        val waiting = pending
        pending = null
        pendingSince = 0L
        prompt = null
        promptActive = false
        externalInProgress = false
        waiting?.success(ok)
    }

    /// منع لقط الشاشة وتصويرها وهي في الخزنة (ومعاينة الريسنت).
    private fun applySecure(secure: Boolean) {
        try {
            if (secure) {
                activity.window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
            } else {
                activity.window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
            }
        } catch (t: Throwable) {
            // مفيش نافذة (النشاط اتقفل): مفيش حاجة تتغير.
        }
    }

    /// شاشة قفل الشاشة في إعدادات الهاتف: فيه بدائل لو الشاشة مش موجودة.
    private fun openSecuritySettings(): Boolean {
        val candidates = listOf(
            Intent(Settings.ACTION_SECURITY_SETTINGS),
            Intent(Settings.ACTION_SETTINGS),
        )
        for (intent in candidates) {
            try {
                externalInProgress = true
                activity.startActivity(intent)
                return true
            } catch (t: Throwable) {
                // الشاشة مش موجودة: بنجرّب اللي بعدها.
            }
        }
        externalInProgress = false
        return false
    }

    companion object {
        /** أقصى عمر لطلب فتح معلّق قبل ما يتحسب ضايع. */
        private const val STALE_PENDING_MS = 45_000L
    }

    fun onActivityResult(requestCode: Int, resultCode: Int): Boolean {
        if (requestCode != credentialRequestCode) return false
        finish(resultCode == Activity.RESULT_OK)
        return true
    }

    /// رجعنا للتطبيق: الحارس بيتشال هنا، بعد نتيجة الشاشة وقبل أي قفل.
    /// الطلب المعلّق مابنقفلوش هنا: onActivityResult ممكن يوصل بعد onResume
    /// على بعض الأجهزة، وساعتها كنا هنقفل فتحة شاشة القفل بنفسنا.
    fun onResume() {
        externalInProgress = false
    }

    /// التطبيق راح للخلفية فعلاً (مش شاشة نظام بسببنا): الخزنة تتقفل.
    fun onStop() {
        if (externalInProgress) return
        channel.invokeMethod("autoLock", null)
    }
}
