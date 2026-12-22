// SPDX-License-Identifier: GPL-3.0-or-later
package com.osfans.trime.ui.fragments

import android.content.Intent
import android.graphics.Typeface
import android.os.Bundle
import android.view.LayoutInflater
import android.view.View
import android.view.ViewGroup
import android.widget.ImageView
import android.widget.LinearLayout
import androidx.appcompat.app.AppCompatActivity
import androidx.fragment.app.Fragment
import androidx.navigation.fragment.findNavController
import com.osfans.trime.R
import com.osfans.trime.ai.android.AiSettingsActivity
import com.osfans.trime.ai.android.AppUpdater
import com.osfans.trime.ai.android.BenchmarkActivity
import com.osfans.trime.ai.android.LearningActivity
import com.osfans.trime.ai.android.SettingsPage
import com.osfans.trime.rime.android.WanxiangActivity
import com.osfans.trime.ui.setup.SetupActivity

class SettingsHomeFragment : Fragment() {
    override fun onCreateView(inflater: LayoutInflater, container: ViewGroup?, state: Bundle?): View {
        val host = requireActivity() as AppCompatActivity
        fun dp(n: Int) = (resources.displayMetrics.density * n).toInt()
        val page = SettingsPage(host, "橘脑一颗", home = true)
        with(page) {
            val intro = line().apply { setPadding(dp(14), dp(16), dp(14), dp(16)) }
            intro.addView(ImageView(host).apply { setImageResource(R.mipmap.ic_app_icon) }, dp(56), dp(56))
            val name = LinearLayout(host).apply {
                orientation = LinearLayout.VERTICAL
                setPadding(dp(12), 0, 0, 0)
            }
            name.addView(text("橘脑一颗 OrangeCell", 20f).apply { setTypeface(typeface, Typeface.BOLD) })
            name.addView(text("Android 版 · ${AppUpdater.currentVersion(host)}", 14f, muted).apply {
                setPadding(0, dp(4), 0, 0)
            })
            intro.addView(name, weight())
            add(intro)
            section("输入法设置")
            link("AI 云端候选", R.drawable.ic_ai_sparkle_24, 0xff6664d9.toInt()) {
                startActivity(Intent(host, AiSettingsActivity::class.java))
            }
            link("键盘与按键反馈", R.drawable.ic_baseline_keyboard_24, 0xffed8839.toInt()) {
                startActivity(Intent(host, AiSettingsActivity::class.java).putExtra("keyboard", true))
            }
            link("词库与输入方案", R.drawable.ic_pref_schema, 0xff3384e8.toInt()) {
                startActivity(Intent(host, WanxiangActivity::class.java))
            }
            link("自定义模型", R.drawable.ic_baseline_assignment_24, 0xff9a5fd0.toInt()) {
                startActivity(Intent(host, LearningActivity::class.java))
            }
            link("一键测速", R.drawable.ic_baseline_sync_24, 0xff21a582.toInt()) {
                startActivity(Intent(host, BenchmarkActivity::class.java))
            }
            note("离线拼音可直接使用。在线纠错和助手需要在「AI 云端候选」中配置密钥并授权。")
            section("离线试打")
            field("试试键盘", "").hint = "输入拼音，预览本地候选"
            action("启用或切换键盘") { startActivity(Intent(host, SetupActivity::class.java)) }
            section("更多")
            link("高级设置", R.drawable.ic_baseline_tune_24, 0xff7e8793.toInt()) {
                findNavController().navigate(R.id.prefFragment)
            }
            link("关于与开源许可", R.drawable.ic_baseline_assignment_24, 0xff547cc8.toInt()) {
                findNavController().navigate(R.id.aboutFragment)
            }
        }
        return page.root
    }
}
