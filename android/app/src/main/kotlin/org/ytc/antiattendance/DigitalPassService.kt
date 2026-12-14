package org.ytc.antiattendance

import android.app.NotificationChannel
import android.app.NotificationManager
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.drawable.GradientDrawable
import android.nfc.cardemulation.HostApduService
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.view.Gravity
import android.view.WindowManager
import android.widget.TextView
import androidx.core.app.NotificationCompat

class DigitalPassService : HostApduService() {
    private val handler = Handler(Looper.getMainLooper())
    private var sheet: TextView? = null
    private var presented = false
    private val hide = Runnable {
        sheet?.let { runCatching { requireNotNull(applicationContext.getSystemService(WindowManager::class.java)).removeView(it) } }
        sheet = null
        requireNotNull(applicationContext.getSystemService(NotificationManager::class.java)).cancel(4781)
    }

    override fun processCommandApdu(commandApdu: ByteArray?, extras: Bundle?): ByteArray {
        if (PassQueue.armed || commandApdu == null || commandApdu.size < 4) return PassQueue.response(commandApdu)
        val number = QuickPass.read(this) ?: return byteArrayOf(0x69, 0x85.toByte())
        if (!presented) {
            presented = true
            handler.post { runCatching { showFeedback() } }
        }
        return PassQueue.encode(number)
    }

    private fun showFeedback() {
        handler.removeCallbacks(hide)
        hide.run()
        val message = getString(R.string.quick_pass_sent)
        if (android.os.Build.VERSION.SDK_INT >= 26 && Settings.canDrawOverlays(this)) {
            val density = resources.displayMetrics.density
            val view = TextView(applicationContext).apply {
                text = message
                textSize = 17f
                setTextColor(Color.WHITE)
                gravity = Gravity.CENTER
                background = GradientDrawable().apply {
                    cornerRadius = 28 * density
                    setColor(Color.rgb(18, 36, 36))
                    setStroke((2 * density).toInt(), Color.rgb(0, 171, 169))
                }
                val inset = (24 * density).toInt()
                setPadding(inset, inset, inset, inset)
                elevation = 8 * density
            }
            val params = WindowManager.LayoutParams(
                (resources.displayMetrics.widthPixels * .9).toInt(), WindowManager.LayoutParams.WRAP_CONTENT,
                WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
                WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE,
                PixelFormat.TRANSLUCENT
            ).apply { gravity = Gravity.BOTTOM or Gravity.CENTER_HORIZONTAL; y = (32 * density).toInt() }
            requireNotNull(applicationContext.getSystemService(WindowManager::class.java)).addView(view, params)
            sheet = view
            view.translationY = 48 * density
            view.animate().translationY(0f).setDuration(180).start()
        } else {
            val manager = requireNotNull(applicationContext.getSystemService(NotificationManager::class.java))
            val channel = "quick_pass"
            if (android.os.Build.VERSION.SDK_INT >= 26) {
                manager.createNotificationChannel(NotificationChannel(channel, "NFC", NotificationManager.IMPORTANCE_HIGH))
            }
            manager.notify(4781, NotificationCompat.Builder(this, channel)
                .setSmallIcon(R.drawable.nfc_pass_widget_icon).setContentTitle(message)
                .setPriority(NotificationCompat.PRIORITY_HIGH).setTimeoutAfter(2200).build())
        }
        handler.postDelayed(hide, 2200)
    }

    override fun onDeactivated(reason: Int) {
        presented = false
        PassQueue.deactivate()
    }

}
