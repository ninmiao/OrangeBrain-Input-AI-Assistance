// SPDX-License-Identifier: GPL-3.0-or-later
import AudioToolbox
import OCCore
import SwiftUI
import UIKit

struct KeyboardPreferencesView: View {
    @EnvironmentObject private var model: AiSettingsModel

    private func setting<T>(_ path: WritableKeyPath<KeyboardSettings, T>) -> Binding<T> {
        Binding(get: { model.keyboard[keyPath: path] }, set: { model.setKeyboard(path, $0) })
    }

    var body: some View {
        Form {
            Section("布局") {
                Toggle("字母键盘顶部数字行", isOn: setting(\.numberRow))
                    .accessibilityIdentifier("oc.ai.numberrow")
                Picker("键盘外观", selection: setting(\.appearance)) {
                    Text("跟随系统").tag("system")
                    Text("浅色").tag("light")
                    Text("深色").tag("dark")
                }
                LabeledContent("键盘高度调整", value: "\(model.keyboard.heightOffset) pt")
                Slider(value: Binding(get: { Double(model.keyboard.heightOffset) },
                                      set: { model.setKeyboard(\.heightOffset, Int($0)) }), in: -40...60, step: 5)
                    .accessibilityLabel("键盘高度调整")
            }
            Section("按键反馈") {
                Toggle("按键震动", isOn: setting(\.vibration))
                    .onChange(of: model.keyboard.vibration) { _, on in
                        if on { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
                    }
                Toggle("按键音", isOn: setting(\.sound))
                    .onChange(of: model.keyboard.sound) { _, on in if on { AudioServicesPlaySystemSound(1104) } }
                Toggle("按键放大弹出动画", isOn: setting(\.popup))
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
                Text("按启用顺序排列，最多五个。所有功能也可从键盘的 ⋯ 菜单使用。").font(.footnote)
            }
            if !model.notice.isEmpty { Text(model.notice).font(.footnote) }
        }
        .navigationTitle("键盘与按键反馈")
    }
}

struct DictionaryPreferencesView: View {
    @EnvironmentObject private var model: AiSettingsModel
    @StateObject private var diagnostics = DiagnosticsModel()

    var body: some View {
        Form {
            Picker("当前词库", selection: Binding(get: { model.keyboard.schema },
                                              set: { model.setKeyboard(\.schema, $0) })) {
                Text("万象拼音").tag("orangecell_wanxiang")
                Text("雾凇拼音").tag("rime_ai_simp")
            }
            Text("两套词表均随 IPA 安装。重新打开键盘后使用所选方案。").font(.footnote)
            Button("重新部署配置") { diagnostics.deploy() }.disabled(diagnostics.isLoading)
            if let outcome = diagnostics.deployOutcome { Text(outcome.message) }
            if !model.notice.isEmpty { Text(model.notice).font(.footnote) }
        }
        .navigationTitle("词库与输入方案")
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
