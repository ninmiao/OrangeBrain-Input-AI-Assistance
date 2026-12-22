// SPDX-License-Identifier: GPL-3.0-or-later
import AudioToolbox
import OCCore
import SwiftUI
import UIKit

struct KeyboardPreferencesView: View {
    @EnvironmentObject private var model: AiSettingsModel
    @Environment(\.locale) private var locale
    @State private var heightPreview: Int?

    private func setting<T>(_ path: WritableKeyPath<KeyboardSettings, T>) -> Binding<T> {
        Binding(get: { model.keyboard[keyPath: path] }, set: { model.setKeyboard(path, $0) })
    }

    private func saveHeight(_ height: Int) {
        if height != model.keyboard.heightOffset { model.setKeyboard(\.heightOffset, height) }
    }

    private func accentPicker(_ title: String, _ path: WritableKeyPath<KeyboardSettings, String>, dark: Bool) -> some View {
        let selection = setting(path)
        func swatch(_ item: AccentPalette) -> some View {
            let rgb = dark ? item.dark : item.light
            let color = Color(red: Double(rgb >> 16) / 255, green: Double((rgb >> 8) & 255) / 255, blue: Double(rgb & 255) / 255)
            return HStack {
                Circle().fill(color).frame(width: 18, height: 18)
                Text(item.name)
            }
        }
        return NavigationLink {
            List(AccentPalette.colors) { item in
                Button {
                    selection.wrappedValue = item.id
                } label: {
                    HStack {
                        swatch(item)
                        Spacer()
                        if selection.wrappedValue == item.id { Image(systemName: "checkmark") }
                    }
                }.foregroundStyle(.primary)
            }.navigationTitle(title)
        } label: {
            HStack {
                Text(title)
                Spacer()
                swatch(AccentPalette.color(selection.wrappedValue))
            }
        }
    }

    private func move(_ id: String, by distance: Int) {
        model.update { c in
            guard let i = c.functionKeys.firstIndex(of: id), c.functionKeys.indices.contains(i + distance) else { return }
            c.functionKeys.swapAt(i, i + distance)
        }
    }

