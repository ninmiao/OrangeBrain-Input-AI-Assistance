// SPDX-License-Identifier: GPL-3.0-or-later
import OCCore
import SwiftUI
import UniformTypeIdentifiers

/// 学习与备份 (Android `LearningActivity`).
struct LearningView: View {
    @EnvironmentObject private var settings: AiSettingsModel
    @EnvironmentObject private var model: LearningModel
    @FocusState private var focused: Bool
    @State private var typed = ""
    @State private var choosing = false
    @State private var confirmsPlain = false
    @State private var confirmsForget = false

    var body: some View {
        Form {
            if model.waiting { keyboardSection }
            Section("学习") {
                Toggle("从我的选择中学习", isOn: Binding(get: { settings.keyboard.learning }, set: { settings.setKeyboard(\.learning, $0) }))
                    .accessibilityIdentifier("oc.learning.enabled")
                note("选了纠错候选或 AI 纠错结果后，记住这个词、您常按错的键，以及这串字母对应的文字。下次打出同样的错，不用等 AI。全部保存在本机，不上传；密码等隐私输入框不学习。上屏后马上删掉，就不会记住。下次打开键盘生效。")
                Button("清空学到的错按和输入", role: .destructive) { confirmsForget = true }.disabled(model.waiting || model.busy)
                note("清空不影响词库里已经学会的词。")
            }
            Section("备份") {
                if !model.message.isEmpty { Text(model.message).font(.footnote).accessibilityIdentifier("oc.learning.message") }
                Button("立即备份") { model.backUp() }
                    .disabled(model.waiting || model.busy)
                    .accessibilityIdentifier("oc.learning.backup")
                ForEach(model.backups, id: \.self) { file in backupRow(file) }
                Button("从文件恢复…") { choosing = true }.disabled(model.waiting || model.busy)
                Toggle("每周自动备份一次", isOn: Binding(get: { settings.keyboard.weeklyBackup }, set: { model.setWeekly($0) }))
                note("备份包含自学习词库和学到的习惯，不含 AI 密钥。恢复是合并，不会覆盖现有的词。文件在「文件」App 的「我的 iPhone › 橘脑一颗 › backup」里，保留最近 5 份。自动备份在键盘用过之后、下次打开本应用时完成。")
                note("删除本应用会同时删掉词库和这里的备份。卸载、换签名或换手机之前，请点分享把备份存到 iCloud 云盘、电脑或别的设备。")
            }
            Section("备份密码") {
                Toggle("加密备份", isOn: Binding(get: { settings.keyboard.encryptBackup },
                                              set: { on in if on { model.setEncrypted() } else { confirmsPlain = true } }))
                Button(model.hasPassword ? "更改备份密码" : "设置备份密码") { model.asksForPassword = true }
                    .accessibilityIdentifier("oc.learning.password")
                note("换手机或在电脑上恢复时需要这个密码。忘记后无法找回，加密的备份也无法打开。更改密码只影响以后的备份。")
            }
            Section("为什么需要键盘") {
                note("词库存在键盘的私有目录里，本应用读不到，只能请键盘交出来。所以备份、恢复和清空时会弹出「橘脑一颗」键盘，并且需要在系统设置里打开「允许完全访问」。")
            }
        }
        .navigationTitle("学习与备份")
        .onAppear { model.refresh() }
        .onDisappear { model.cancel() }
        .fileImporter(isPresented: $choosing, allowedContentTypes: [.data]) { result in
            if case .success(let url) = result { model.restore(url) }
        }
        .confirmationDialog("不加密备份？", isPresented: $confirmsPlain, titleVisibility: .visible) {
            Button("不加密", role: .destructive) { model.setPlain() }
        } message: {
            Text("备份里有您常打的词，可能包括人名和地址。任何拿到文件的人都能看到内容。")
        }
        .confirmationDialog("清空学到的内容？", isPresented: $confirmsForget, titleVisibility: .visible) {
            Button("清空", role: .destructive) { model.forget() }
        } message: {
            Text("会删除常按错的键和记住的输入。词库里已经学会的词不受影响。")
        }
        .sheet(isPresented: Binding(get: { model.locked != nil }, set: { if !$0 { model.locked = nil } })) {
            UnlockBackupSheet { model.restoreLocked(password: $0) }
        }
    }

    /// Only our own keyboard can answer, so a text field brings the keyboard up.
    private var keyboardSection: some View {
        Section("等待键盘") {
            TextField("请切换到「橘脑一颗」键盘", text: $typed)
                .focused($focused)
                .accessibilityIdentifier("oc.learning.field")
                .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { focused = true } }
            note("如果弹出的是别的键盘，请点地球键切换到「橘脑一颗」。完成后会自动继续。")
            Button("取消", role: .cancel) { model.cancel() }
        }
    }

    private func backupRow(_ file: URL) -> some View {
        HStack {
            Text(file.deletingPathExtension().lastPathComponent).font(.footnote).lineLimit(1).minimumScaleFactor(0.7)
            Spacer()
            ShareLink(item: file) { Image(systemName: "square.and.arrow.up") }.accessibilityLabel("分享这份备份")
            Button { model.restore(file) } label: { Image(systemName: "arrow.counterclockwise") }
                .disabled(model.waiting || model.busy)
                .accessibilityLabel("从这份备份恢复")
        }
        .buttonStyle(.borderless)
    }

    private func note(_ text: String) -> some View { Text(text).font(.footnote).foregroundStyle(.secondary) }
}

/// Asked at the first launch and from the page.
struct BackupPasswordSheet: View {
    @EnvironmentObject private var model: LearningModel
    @Environment(\.dismiss) private var dismiss
    let firstLaunch: Bool
    @State private var first = ""
    @State private var second = ""
    @State private var problem = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    SecureField("密码（至少 \(LearningModel.shortestPassword) 位）", text: $first)
                        .accessibilityIdentifier("oc.password.first")
                    SecureField("再输入一次", text: $second)
                        .accessibilityIdentifier("oc.password.second")
                    if !problem.isEmpty { Text(problem).font(.footnote).foregroundStyle(.red) }
                } footer: {
                    Text("用来加密自学习词库的备份。学到的词只保存在本机，备份里可能有人名和地址。请记好密码，忘记后无法找回。")
                }
                Section {
                    Button("不加密备份") { model.setPlain(); dismiss() }
                    if firstLaunch { Button("以后再说") { dismiss() }.accessibilityIdentifier("oc.password.later") }
                }
            }
            .navigationTitle("设置备份密码")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存", action: save).accessibilityIdentifier("oc.password.save")
                }
                if !firstLaunch { ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } } }
            }
        }
        .onDisappear { first = ""; second = ""; model.markAsked() }
    }

    private func save() {
        if first.count < LearningModel.shortestPassword { problem = "至少 \(LearningModel.shortestPassword) 位" }
        else if first != second { problem = "两次输入不一致" }
        else if model.setPassword(first) { dismiss() }
        else { problem = "无法保存密码，请重试" }
    }
}

private struct UnlockBackupSheet: View {
    @Environment(\.dismiss) private var dismiss
    let done: (String) -> Void
    @State private var password = ""

    var body: some View {
        NavigationStack {
            Form { SecureField("这份备份的密码", text: $password).onSubmit(submit) }
                .navigationTitle("输入密码")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) { Button("恢复", action: submit).disabled(password.isEmpty) }
                }
        }
    }

    private func submit() {
        guard !password.isEmpty else { return }
        done(password)
        password = ""
    }
}
