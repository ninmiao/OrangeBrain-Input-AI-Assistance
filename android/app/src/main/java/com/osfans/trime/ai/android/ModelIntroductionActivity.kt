// SPDX-License-Identifier: GPL-3.0-or-later
package com.osfans.trime.ai.android

import android.graphics.Color
import android.graphics.Typeface
import android.os.Bundle
import android.view.Gravity
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.widget.Button
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.Toast
import androidx.activity.addCallback
import androidx.appcompat.app.AppCompatActivity
import androidx.core.view.ViewCompat
import com.osfans.trime.R

/** Shown the first time the settings open: what 自定义模型 does. The backup password is asked only after 打开. */
class ModelIntroductionActivity : AppCompatActivity() {
    private val store by lazy { BackupStore(this) }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        onBackPressedDispatcher.addCallback(this) { answer(false) }
        fun dp(n: Int) = (resources.displayMetrics.density * n).toInt()
        val page = SettingsPage(this, "", bar = false)
        with(page) {
            val head = LinearLayout(this@ModelIntroductionActivity).apply {
                orientation = LinearLayout.VERTICAL
                setPadding(dp(16), dp(26), dp(16), dp(20))
            }
            head.addView(ImageView(this@ModelIntroductionActivity).apply {
                setImageResource(R.drawable.ic_baseline_star_24)
                setColorFilter(Color.WHITE)
                setPadding(dp(12), dp(12), dp(12), dp(12))
                background = shape(PURPLE, 14)
            }, dp(56), dp(56))
            head.addView(text("自定义模型", 28f).apply {
                setTypeface(typeface, Typeface.BOLD)
                setPadding(0, dp(18), 0, dp(10))
                ViewCompat.setAccessibilityHeading(this, true)
            })
            head.addView(text("让键盘记住您的输入习惯，越用越顺手。现在是关闭的，由您决定是否打开。", 16f, muted).apply {
                setLineSpacing(dp(4).toFloat(), 1f)
            })
            plain(head)
            for ((icon, title, detail) in FEATURES) {
                val row = line().apply {
                    gravity = Gravity.TOP
                    setPadding(dp(14), dp(14), dp(16), dp(14))
                }
                row.addView(ImageView(this@ModelIntroductionActivity).apply {
                    setImageResource(icon)
                    setColorFilter(accent)
                }, dp(24), dp(24))
                val words = LinearLayout(this@ModelIntroductionActivity).apply {
                    orientation = LinearLayout.VERTICAL
                    setPadding(dp(14), dp(2), 0, 0)
                }
                words.addView(text(title, 16f).apply { setTypeface(typeface, Typeface.BOLD) })
                words.addView(text(detail, 14f, muted).apply {
                    setPadding(0, dp(6), 0, 0)
                    setLineSpacing(dp(3).toFloat(), 1f)
                })
                row.addView(words, weight())
                add(row, separator = 52)
            }

            val foot = LinearLayout(this@ModelIntroductionActivity).apply {
                orientation = LinearLayout.VERTICAL
                gravity = Gravity.CENTER_HORIZONTAL
                setPadding(dp(16), dp(10), dp(16), dp(10))
            }
            foot.addView(text("打开后，下一步设置备份密码，也可以选择不加密。", 13f, muted).apply {
                gravity = Gravity.CENTER
                setPadding(0, 0, 0, dp(10))
            })
            val width = minOf(resources.displayMetrics.widthPixels - dp(32), dp(480))
            fun button(title: String, filled: Boolean, onClick: () -> Unit) = Button(this@ModelIntroductionActivity).apply {
                text = title
                textSize = 17f
                isAllCaps = false
                stateListAnimator = null
                minimumHeight = dp(50)
                background = shape(if (filled) accent else Color.TRANSPARENT, 14)
                setTextColor(if (!filled) accent else if (dark) Color.BLACK else Color.WHITE)
                setOnClickListener { onClick() }
                foot.addView(this, LinearLayout.LayoutParams(width, WRAP_CONTENT))
            }
            button("打开", true) {
                val agree = { answer(true) }
                if (store.ready) agree() else LearningActivity.askNewPassword(this@ModelIntroductionActivity, store, plain = agree, done = agree)
            }
            button("暂不打开", false) { answer(false) }
            footer(foot)
        }
        page.show()
    }

    private fun answer(on: Boolean) {
        store.turnModel(on)
        Toast.makeText(this, if (on) "自定义模型已打开" else "以后可以在设置的「自定义模型」里打开", Toast.LENGTH_LONG).show()
        finish()
    }

    private companion object {
        const val PURPLE = 0xff9a5fd0.toInt()
        val FEATURES = listOf(
            Triple(R.drawable.ic_baseline_edit_24, "记住您的选择", "您选过的纠错词、常按错的键，以及同一串字母对应的文字。下次打出同样的错，不用等 AI。"),
            Triple(R.drawable.ic_baseline_push_pin_24, "只存在这部手机上", "不上传，也不发给 AI。密码框和无痕输入框不学习。"),
            Triple(R.drawable.ic_baseline_snippet_folder_24, "每周自动备份一次", "用您设置的密码加密，保存在手机里。换手机或在电脑上恢复时需要这个密码。"),
            Triple(R.drawable.ic_baseline_check_circle_24, "随时可以关闭或清空", "在设置的「自定义模型」里操作。"),
        )
    }
}
