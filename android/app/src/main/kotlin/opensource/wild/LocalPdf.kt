package opensource.wild

import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.pdf.PdfRenderer
import android.os.ParcelFileDescriptor
import io.flutter.plugin.common.MethodCall
import java.io.ByteArrayOutputStream
import java.io.File
import kotlin.math.max
import kotlin.math.roundToInt

// Called on the methods channel's background dispatcher. Limit simultaneous
// bitmap allocations when the strip reader requests several adjacent pages.
internal object LocalPdf {
    @Synchronized
    fun read(root: String, call: MethodCall): Map<String, Any> {
        val library = File(root, "local_epub").canonicalFile
        val name = requireNotNull(call.argument<String>("file"))
        val index = call.argument<Int>("page")
        val pattern = if (index == null) "[.]probe_[a-zA-Z0-9_]+" else "[0-9a-f]{64}/publication[.]epub"
        require(Regex(pattern).matches(name))
        val file = File(library, name)
        require(file.canonicalFile == file && file.length() in 1L..134217728L)
        ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY).use { fd ->
            PdfRenderer(fd).use { pdf ->
                require(pdf.pageCount in 1..10000)
                pdf.openPage(index ?: 0).use { page ->
                    val edge = if (index == null) 480 else 2560
                    require(page.width > 0 && page.height > 0)
                    val scale = edge.toDouble() / max(page.width, page.height)
                    val bitmap = Bitmap.createBitmap(
                        (page.width * scale).roundToInt().coerceAtLeast(1),
                        (page.height * scale).roundToInt().coerceAtLeast(1),
                        Bitmap.Config.ARGB_8888
                    )
                    try {
                        bitmap.eraseColor(Color.WHITE)
                        page.render(bitmap, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                        val output = ByteArrayOutputStream()
                        check(bitmap.compress(Bitmap.CompressFormat.JPEG, 92, output))
                        return mapOf("count" to pdf.pageCount, "image" to output.toByteArray())
                    } finally {
                        bitmap.recycle()
                    }
                }
            }
        }
    }
}
