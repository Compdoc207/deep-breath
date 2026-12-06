import SwiftUI

struct RulesView: View {
    @EnvironmentObject private var keepList: KeepList
    @EnvironmentObject private var settings: BreathSettings
    @Environment(\.dismiss) private var dismiss
    @State private var newTerm = ""
    @State private var loginOn = LoginItem.isOn
    @State private var loginMessage: String?

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Rules").font(Typeface.heading(26)).tracking(-0.5)
                Spacer()
                Button("Done") { dismiss() }
                    .buttonStyle(PaperButtonStyle(primary: true, compact: true))
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 18)
            Hairrule()

            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Breath").font(Typeface.heading(19))
                        settingRow(isOn: $settings.practiceRun,
                                   title: "Practice run",
                                   note: "Goes through the whole breath and shows the results, but quits nothing.")
                        settingRow(isOn: $settings.chimes,
                                   title: "Chimes",
                                   note: "One chime when a run starts, two notes when it finishes, a low tone when something needs you.")
                        settingRow(isOn: $settings.guidedBreath,
                                   title: "Guided breath",
                                   note: "Three rounds of breathe in 4, hold 4, breathe out 6 while the Mac recovers, about 42 seconds. Skip any time.")
                        settingRow(isOn: $settings.breathTones,
                                   title: "Breath tones",
                                   note: "A very soft tone at each change of the guided breath, so you can close your eyes. Follows Chimes.")
                        settingRow(isOn: $settings.reflections,
                                   title: "Stoic reflection",
                                   note: "A different line from Marcus Aurelius, Seneca or Epictetus on each breath, to steady yourself while the Mac recovers.")
                        HStack(spacing: 10) {
                            Text("Idle after").font(Typeface.body(14))
                            Picker("", selection: $settings.idleMinutes) {
                                ForEach(BreathSettings.idleChoices, id: \.self) { m in
                                    Text(Fmt.idleLabel(minutes: m)).tag(m)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 140)
                            Text("without being in front").font(Typeface.body(13)).foregroundStyle(Paper.stone)
                        }
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        Text("Start and shortcut").font(Typeface.heading(19))
                        settingRow(isOn: $loginOn,
                                   title: "Open at login",
                                   note: "Start Deep Breath with the Mac. Works best once the app is in your Applications folder.")
                        if let loginMessage {
                            Text(loginMessage).font(Typeface.body(13)).foregroundStyle(Paper.terra)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        settingRow(isOn: $settings.shortcut,
                                   title: "Breath shortcut: \(HotKey.label)",
                                   note: "Starts a breath from any app.")
                        settingRow(isOn: $settings.liveDockIcon,
                                   title: "Live Dock icon",
                                   note: "The Dock icon's ring shows the clean score, red to green.")
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        Text("Gentle reminders").font(Typeface.heading(19))
                        settingRow(isOn: $settings.reminders,
                                   title: "Remind me when the Mac needs a breath",
                                   note: "A small pop-up from the menu bar with one low tone. Never while screen sharing or full screen.")
                        HStack(spacing: 10) {
                            Text("When pressure is elevated for").font(Typeface.body(14))
                            Picker("", selection: $settings.reminderAfterMinutes) {
                                ForEach(BreathSettings.reminderMinuteChoices, id: \.self) { m in Text("\(m) minutes").tag(m) }
                            }
                            .labelsHidden().frame(width: 130)
                            Text("or critical at any time").font(Typeface.body(13)).foregroundStyle(Paper.stone)
                        }
                        .disabled(!settings.reminders)
                        HStack(spacing: 10) {
                            Text("At least").font(Typeface.body(14))
                            Picker("", selection: $settings.reminderSpacingHours) {
                                ForEach(BreathSettings.reminderSpacingChoices, id: \.self) { h in Text("\(h) hour\(h == 1 ? "" : "s")").tag(h) }
                            }
                            .labelsHidden().frame(width: 110)
                            Text("between reminders").font(Typeface.body(13)).foregroundStyle(Paper.stone)
                        }
                        .disabled(!settings.reminders)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Never close").font(Typeface.heading(19))
                        Text("App names match as whole words, so ChatGPT covers every ChatGPT app. Entries with a dot, such as com.jetbrains., match bundle IDs.")
                            .font(Typeface.body(13)).foregroundStyle(Paper.stone)
                            .fixedSize(horizontal: false, vertical: true)
                        VStack(spacing: 0) {
                            ForEach(keepList.entries) { entry in
                                HStack(spacing: 10) {
                                    Text(entry.term).font(Typeface.body(14, weight: .semibold))
                                    Text(entry.note).font(Typeface.body(13)).foregroundStyle(Paper.stone)
                                    Spacer()
                                    Button("Remove") { keepList.remove(entry) }
                                        .buttonStyle(PaperButtonStyle(compact: true))
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 7)
                                if entry.id != keepList.entries.last?.id { Hairrule() }
                            }
                        }
                        .hairlinePanel()
                        HStack(spacing: 8) {
                            TextField("App name or bundle ID", text: $newTerm)
                                .textFieldStyle(.plain)
                                .font(Typeface.body(14))
                                .padding(.horizontal, 10)
                                .frame(height: 30)
                                .background(Paper.linen)
                                .overlay(RoundedRectangle(cornerRadius: 3).stroke(Paper.line, lineWidth: 1))
                                .onSubmit(add)
                            Button("Add", action: add)
                                .buttonStyle(PaperButtonStyle(compact: true))
                                .disabled(newTerm.trimmingCharacters(in: .whitespaces).isEmpty)
                            Spacer()
                            Button("Reset to defaults") { keepList.resetToDefaults() }
                                .buttonStyle(PaperButtonStyle(compact: true))
                        }
                    }
                }
                .padding(28)
            }
        }
        .frame(width: 640, height: 760)
        .onChange(of: loginOn) { _, on in
            loginMessage = LoginItem.set(on)
        }
        .background(Paper.bg)
        .preferredColorScheme(.light)
    }

    private func add() {
        keepList.add(newTerm)
        newTerm = ""
    }

    private func settingRow(isOn: Binding<Bool>, title: String, note: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            PaperCheckbox(isOn: isOn).alignmentGuide(.firstTextBaseline) { $0[.bottom] - 3 }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(Typeface.body(14, weight: .semibold))
                Text(note).font(Typeface.body(13)).foregroundStyle(Paper.stone)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
