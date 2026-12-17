package com.waterflow.business

import android.app.KeyguardManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.view.WindowManager
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    companion object {
        const val BILL_SHARE_CHANNEL = "waterapp/bill_share"
        const val ALARM_SCREEN_CHANNEL = "waterapp/alarm_screen"
        private val WHATSAPP_PACKAGES = listOf("com.whatsapp", "com.whatsapp.w4b")
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        handleAlarmIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        handleAlarmIntent(intent)
    }

    private fun handleAlarmIntent(intent: Intent?) {
        val action = intent?.action
        val payload = intent?.getStringExtra("payload")
        if (action == "SELECT_NOTIFICATION" && payload?.startsWith("order_alarm:") == true) {
            setShowOnLock(true)
        }
    }

    @Suppress("DEPRECATION")
    private fun setShowOnLock(on: Boolean) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(on)
            setTurnScreenOn(on)
        }
        val flags = WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
            WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON or
            WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
        if (on) {
            window.addFlags(flags)
        } else {
            window.clearFlags(flags)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        MethodChannel(messenger, BILL_SHARE_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "whatsAppApps" -> {
                    val installed = WHATSAPP_PACKAGES.filter { pkg ->
                        try {
                            packageManager.getPackageInfo(pkg, 0)
                            true
                        } catch (_: PackageManager.NameNotFoundException) {
                            false
                        }
                    }
                    result.success(installed)
                }

                "sendPdf" -> {
                    val path = call.argument<String>("path")
                    if (path.isNullOrBlank()) {
                        result.error("INVALID_ARG", "PDF file path is required", null)
                        return@setMethodCallHandler
                    }
                    val file = File(path)
                    if (!file.exists()) {
                        result.error("NOT_FOUND", "PDF file does not exist: $path", null)
                        return@setMethodCallHandler
                    }
                    val pkg = call.argument<String>("package")
                    val phone = call.argument<String>("phone")
                    try {
                        val uri: Uri = FileProvider.getUriForFile(
                            this,
                            "$packageName.billshare",
                            file
                        )
                        val intent = Intent(Intent.ACTION_SEND).apply {
                            type = "application/pdf"
                            putExtra(Intent.EXTRA_STREAM, uri)
                            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                            if (!pkg.isNullOrBlank()) {
                                setPackage(pkg)
                            }
                            if (!phone.isNullOrBlank()) {
                                val digits = phone.filter { it.isDigit() }
                                if (digits.isNotEmpty()) {
                                    putExtra("jid", "$digits@s.whatsapp.net")
                                }
                            }
                        }
                        startActivity(intent)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("SHARE_FAILED", e.message, null)
                    }
                }

                else -> result.notImplemented()
            }
        }

        MethodChannel(messenger, ALARM_SCREEN_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "showOnLock" -> {
                    val on = call.argument<Boolean>("on") ?: false
                    setShowOnLock(on)
                    result.success(true)
                }

                "unlock" -> {
                    val km = getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && km.isKeyguardLocked) {
                        km.requestDismissKeyguard(
                            this,
                            object : KeyguardManager.KeyguardDismissCallback() {
                                override fun onDismissSucceeded() = result.success(true)
                                override fun onDismissError() = result.success(false)
                                override fun onDismissCancelled() = result.success(false)
                            }
                        )
                    } else {
                        result.success(true)
                    }
                }

                else -> result.notImplemented()
            }
        }
    }
}
