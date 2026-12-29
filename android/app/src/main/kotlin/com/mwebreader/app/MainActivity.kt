package com.mwebreader.app

import android.webkit.CookieManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "mwebreader/cookies"
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "flush" -> result.success(flushCookies())
                else -> result.notImplemented()
            }
        }
    }

    /**
     * WebView Cookie 默认驻留内存、延迟批量写盘；webview_flutter 不会主动 flush。
     * 登录后很快退出或进程被杀时 Cookie 来不及持久化，导致下次启动掉登录。
     */
    private fun flushCookies(): Boolean {
        return try {
            val manager = CookieManager.getInstance()
            manager.setAcceptCookie(true)
            manager.flush()
            true
        } catch (e: Throwable) {
            false
        }
    }

    override fun onPause() {
        flushCookies()
        super.onPause()
    }

    override fun onStop() {
        flushCookies()
        super.onStop()
    }

    override fun onDestroy() {
        flushCookies()
        super.onDestroy()
    }
}
