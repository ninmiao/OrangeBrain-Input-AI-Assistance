// SPDX-License-Identifier: GPL-3.0-or-later
package com.osfans.trime.ai.android

import android.content.res.ColorStateList
import android.content.res.Configuration
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.ColorDrawable
import android.graphics.drawable.GradientDrawable
import android.graphics.drawable.RippleDrawable
import android.text.InputType
import android.view.Gravity
import android.view.View
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.widget.*
import androidx.activity.enableEdgeToEdge
import androidx.appcompat.app.AppCompatActivity
import androidx.core.view.ViewCompat
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import com.osfans.trime.R
import kotlin.math.roundToInt

/** Native grouped lists shared by the settings home and its detail screens. */
internal class SettingsPage(private val host: AppCompatActivity, title: String, home: Boolean = false, bar: Boolean = !home) {
    val dark = host.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK == Configuration.UI_MODE_NIGHT_YES
    private val canvas = if (dark) Color.BLACK else 0xfff2f2f7.toInt()
    private val surface = if (dark) 0xff1c1c1e.toInt() else Color.WHITE
    val ink = if (dark) 0xfff5f5f7.toInt() else 0xff19191d.toInt()
    val muted = if (dark) 0xffadadb5.toInt() else 0xff64646f.toInt()
    val accent = if (dark) 0xffffac61.toInt() else 0xffad4b09.toInt()
    private val divider = if (dark) 0xff38383c.toInt() else 0xffe5e5ea.toInt()
    private val body = column()
    private var group: LinearLayout? = null
    val root = column()
    private val scroll = ScrollView(host)
    private fun dp(value: Int) = (value * host.resources.displayMetrics.density).roundToInt()
    private fun column() = LinearLayout(host).apply { orientation = LinearLayout.VERTICAL }
    fun line() = LinearLayout(host).apply { gravity = Gravity.CENTER_VERTICAL }
    fun weight() = LinearLayout.LayoutParams(0, WRAP_CONTENT, 1f)
    fun shape(color: Int, radius: Int) = GradientDrawable().apply {
        setColor(color)
        cornerRadius = dp(radius).toFloat()
    }
    fun text(value: CharSequence, size: Float = 16f, color: Int = ink) = TextView(host).apply {
        text = value
        textSize = size
        setTextColor(color)
        includeFontPadding = false
    }

