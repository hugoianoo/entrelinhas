package com.hugo.entrelinhas

import android.os.Bundle
import android.view.WindowManager.LayoutParams
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// FragmentActivity: exigida pela janela de digital do Android.
class MainActivity : FlutterFragmentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        // Sem print da tela e sem prévia do diário na lista de apps abertos.
        window.setFlags(LayoutParams.FLAG_SECURE, LayoutParams.FLAG_SECURE)
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "entrelinhas/tela").setMethodCallHandler { c, r ->
            if (c.method == "acesa") {
                if (c.arguments == true) window.addFlags(LayoutParams.FLAG_KEEP_SCREEN_ON)
                else window.clearFlags(LayoutParams.FLAG_KEEP_SCREEN_ON)
                r.success(null)
            } else {
                r.notImplemented()
            }
        }
    }
}
