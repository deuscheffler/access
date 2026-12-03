package com.omegatelecom.omega_access

import android.content.Intent
import android.net.Uri
import android.os.Build
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

/** Proveedor propio para compartir las imágenes de los pases con WhatsApp. */
class OmegaFileProvider : FileProvider()

class MainActivity : FlutterActivity() {
    /** Canal para eventos que llegan desde WhatsApp u otra app. */
    private var entrada: MethodChannel? = null
    private var pendiente: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        entrada = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "omega/entrada")
            .also { canal ->
                canal.setMethodCallHandler { call, result ->
                    if (call.method == "pendiente") {
                        result.success(pendiente)
                        pendiente = null
                    } else {
                        result.notImplemented()
                    }
                }
            }
        pendiente = leerIntent(intent)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "omega/whatsapp")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "instalado" -> {
                        val paquete = call.argument<String>("paquete") ?: "com.whatsapp"
                        val ok = try {
                            packageManager.getPackageInfo(paquete, 0)
                            true
                        } catch (e: Exception) {
                            false
                        }
                        result.success(ok)
                    }
                    "enviar" -> {
                        try {
                            val numero = call.argument<String>("numero") ?: ""
                            val rutas = call.argument<List<String>>("archivos") ?: emptyList()
                            val texto = call.argument<String>("texto") ?: ""
                            val paquete = call.argument<String>("paquete") ?: "com.whatsapp"
                            val uris = ArrayList<Uri>()
                            for (ruta in rutas) {
                                uris.add(
                                    FileProvider.getUriForFile(
                                        this, "$packageName.omegafiles", File(ruta)
                                    )
                                )
                            }
                            val intent = if (uris.size == 1) {
                                Intent(Intent.ACTION_SEND).apply {
                                    putExtra(Intent.EXTRA_STREAM, uris[0])
                                }
                            } else {
                                Intent(Intent.ACTION_SEND_MULTIPLE).apply {
                                    putParcelableArrayListExtra(Intent.EXTRA_STREAM, uris)
                                }
                            }
                            intent.type = "image/png"
                            intent.setPackage(paquete)
                            intent.putExtra("jid", "$numero@s.whatsapp.net")
                            intent.putExtra(Intent.EXTRA_TEXT, texto)
                            intent.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                            startActivity(intent)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("ENVIO", e.message, null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val texto = leerIntent(intent) ?: return
        val canal = entrada
        if (canal != null) canal.invokeMethod("nuevo", texto) else pendiente = texto
    }

    /** Texto de un archivo abierto o compartido con la app, o de un mensaje. */
    private fun leerIntent(intent: Intent?): String? {
        if (intent == null) return null
        return try {
            when (intent.action) {
                Intent.ACTION_VIEW -> intent.data?.let { leerUri(it) }
                Intent.ACTION_SEND -> {
                    val uri: Uri? = if (Build.VERSION.SDK_INT >= 33) {
                        intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
                    } else {
                        @Suppress("DEPRECATION")
                        intent.getParcelableExtra(Intent.EXTRA_STREAM)
                    }
                    if (uri != null) leerUri(uri) else intent.getStringExtra(Intent.EXTRA_TEXT)
                }
                else -> null
            }
        } catch (e: Exception) {
            null
        }
    }

    private fun leerUri(uri: Uri): String? =
        contentResolver.openInputStream(uri)?.use { flujo ->
            val bytes = flujo.readBytes()
            if (bytes.size > 8_000_000) null else String(bytes, Charsets.UTF_8)
        }
}