    init {
        root.setBackgroundColor(canvas)
        if (bar) {
            val top = FrameLayout(host)
            top.addView(text(title, 17f).apply {
                gravity = Gravity.CENTER
                setTypeface(typeface, Typeface.BOLD)
                setPadding(dp(52), dp(13), dp(52), dp(13))
            }, FrameLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT, Gravity.CENTER))
            top.addView(ImageButton(host).apply {
                setImageResource(R.drawable.ic_baseline_arrow_back_24)
                setColorFilter(accent)
                contentDescription = "返回"
                background = ripple()
                setOnClickListener { host.onBackPressedDispatcher.onBackPressed() }
            }, FrameLayout.LayoutParams(dp(48), dp(48), Gravity.START or Gravity.CENTER_VERTICAL))
            root.addView(top, MATCH_PARENT, WRAP_CONTENT)
        }
        val side = dp(16)
        body.setPadding(side, dp(if (home) 14 else 2), side, dp(32))
        body.isFocusableInTouchMode = true
        scroll.addView(body, FrameLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT, Gravity.CENTER_HORIZONTAL))
        scroll.isVerticalScrollBarEnabled = false
        scroll.addOnLayoutChangeListener { v, _, _, _, _, _, _, _, _ ->
            val pad = maxOf(side, (v.width - dp(640)) / 2)
            if (body.paddingLeft != pad) body.setPadding(pad, body.paddingTop, pad, body.paddingBottom)
        }
        root.addView(scroll, MATCH_PARENT, MATCH_PARENT)
        ViewCompat.setOnApplyWindowInsetsListener(root) { view, insets ->
            val bars = insets.getInsets(WindowInsetsCompat.Type.systemBars() or WindowInsetsCompat.Type.displayCutout() or WindowInsetsCompat.Type.ime())
            view.setPadding(if (home) 0 else bars.left, bars.top, if (home) 0 else bars.right, bars.bottom)
            insets
        }
    }

    fun show(previous: SettingsPage? = null) {
        host.enableEdgeToEdge()
        val y = previous?.scroll?.scrollY ?: 0
        host.setContentView(root)
        // A page that is drawn again gets no insets by itself, and would lie under the status bar.
        ViewCompat.requestApplyInsets(root)
        WindowCompat.getInsetsController(host.window, root).isAppearanceLightStatusBars = !dark
        if (y > 0) scroll.post { scroll.scrollTo(0, y) }
    }

    /** Outside of any card. */
    fun plain(view: View) {
        group = null
        body.addView(view)
    }

    /** Stays below the scrolling part. */
    fun footer(view: View) {
        scroll.layoutParams = LinearLayout.LayoutParams(MATCH_PARENT, 0, 1f)
        root.addView(view, MATCH_PARENT, WRAP_CONTENT)
    }

    fun section(title: String): TextView {
        group = null
        return text(title, 14f, muted).apply {
            setPadding(dp(14), dp(18), dp(12), dp(7))
            ViewCompat.setAccessibilityHeading(this, true)
            body.addView(this)
        }
    }

    fun note(message: CharSequence): TextView {
        group = null
        return text(message, 13f, muted).apply {
            setLineSpacing(dp(2).toFloat(), 1f)
            setPadding(dp(14), dp(6), dp(12), dp(6))
            body.addView(this)
        }
    }

    fun <T : View> add(view: T, inset: Int = 0, separator: Int = 16): T {
        val card = group ?: column().apply {
            background = shape(surface, 16)
            clipToOutline = true
            body.addView(this, MATCH_PARENT, WRAP_CONTENT)
            group = this
        }
        if (card.childCount > 0) card.addView(View(host).apply {
            setBackgroundColor(divider)
        }, LinearLayout.LayoutParams(MATCH_PARENT, 1).apply { marginStart = dp(separator) })
        card.addView(view, LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply {
            marginStart = dp(inset)
            marginEnd = dp(inset)
        })
        return view
    }

    private fun ripple() = RippleDrawable(ColorStateList.valueOf(0x22888888), null, ColorDrawable(Color.WHITE))

    fun link(title: String, icon: Int, color: Int, action: () -> Unit) {
        val row = line().apply {
            setPadding(dp(14), dp(10), dp(15), dp(10))
            minimumHeight = dp(54)
            background = ripple()
            isFocusable = true
            setOnClickListener { action() }
        }
        row.addView(ImageView(host).apply {
            setImageResource(icon)
            setColorFilter(Color.WHITE)
            setPadding(dp(5), dp(5), dp(5), dp(5))
            background = shape(color, 8)
        }, dp(30), dp(30))
        row.addView(text(title, 17f).apply { setPadding(dp(12), 0, dp(8), 0) }, weight())
        row.addView(text("›", 23f, muted).apply { importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO })
        add(row, separator = 56)
    }

    fun action(title: CharSequence, onClick: (() -> Unit)? = null): Button = add(Button(host).apply {
        text = title
        textSize = 16f
        isAllCaps = false
        gravity = Gravity.START or Gravity.CENTER_VERTICAL
        typeface = Typeface.DEFAULT
        setTextColor(ColorStateList(arrayOf(intArrayOf(-android.R.attr.state_enabled), intArrayOf()), intArrayOf(muted, accent)))
        background = ripple()
        stateListAnimator = null
        elevation = 0f
        setPadding(dp(16), dp(11), dp(16), dp(11))
        minimumHeight = dp(50)
        if (onClick != null) setOnClickListener { onClick() }
    })

    fun toggle(title: String, checked: Boolean, change: (Boolean) -> Unit = {}): Switch = add(Switch(host).apply {
        text = title
        textSize = 16f
        setTextColor(ink)
        switchPadding = dp(10)
        setPadding(0, dp(8), 0, dp(8))
        minimumHeight = dp(52)
        isChecked = checked
        val states = arrayOf(intArrayOf(android.R.attr.state_checked), intArrayOf())
        thumbTintList = ColorStateList(states, intArrayOf(Color.WHITE, Color.WHITE))
        trackTintList = ColorStateList(states, intArrayOf(0xff31b668.toInt(), 0xff9898a0.toInt()))
        setOnCheckedChangeListener { _, on -> change(on) }
    }, 16)

    fun field(caption: String, value: String, numeric: Boolean = false, multiline: Boolean = false): EditText {
        val row = if (numeric) line() else column()
        val name = text(caption, if (numeric) 15f else 13f, if (numeric) ink else muted)
        val editor = EditText(host).apply {
            id = View.generateViewId()
            name.labelFor = id
            contentDescription = caption
            hint = caption
            isSaveEnabled = false
            setTextColor(ink)
            setHintTextColor(muted)
            textSize = 16f
            background = null
            isSingleLine = !multiline
            inputType = when {
                numeric -> InputType.TYPE_CLASS_NUMBER
                multiline -> InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_FLAG_MULTI_LINE
                else -> InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS
            }
            setPadding(0, dp(6), 0, dp(6))
            minHeight = dp(48)
            if (numeric) gravity = Gravity.END or Gravity.CENTER_VERTICAL
            setText(value)
        }
        if (numeric) {
            row.addView(name, weight())
            row.addView(editor, maxOf(dp(74), (editor.paint.measureText("000000") + dp(10)).roundToInt()), WRAP_CONTENT)
        } else {
            name.setPadding(0, dp(12), 0, 0)
            row.addView(name)
            row.addView(editor)
        }
        add(row, 16)
        return editor
    }
}
