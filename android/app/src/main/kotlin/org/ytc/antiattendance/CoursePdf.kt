package org.ytc.antiattendance

import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.pdf.PdfRenderer
import android.os.ParcelFileDescriptor
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec
import java.io.ByteArrayOutputStream
import java.io.File
import kotlin.math.min
import kotlin.math.roundToInt

/** Render one page at a time. No path or content URI is accepted from Dart. */
class CoursePdf : FlutterPlugin {
    private lateinit var channel: MethodChannel
    private val documents = mutableMapOf<Int, PdfRenderer>()
    private var next = 0
    private var detached = false

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        val messenger = binding.binaryMessenger
        val cache = binding.applicationContext.cacheDir
        channel = MethodChannel(messenger, "antiattendance/course_pdf",
            StandardMethodCodec.INSTANCE, messenger.makeBackgroundTaskQueue())
        channel.setMethodCallHandler { call, result ->
            synchronized(documents) {
                try {
                    check(!detached)
                    val id = call.argument<Int>("id")
                    when (call.method) {
                        "open" -> {
                            val bytes = requireNotNull(call.argument<ByteArray>("bytes"))
                            require(bytes.size in 5..(24 * 1024 * 1024))
                            val pdf = open(cache, bytes)
                            val key = ++next
                            documents[key] = pdf
                            result.success(mapOf("id" to key, "count" to pdf.pageCount))
                        }
                        "render" -> {
                            val pdf = requireNotNull(documents[id])
                            val index = requireNotNull(call.argument<Int>("page"))
                            require(index in 0 until pdf.pageCount)
                            result.success(pdf.openPage(index).use { page ->
                                val scale = min(1600.0 / page.width, 2200.0 / page.height)
                                val bitmap = Bitmap.createBitmap(
                                    (page.width * scale).roundToInt().coerceAtLeast(1),
                                    (page.height * scale).roundToInt().coerceAtLeast(1),
                                    Bitmap.Config.ARGB_8888)
                                try {
                                    bitmap.eraseColor(Color.WHITE)
                                    page.render(bitmap, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                                    val output = ByteArrayOutputStream()
                                    check(bitmap.compress(Bitmap.CompressFormat.PNG, 100, output))
                                    output.toByteArray()
                                } finally {
                                    bitmap.recycle()
                                }
                            })
                        }
                        "close" -> {
                            documents.remove(id)?.close()
                            result.success(null)
                        }
                        else -> result.notImplemented()
                    }
                } catch (_: Exception) {
                    result.error("PDF", "Cannot read course PDF", null)
                }
            }
        }
    }

    private fun open(cache: File, bytes: ByteArray): PdfRenderer {
        val file = File.createTempFile("course-", ".pdf", cache)
        val fd = ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_WRITE)
        try {
            // Unlink before writing any private content. Only the descriptor survives.
            check(file.delete())
            ParcelFileDescriptor.AutoCloseOutputStream(
                ParcelFileDescriptor.dup(fd.fileDescriptor)).use { it.write(bytes) }
            android.system.Os.lseek(fd.fileDescriptor, 0L, android.system.OsConstants.SEEK_SET)
            return PdfRenderer(fd)
        } catch (e: Exception) {
            fd.close()
            throw e
        }
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
        synchronized(documents) {
            detached = true
            documents.values.forEach { it.close() }
            documents.clear()
        }
    }
}
