// SPDX-License-Identifier: GPL-3.0-or-later
import OCCore
import SwiftUI
import UniformTypeIdentifiers

/// 自定义模型 (Android `LearningActivity`).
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
            Section("记住您的输入习惯") {
                Toggle("自定义模型", isOn: Binding(get: { on }, set: { model.turn($0) }))
                    .accessibilityIdentifier("oc.learning.enabled")
                note("选了纠错候选或 AI 纠错结果后，记住这个词、您常按错的键，以及这串字母对应的文字。下次打出同样的错，不用等 AI。全部保存在本机，不上传，也不发给 AI；密码等隐私输入框不学习。上屏后马上删掉，就不会记住。")
                note("下次打开键盘生效。需要在系统设置里打开「允许完全访问」，键盘才能读到这个开关。")
                if !on { note("关闭时不记您的选择和错按，不使用已经记住的内容，也不自动备份。已有的内容和备份文件都保留。要从备份恢复，请先打开。常用词仍会排到前面，那是词库自带的功能，不受这个开关影响。") }
            }
            Section("学到的内容") {
                if !on { status }
                Button("清空学到的错按和输入", role: .destructive) { confirmsForget = true }.disabled(model.waiting || model.busy)
                note("清空不影响词库里已经学会的词。")
            }
            if on { backupSections }
            Section("为什么需要键盘") {
                note("词库存在键盘的私有目录里，本应用读不到，只能请键盘交出来。所以备份、恢复和清空时会弹出「橘脑一颗」键盘，并且需要在系统设置里打开「允许完全访问」。")
            }
        }
        .navigationTitle("自定义模型")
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

    private var on: Bool { settings.keyboard.learning }

    @ViewBuilder private var status: some View {
        if !model.message.isEmpty { Text(model.message).font(.footnote).accessibilityIdentifier("oc.learning.message") }
    }

    @ViewBuilder private var backupSections: some View {
        Section("备份") {
            status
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

/// Shown the first time the app opens: what 自定义模型 does. The backup password comes only after 打开.
struct ModelIntroductionView: View {
    @EnvironmentObject private var model: LearningModel
    @State private var choosesPassword = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Image(systemName: "star.fill")
                        .font(.title)
                        .foregroundStyle(.white)
                        .frame(width: 60, height: 60)
                        .background(Color.purple, in: RoundedRectangle(cornerRadius: 14))
                        .accessibilityHidden(true)
                    Text("自定义模型").font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                    Text("让键盘记住您的输入习惯，越用越顺手。现在是关闭的，由您决定是否打开。").foregroundStyle(.secondary)
                    row("checkmark.circle", "记住您的选择", "您选过的纠错词、常按错的键，以及同一串字母对应的文字。下次打出同样的错，不用等 AI。")
                    row("iphone", "只存在这台设备上", "不上传，也不发给 AI。密码等隐私输入框不学习。")
                    row("lock.doc", "每周自动备份一次", "用您设置的密码加密，保存在「文件」App 里。换手机或在电脑上恢复时需要这个密码。")
                    row("switch.2", "随时可以关闭或清空", "在设置的「自定义模型」里操作。")
                }
                .frame(maxWidth: 560, alignment: .leading)
                .padding(24)
                .frame(maxWidth: .infinity)
            }
            .safeAreaInset(edge: .bottom) { buttons }
            .navigationDestination(isPresented: $choosesPassword) {
                BackupPasswordForm { model.turn(true) }
            }
        }
    }

    private var buttons: some View {
        VStack(spacing: 8) {
            Text("打开后，下一步设置备份密码，也可以选择不加密。").font(.footnote).foregroundStyle(.secondary)
            Button { if model.ready { model.turn(true) } else { choosesPassword = true } } label: {
                Text("打开").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .accessibilityIdentifier("oc.intro.on")
            Button { model.turn(false) } label: { Text("暂不打开").frame(maxWidth: .infinity) }
                .controlSize(.large)
                .accessibilityIdentifier("oc.intro.later")
        }
        .frame(maxWidth: 560)
        .padding(.horizontal, 24)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .background(.bar)
    }

    private func row(_ icon: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon).font(.title2).foregroundStyle(.tint).frame(width: 32).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }
}

/// Opened by the switch and from the page.
struct BackupPasswordSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            BackupPasswordForm { dismiss() }
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } } }
        }
    }
}

/// A new password, typed twice, or backups without one. `done` runs once either was chosen.
private struct BackupPasswordForm: View {
    @EnvironmentObject private var model: LearningModel
    let done: () -> Void
    @State private var first = ""
    @State private var second = ""
    @State private var problem = ""

    var body: some View {
        Form {
            Section {
                SecureField("密码（至少 \(LearningModel.shortestPassword) 位）", text: $first)
                    .accessibilityIdentifier("oc.password.first")
                SecureField("再输入一次", text: $second)
                    .accessibilityIdentifier("oc.password.second")
                if !problem.isEmpty { Text(problem).font(.footnote).foregroundStyle(.red) }
            } footer: {
                Text("用来加密自学习词库的备份。请记好密码，忘记后无法找回。")
            }
            Section {
                Button("不加密备份") { model.setPlain(); done() }.accessibilityIdentifier("oc.password.plain")
            } footer: {
                Text("不加密时，拿到备份文件的人都能看到您常打的词。")
            }
        }
        .navigationTitle("设置备份密码")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("保存", action: save).accessibilityIdentifier("oc.password.save")
            }
        }
        .onDisappear { first = ""; second = "" }
    }

    private func save() {
        if first.count < LearningModel.shortestPassword { problem = "至少 \(LearningModel.shortestPassword) 位" }
        else if first != second { problem = "两次输入不一致" }
        else if model.setPassword(first) { done() }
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
