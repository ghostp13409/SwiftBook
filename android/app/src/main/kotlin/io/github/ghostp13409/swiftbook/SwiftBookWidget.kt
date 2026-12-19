package io.github.ghostp13409.swiftbook

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.content.res.ColorStateList
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.PorterDuff
import android.graphics.PorterDuffXfermode
import android.graphics.RectF
import android.os.Build
import android.view.KeyEvent
import android.widget.RemoteViews
import androidx.core.content.ContextCompat
import es.antonborri.home_widget.HomeWidgetProvider
import java.io.File

/** Large widget: cover, chapter, whole-book progress and every control. */
class SwiftBookWidget : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        for (id in appWidgetIds) {
            appWidgetManager.updateAppWidget(id, WidgetRender.render(context, widgetData, large = true))
        }
    }
}

/** Small widget: cover, progress, skip back, play and skip forward. */
class SwiftBookWidgetSmall : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        for (id in appWidgetIds) {
            appWidgetManager.updateAppWidget(id, WidgetRender.render(context, widgetData, large = false))
        }
    }
}

internal object WidgetRender {
    private const val COVER_PX = 320

    fun render(context: Context, data: SharedPreferences, large: Boolean): RemoteViews {
        val views = RemoteViews(context.packageName, if (large) R.layout.widget_large else R.layout.widget_small)
        val hasBook = data.getBoolean("sb_has_book", false)
        val playing = data.getBoolean("sb_playing", false)
        val (accent, onAccent) = colours(context, data)

        // Cover, or the app icon on the accent colour.
        views.setImageViewBitmap(R.id.w_cover, cover(context, data.getString("sb_cover", "") ?: "", accent, large))

        if (large) {
            views.setTextViewText(R.id.w_title, data.getString("sb_title", "SwiftBook"))
            views.setTextViewText(R.id.w_chapter, data.getString("sb_chapter", "Pick a book to start listening"))
            views.setTextViewText(R.id.w_elapsed, data.getString("sb_elapsed", ""))
            views.setTextViewText(R.id.w_left, data.getString("sb_left", ""))
            views.setOnClickPendingIntent(R.id.w_prev, media(context, KeyEvent.KEYCODE_MEDIA_PREVIOUS))
            views.setOnClickPendingIntent(R.id.w_next, media(context, KeyEvent.KEYCODE_MEDIA_NEXT))
            views.setOnClickPendingIntent(R.id.w_open, open(context))
        } else {
            views.setOnClickPendingIntent(R.id.w_cover, open(context))
        }

        views.setProgressBar(R.id.w_progress, 1000, data.getInt("sb_progress", 0), false)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            views.setColorStateList(R.id.w_progress, "setProgressTintList", ColorStateList.valueOf(accent))
        }

        views.setTextViewText(R.id.w_back_n, data.getInt("sb_skip_back", 30).toString())
        views.setTextViewText(R.id.w_fwd_n, data.getInt("sb_skip_forward", 30).toString())
        views.setInt(R.id.w_play_bg, "setColorFilter", accent)
        views.setImageViewResource(R.id.w_play_icon, if (playing) R.drawable.ic_w_pause else R.drawable.ic_w_play)
        views.setInt(R.id.w_play_icon, "setColorFilter", onAccent)

        views.setOnClickPendingIntent(R.id.w_back, media(context, KeyEvent.KEYCODE_MEDIA_REWIND))
        views.setOnClickPendingIntent(R.id.w_fwd, media(context, KeyEvent.KEYCODE_MEDIA_FAST_FORWARD))
        // With no book loaded, play opens the app so the user can pick one.
        views.setOnClickPendingIntent(
            R.id.w_play,
            if (hasBook) media(context, KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE) else open(context),
        )
        return views
    }

    /** Accent and the colour drawn on it: the app's own, or the wallpaper's (Android 12+). */
    private fun colours(context: Context, data: SharedPreferences): Pair<Int, Int> {
        if (data.getBoolean("sb_system_accent", false) && Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val night = (context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) ==
                Configuration.UI_MODE_NIGHT_YES
            val accent = ContextCompat.getColor(
                context,
                if (night) android.R.color.system_accent1_200 else android.R.color.system_accent1_600,
            )
            val on = ContextCompat.getColor(
                context,
                if (night) android.R.color.system_accent1_800 else android.R.color.system_accent1_0,
            )
            return accent to on
        }
        val accent = readColour(data, "sb_accent", 0xFFF2994A.toInt())
        val on = readColour(data, "sb_on_accent", 0xFF111317.toInt())
        return accent to on
    }

    // home_widget stores Dart ints as Long when they do not fit in an Int.
    private fun readColour(data: SharedPreferences, key: String, fallback: Int): Int =
        when (val v = data.all[key]) {
            is Int -> v
            is Long -> v.toInt()
            else -> fallback
        }

    private fun cover(context: Context, path: String, accent: Int, large: Boolean): Bitmap {
        val radius = if (large) 0.18f else 0.12f
        val file = if (path.isNotEmpty()) File(path) else null
        val decoded = file?.takeIf { it.isFile }?.let { decode(it) }
        val out = Bitmap.createBitmap(COVER_PX, COVER_PX, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(out)
        val paint = Paint(Paint.ANTI_ALIAS_FLAG)
        val rect = RectF(0f, 0f, COVER_PX.toFloat(), COVER_PX.toFloat())
        val r = COVER_PX * radius
        if (decoded != null) {
            canvas.drawRoundRect(rect, r, r, paint)
            paint.xfermode = PorterDuffXfermode(PorterDuff.Mode.SRC_IN)
            // Centre-crop into the square.
            val side = minOf(decoded.width, decoded.height)
            val src = android.graphics.Rect(
                (decoded.width - side) / 2, (decoded.height - side) / 2,
                (decoded.width + side) / 2, (decoded.height + side) / 2,
            )
            canvas.drawBitmap(decoded, src, rect, paint)
            decoded.recycle()
        } else {
            paint.color = accent
            canvas.drawRoundRect(rect, r, r, paint)
            ContextCompat.getDrawable(context, R.drawable.ic_launcher_monochrome)?.let {
                it.setBounds(0, 0, COVER_PX, COVER_PX)
                it.draw(canvas)
            }
        }
        return out
    }

    private fun decode(file: File): Bitmap? = try {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(file.path, bounds)
        var sample = 1
        while (bounds.outWidth / (sample * 2) >= COVER_PX && bounds.outHeight / (sample * 2) >= COVER_PX) sample *= 2
        BitmapFactory.decodeFile(file.path, BitmapFactory.Options().apply { inSampleSize = sample })
    } catch (_: Throwable) {
        null
    }

    /** A media key sent to the playback service; starts it if the app is not running. */
    private fun media(context: Context, keyCode: Int): PendingIntent {
        val intent = Intent(Intent.ACTION_MEDIA_BUTTON)
            .setComponent(ComponentName(context, "com.ryanheise.audioservice.MediaButtonReceiver"))
            .putExtra(Intent.EXTRA_KEY_EVENT, KeyEvent(KeyEvent.ACTION_DOWN, keyCode))
        return PendingIntent.getBroadcast(
            context, keyCode, intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun open(context: Context): PendingIntent {
        val intent = Intent(context, MainActivity::class.java)
            .setFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        return PendingIntent.getActivity(
            context, 1, intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }
}
