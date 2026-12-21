package org.inkcommons.inputs

import android.app.Activity
import android.content.Intent
import android.os.Bundle
import android.widget.Toast
import java.time.Instant
import java.time.ZoneOffset
import java.time.format.DateTimeFormatter

/** One user-initiated export, kept in memory while the system picker is open. */
internal object PendingInkExport {
    var document: String? = null
}

class InkExportActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (PendingInkExport.document == null) { finish(); return }
        if (savedInstanceState == null) {
            try {
                startActivityForResult(Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                    addCategory(Intent.CATEGORY_OPENABLE)
                    type = "application/inkml+xml"
                    val timestamp = DateTimeFormatter.ofPattern("yyyyMMdd'T'HHmmss'Z'").withZone(ZoneOffset.UTC).format(Instant.now())
                    putExtra(Intent.EXTRA_TITLE, "handwriting-$timestamp.inkml")
                    putExtra(Intent.EXTRA_LOCAL_ONLY, true)
                }, 1)
            } catch (_: Exception) {
                PendingInkExport.document = null
                Toast.makeText(this, "Could not open the file picker", Toast.LENGTH_LONG).show()
                finish()
            }
        }
    }

    @Deprecated("The platform result API is used to avoid an extra dependency")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        val xml = PendingInkExport.document
        PendingInkExport.document = null
        if (requestCode == 1 && resultCode == RESULT_OK && data?.data != null && xml != null) {
            try {
                val stream = contentResolver.openOutputStream(data.data!!, "wt") ?: error("No output stream")
                stream.bufferedWriter(Charsets.UTF_8).use { it.write(xml) }
                Toast.makeText(this, "InkML exported", Toast.LENGTH_SHORT).show()
            } catch (_: Exception) {
                Toast.makeText(this, "InkML export failed", Toast.LENGTH_LONG).show()
            }
        }
        finish()
    }

    override fun onDestroy() {
        if (!isChangingConfigurations) PendingInkExport.document = null
        super.onDestroy()
    }
}
