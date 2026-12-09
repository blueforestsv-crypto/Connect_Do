package com.blueforest.connectdo

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.ContentResolver
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.webkit.MimeTypeMap
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import kotlin.concurrent.thread

class MainActivity : FlutterActivity() {
    private var incomingChannel: MethodChannel? = null

    // Lo que llegó de otra app y Flutter aún no recoge.
    private var pending: Map<String, Any>? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        incomingChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "connect_do/incoming",
        ).apply {
            setMethodCallHandler { call, result ->
                if (call.method == "take") {
                    result.success(pending)
                    pending = null
                } else {
                    result.notImplemented()
                }
            }
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        createNotificationChannel()
        // Al girar o restaurar no se repite lo que ya se atendio.
        if (savedInstanceState == null) receive(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        receive(intent)
    }

    // Enlaces de publicaciones y lo que se comparte desde otras apps
    // (lib/services/incoming_service.dart).
    private fun receive(intent: Intent?) {
        if (intent == null) return
        // Abierta desde "apps recientes": es el mismo intent de antes.
        if (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) return

        when (intent.action) {
            Intent.ACTION_VIEW -> intent.dataString?.let { deliver(mapOf("url" to it)) }
            Intent.ACTION_SEND -> {
                val type = intent.type ?: return
                if (type.startsWith("image/") || type.startsWith("video/")) {
                    @Suppress("DEPRECATION")
                    val uri = intent.getParcelableExtra<Uri>(Intent.EXTRA_STREAM)
                    if (uri != null) copy(uri, type)
                } else {
                    val text = intent.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString()
                    if (!text.isNullOrBlank()) deliver(mapOf("text" to text))
                }
            }
        }
    }

    private fun copy(uri: Uri, type: String) {
        // Solo archivos que otra app ofrece: nunca los privados de esta.
        val authority = uri.authority.orEmpty()
        if (uri.scheme != ContentResolver.SCHEME_CONTENT ||
            authority.substringAfterLast('@').startsWith(packageName)
        ) {
            deliver(mapOf("error" to true))
            return
        }
        thread {
            val data: Map<String, Any> = try {
                val mime = contentResolver.getType(uri) ?: type
                val extension =
                    MimeTypeMap.getSingleton().getExtensionFromMimeType(mime)
                        ?: if (mime.startsWith("video/")) "mp4" else "jpg"
                val folder = File(cacheDir, "compartido").apply {
                    deleteRecursively()
                    mkdirs()
                }
                val file = File(folder, "compartido.$extension")
                contentResolver.openInputStream(uri)!!.use { input ->
                    file.outputStream().use { output ->
                        val buffer = ByteArray(64 * 1024)
                        var total = 0L
                        while (true) {
                            val read = input.read(buffer)
                            if (read < 0) break
                            total += read
                            check(total <= MAX_BYTES)
                            output.write(buffer, 0, read)
                        }
                    }
                }
                mapOf("path" to file.path, "mime" to mime)
            } catch (_: Exception) {
                mapOf("error" to true)
            }
            runOnUiThread { deliver(data) }
        }
    }

    private fun deliver(data: Map<String, Any>) {
        pending = data
        incomingChannel?.invokeMethod("incoming", null)
    }

    // Canal de las notificaciones push. Debe coincidir con
    // ANDROID_CHANNEL_ID del servidor (app/services/push_service.py).
    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val channel = NotificationChannel(
            "connect_do_general",
            "Actividad de Connect Do",
            NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            description = "Mensajes, me gusta, comentarios, contactos y postulaciones"
        }
        getSystemService(NotificationManager::class.java)
            .createNotificationChannel(channel)
    }

    companion object {
        private const val MAX_BYTES = 100L * 1024 * 1024
    }
}