    var body: some View {
        Form {
            Section("布局") {
                Toggle("字母键盘顶部数字行", isOn: setting(\.numberRow))
                    .accessibilityIdentifier("oc.ai.numberrow")
                Toggle("从键盘两侧向内滑动收起", isOn: setting(\.swipeToDismiss))
                Text("在字母或数字键区从左边向右滑，或从右边向左滑。长按空格后左右拖动可移动光标。").font(.footnote)
                Picker("键盘外观", selection: setting(\.appearance)) {
                    Text("跟随系统").tag("system")
                    Text("浅色").tag("light")
                    Text("深色").tag("dark")
                }
                accentPicker("浅色主题色", \.lightAccent, dark: false)
                accentPicker("深色主题色", \.darkAccent, dark: true)
                LabeledContent("键盘高度调整", value: "\(heightPreview ?? model.keyboard.heightOffset) pt")
                Slider(value: Binding(get: { Double(heightPreview ?? model.keyboard.heightOffset) },
                                      set: { value in
                                          if heightPreview == nil { saveHeight(Int(value)) }
                                          else { heightPreview = Int(value) }
                                      }), in: -40...60, step: 5, onEditingChanged: { editing in
                    if editing {
                        heightPreview = model.keyboard.heightOffset
                    } else if let height = heightPreview {
                        heightPreview = nil
                        saveHeight(height)
                    }
                })
                .accessibilityLabel("键盘高度调整")
            }
            Section(locale.language.languageCode?.identifier == "zh" ? "隐私" : "Privacy") {
                let chinese = locale.language.languageCode?.identifier == "zh"
                Toggle(chinese ? "强制关闭自动隐私判断" : "Disable automatic privacy detection",
                       isOn: setting(\.forceDisablePrivacyDetection))
                    .accessibilityIdentifier("oc.kb.forceDisablePrivacyDetection")
                Text(chinese ? "下次打开键盘生效。普通聊天沿用你的 AI 设置。开启后，带发送键的姓名电话混合框也沿用此设置，数字和电话键盘可手动请求 AI。密码、验证码、银行卡和安全输入框始终禁止发送。"
                     : "Applies next time the keyboard opens. Mixed name and phone fields with a Send key follow your chat settings when enabled. Number and phone pads allow manual requests only. Passwords, verification codes, payment cards and secure fields remain blocked.")
                    .font(.footnote)
                if !model.keyboard.forceDisablePrivacyDetection {
                    Toggle(chinese ? "隐藏数字键盘隐私提示" : "Hide the privacy row on number pads",
                           isOn: setting(\.forceDisablePrivacyKeyboard))
                        .accessibilityIdentifier("oc.kb.forceDisablePrivacyKeyboard")
                    Text(chinese ? "只隐藏提示，发送权限由输入框和 AI 设置决定。"
                         : "Controls the privacy message. AI access follows the field and your AI settings.")
                        .font(.footnote)
                }
            }
            Section("按键反馈") {
                Toggle("按键震动", isOn: setting(\.vibration))
                    .onChange(of: model.keyboard.vibration) { _, on in
                        if on { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
                    }
                Toggle("按键音", isOn: setting(\.sound))
                    .onChange(of: model.keyboard.sound) { _, on in if on { AudioServicesPlaySystemSound(1104) } }
                Toggle("按键放大弹出动画", isOn: setting(\.popup))
                Toggle("邻键纠错", isOn: setting(\.nearKeyCorrection))
                    .accessibilityIdentifier("oc.kb.nearkeycorrection")
                Text("输错邻键、颠倒两个字母、多敲或漏敲时，参考手指落点猜出您想打的拼音，把对应的词放在前面，原拼音的候选仍保留。默认开启，下次打开键盘生效。").font(.footnote)
            }
            Section("候选栏功能键") {
                ForEach(KeyboardTool.allCases, id: \.self) { key in
                    let enabled = model.config.functionKeys.contains(key.rawValue)
                    Toggle(key.title, isOn: Binding(get: { enabled }, set: { on in
                        model.update { c in
                            c.functionKeys.removeAll { $0 == key.rawValue }
                            if on && c.functionKeys.count < 5 { c.functionKeys.append(key.rawValue) }
                        }
                    }))
                    .disabled(!enabled && model.config.functionKeys.count >= 5)
                }
                ForEach(Array(model.config.functionKeys.enumerated()), id: \.element) { index, id in
                    if let tool = KeyboardTool(rawValue: id) {
                        HStack {
                            Text("\(index + 1). \(tool.title)")
                            Spacer()
                            Button { move(id, by: -1) } label: { Image(systemName: "arrow.up") }
                                .disabled(index == 0).accessibilityLabel("上移" + tool.title)
                            Button { move(id, by: 1) } label: { Image(systemName: "arrow.down") }
                                .disabled(index + 1 == model.config.functionKeys.count).accessibilityLabel("下移" + tool.title)
                        }.buttonStyle(.borderless)
                    }
                }
                Text("最多五个，可用箭头排序。键盘 ⋯ 菜单可打开所有功能。").font(.footnote)
            }
            if !model.notice.isEmpty { Text(model.notice).font(.footnote) }
        }
        .navigationTitle("键盘与按键反馈")
    }
}

struct DictionaryPreferencesView: View {
    @EnvironmentObject private var model: AiSettingsModel
    @EnvironmentObject private var downloads: DictionaryDownloads

