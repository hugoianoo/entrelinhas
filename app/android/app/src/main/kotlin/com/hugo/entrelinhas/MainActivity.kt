package com.hugo.entrelinhas

import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.view.WindowManager.LayoutParams
import androidx.activity.result.contract.ActivityResultContracts
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.MessageDigest
import kotlin.concurrent.thread

// FragmentActivity: exigida pela janela de digital do Android.
class MainActivity : FlutterFragmentActivity() {
    private var resposta: MethodChannel.Result? = null
    private var destino = ""

    // A própria pessoa escolhe o lugar (Google Drive, por exemplo). O app só enxerga este arquivo.
    private val criar = registerForActivityResult(ActivityResultContracts.CreateDocument("application/octet-stream")) { uri ->
        val r = resposta
        resposta = null
        if (uri == null) {
            r?.success(null)
        } else {
            try {
                contentResolver.takePersistableUriPermission(
                    uri, Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION)
                r?.success(uri.toString())
            } catch (e: Exception) {
                r?.error("lugar", e.message, null)
            }
        }
    }

    private val escolher = registerForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        val r = resposta
        resposta = null
        if (uri == null) r?.success(null)
        else if (r != null) fora(r) {
            contentResolver.openInputStream(uri)!!.use { de -> File(destino).outputStream().use { de.copyTo(it) } }
            destino
        }
    }

    /** Trabalho pesado fora da tela; a resposta volta para ela. */
    private fun fora(r: MethodChannel.Result, f: () -> String) {
        thread {
            try {
                val v = f()
                runOnUiThread { r.success(v) }
            } catch (e: Exception) {
                runOnUiThread { r.error("copia", e.message, null) }
            }
        }
    }

    private fun gravar(onde: Uri, arquivo: File): String {
        contentResolver.openOutputStream(onde, "wt")!!.use { para -> arquivo.inputStream().use { it.copyTo(para) } }
        val sha = MessageDigest.getInstance("SHA-256")
        contentResolver.openInputStream(onde)!!.use {
            val b = ByteArray(1 shl 16)
            while (true) {
                val n = it.read(b)
                if (n < 0) break
                sha.update(b, 0, n)
            }
        }
        return sha.digest().joinToString("") { "%02x".format(it) }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        // Sem print da tela e sem prévia do diário na lista de apps abertos.
        window.setFlags(LayoutParams.FLAG_SECURE, LayoutParams.FLAG_SECURE)
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "entrelinhas/tela").setMethodCallHandler { c, r ->
            when (c.method) {
                "acesa" -> {
                    if (c.arguments == true) window.addFlags(LayoutParams.FLAG_KEEP_SCREEN_ON)
                    else window.clearFlags(LayoutParams.FLAG_KEEP_SCREEN_ON)
                    r.success(null)
                }
                "criarCopia" -> {
                    resposta?.success(null)
                    resposta = r
                    criar.launch(c.arguments as String)
                }
                "escolherCopia" -> {
                    resposta?.success(null)
                    resposta = r
                    destino = c.arguments as String
                    escolher.launch(arrayOf("*/*"))
                }
                "gravarCopia" -> fora(r) { gravar(Uri.parse(c.argument<String>("onde")), File(c.argument<String>("arquivo")!!)) }
                else -> r.notImplemented()
            }
        }
    }
}
