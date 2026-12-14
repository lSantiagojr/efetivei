package br.com.efetivei.app

import io.flutter.embedding.android.FlutterActivity

import android.content.Intent
import androidx.core.content.FileProvider
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    private val assistants = mapOf(
        "ChatGPT" to "com.openai.chatgpt",
        "Gemini" to "com.google.android.apps.bard",
        "Claude" to "com.anthropic.claude"
    )

    private fun sendIntent(target: String, mime: String = "application/pdf") =
        Intent(Intent.ACTION_SEND).apply {
            type = mime
            setPackage(target)
        }

    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        MethodChannel(engine.dartExecutor.binaryMessenger, "efetivei/plans")
            .setMethodCallHandler { call, result ->
                if (call.method != "share") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val bytes = call.arguments as? ByteArray
                if (bytes == null || bytes.isEmpty() || bytes.size > 256 * 1024) {
                    result.error("invalid", null, null)
                    return@setMethodCallHandler
                }
                Thread {
                    try {
                        val dir = File(cacheDir, "cronogramas").apply { mkdirs() }
                        val cutoff = System.currentTimeMillis() - 86400000L
                        dir.listFiles()?.filter { it.lastModified() < cutoff }?.forEach { it.delete() }
                        val file = File.createTempFile("cronograma-", ".json", dir)
                        file.writeBytes(bytes)
                        val uri = FileProvider.getUriForFile(this, "$packageName.edital", file)
                        val share = Intent(Intent.ACTION_SEND).apply {
                            type = "application/json"
                            putExtra(Intent.EXTRA_STREAM, uri)
                            clipData = android.content.ClipData.newRawUri(file.name, uri)
                            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        }
                        runOnUiThread {
                            try {
                                startActivity(Intent.createChooser(share, "Compartilhar cronograma"))
                                result.success(null)
                            } catch (_: Exception) {
                                result.error("unavailable", null, null)
                            }
                        }
                    } catch (_: Exception) {
                        result.error("file", null, null)
                    }
                }.start()
            }
        MethodChannel(engine.dartExecutor.binaryMessenger, "efetivei/assistants")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "list" -> result.success(assistants.filterValues {
                        sendIntent(it).resolveActivity(packageManager) != null
                    }.keys.toList())
                    "share" -> {
                        val target = assistants[call.argument<String>("app")]
                        val bytes = call.argument<ByteArray>("pdf")
                        val prompt = call.argument<String>("prompt")
                        if (target == null || prompt == null) {
                            result.error("invalid", null, null)
                            return@setMethodCallHandler
                        }
                        if (bytes == null) {
                            // Só texto: usado pelo cronograma.
                            val intent = sendIntent(target, "text/plain").apply {
                                putExtra(Intent.EXTRA_TEXT, prompt)
                            }
                            try {
                                startActivity(intent)
                                result.success(null)
                            } catch (_: Exception) {
                                result.error("unavailable", null, null)
                            }
                            return@setMethodCallHandler
                        }
                        Thread {
                            try {
                                val dir = File(cacheDir, "edital").apply { mkdirs() }
                                val pdf = File.createTempFile("edital", ".pdf", dir)
                                pdf.writeBytes(bytes)
                                val uri = FileProvider.getUriForFile(
                                    this, "$packageName.edital", pdf
                                )
                                val intent = sendIntent(target).apply {
                                    putExtra(Intent.EXTRA_STREAM, uri)
                                    putExtra(Intent.EXTRA_TEXT, prompt)
                                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                }
                                runOnUiThread {
                                    try {
                                        startActivity(intent)
                                        result.success(null)
                                    } catch (_: Exception) {
                                        result.error("unavailable", null, null)
                                    }
                                }
                            } catch (_: Exception) {
                                result.error("file", null, null)
                            }
                        }.start()
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