    var body: some View {
        Form {
            Section("离线拼音") {
                Picker("当前词库", selection: Binding(get: { model.keyboard.schema },
                                                   set: { model.setKeyboard(\.schema, $0) })) {
                    Text("万象拼音").tag(DictionaryAsset.wanxiang.schema)
                    Text("雾凇拼音").tag(DictionaryAsset.ice.schema)
                }
                Toggle("启用万象语法模型", isOn: Binding(get: { model.keyboard.grammarEnabled },
                                                    set: { model.setKeyboard(\.grammarEnabled, $0) }))
                    .disabled(model.keyboard.schema == DictionaryAsset.ice.schema)
                Text("两套词表随包安装。语法模型单独下载，在万象模式下帮助长句选词。重新打开键盘生效。")
                    .font(.footnote)
            }
            Section("从 GitHub 更新") {
                ForEach(DictionaryAsset.allCases, id: \.self) { kind in
                    VStack(alignment: .leading) {
                        Button("下载或更新" + kind.title) { downloads.start(kind) }
                            .disabled(downloads.active != nil)
                        Text(downloads.versions[kind] ?? "").font(.caption).foregroundStyle(.secondary)
                    }
                }
                Button("重新部署当前词库") {
                    downloads.start(model.keyboard.schema == DictionaryAsset.ice.schema ? .ice : .wanxiang, redeploy: true)
                }.disabled(downloads.active != nil)
            }
            if downloads.active != nil || !downloads.message.isEmpty {
                Section("更新状态") {
                    Text(downloads.message)
                    if let progress = downloads.progress {
                        ProgressView(value: progress).accessibilityValue("\(Int(100 * progress))%")
                    }
                    if downloads.transfer != nil { Button(downloads.paused ? "继续下载" : "暂停下载") { downloads.pauseOrResume() } }
                    if downloads.active != nil { Button("取消本次更新", role: .cancel) { downloads.cancel() } }
                }
            }
            if !model.notice.isEmpty { Text(model.notice).font(.footnote) }
        }
        .navigationTitle("词库与输入方案")
        .onAppear { downloads.reload() }
    }
}

struct BenchmarkView: View {
    @EnvironmentObject private var model: AiSettingsModel
    @AppStorage("benchmark.policy.ids") private var savedIDs: String?
    @State private var selected: Set<String> = []
    @State private var chinese = true
    @State private var sample = AiLatencySamples.chinese
    @State private var before = AiLatencySamples.before(true)
    @State private var after = AiLatencySamples.after(true)
    @State private var runIDs: [String] = []

    var body: some View {
        Form {
            Section("选择 1–5 个 Policy") {
                ForEach(model.config.policies, id: \.id) { policy in
                    Toggle(isOn: Binding(get: { selected.contains(policy.id) }, set: { on in
                        if on { selected.insert(policy.id) } else { selected.remove(policy.id) }
                        savedIDs = selected.sorted().joined(separator: ",")
                    })) {
                        VStack(alignment: .leading) {
                            Text(policy.name)
                            Text(model.summary(policy)).font(.caption)
                        }
                    }.disabled(!selected.contains(policy.id) && selected.count >= 5)
                }
            }
            Section("测试样例") {
                Toggle("使用中文样例", isOn: $chinese).onChange(of: chinese) { _, zh in
                    sample = zh ? AiLatencySamples.chinese : AiLatencySamples.english
                    before = AiLatencySamples.before(zh); after = AiLatencySamples.after(zh)
                }
                TextField("当前输入", text: $sample, axis: .vertical)
                TextField("前文", text: $before, axis: .vertical)
                TextField("后文", text: $after, axis: .vertical)
            }
            Section {
                Button("测试所选 Policy") {
                    runIDs = model.config.policies.map(\.id).filter { selected.contains($0) }
                    for id in runIDs {
                        guard let c = model.configuration(for: id) else { continue }
                        let input = AiStore.context(sample, before: before, after: after, c: c)
                        model.testLatency(id, chinese: chinese, input: input)
                    }
                }.disabled(selected.isEmpty || !model.testing.isEmpty || sample.isEmpty || sample.count > 300)
                if !model.testing.isEmpty { Button("停止测速") { model.stopTests(runIDs) } }
                ForEach(runIDs, id: \.self) { id in
                    Text(model.latency[id] ?? "").font(.footnote).textSelection(.enabled)
                }
            }
        }
        .navigationTitle("Policy 一键测速")
        .onAppear {
            let ids = model.config.policies.map(\.id)
            let saved = savedIDs.map { Set($0.components(separatedBy: ",")) }
            selected = Set(ids.filter { saved?.contains($0) ?? true }.prefix(5))
        }
    }
}
