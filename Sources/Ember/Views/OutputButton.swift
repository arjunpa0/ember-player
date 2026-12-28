import SurroundCore
import SwiftUI

/// Shows where the sound goes. Its popover is the one place to change that, and how it sounds.
struct OutputButton: View {
    let player: Player
    @State private var isOpen = false

    var body: some View {
        let output = player.outputs.output
        Button { isOpen.toggle() } label: {
            HStack(spacing: 4) {
                Group {
                    if output?.device.isHeadphones == true { Icon.headphones.image } else {
                        Icon.speaker.image.resizable().frame(width: 14, height: 14)
                    }
                }
                .foregroundStyle(Color.accentEdge)
                HStack(spacing: 0) {
                    Text(output?.device.name ?? "No output").truncationMode(.middle)
                    if let output { Text(" • \(output.mode.name)").layoutPriority(1) }
                }
                .font(.system(size: 12, weight: .medium)).lineLimit(1)
            }
            .padding(.horizontal, 9)
            .frame(height: 36)
            .plate(.panel, edge: .line, radius: 4)
        }
        .buttonStyle(PressableStyle())
        .help("Choose speakers or headphones, and how they sound")
        .accessibilityLabel("Output: \(output?.device.name ?? "none")")
        .popover(isPresented: $isOpen, arrowEdge: .bottom) {
            // Larger than the content, so it also colors the arrow.
            SoundSettings(player: player, outputs: player.outputs).background { Color.paper.scaleEffect(1.5) }
        }
    }
}

struct SoundSettings: View {
    @Bindable var player: Player
    @Bindable var outputs: OutputPicker

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            heading("Play on")
            Picker("Play on", selection: $outputs.chosenID) {
                Text("Same as Mac (\(outputs.macOutputName ?? "none"))").tag(String?.none)
                ForEach(outputs.audibleDevices) { Text($0.name).lineLimit(1).truncationMode(.middle).tag(String?.some($0.id)) }
                if outputs.isChosenMissing { Text("Not connected").tag(outputs.chosenID) }
            }
            .pickerStyle(.radioGroup)
            .labelsHidden()

            if let output = outputs.output, output.device.channelCount > 1 { deviceSettings(output) }
            surroundSettings
            LoginSwitch()
            HStack {
                TextButton(player.activity == .testingSpeakers ? "Stop Test" : "Test Speakers") {
                    if player.activity == .testingSpeakers {
                        player.stopTest()
                    } else {
                        player.testSpeakers(outputs.output?.mode.mixLayout.testOrder ?? [])
                    }
                }
                .disabled(outputs.output == nil)
                Spacer()
                TextButton("Quit Ember") { NSApp.terminate(nil) }
            }
        }
        .foregroundStyle(Color.ink)
        .tint(.accent)
        .padding(18)
        .frame(width: 300, alignment: .leading)
    }

    @ViewBuilder private func deviceSettings(_ output: ResolvedOutput) -> some View {
        let modes = output.device.renderModes
        if modes.count > 1 {
            Picker("Sound", selection: $outputs.isPlainStereo) {
                Text(modes[0] == .spatial ? "3D sound" : modes[0].name).tag(false)
                Text("Plain stereo").tag(true)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
        }
        if output.device.channelCount == 2, !output.device.isBuiltInSpeaker {
            SwitchRow("These are headphones", isOn: $outputs.isHeadphones)
        }
        if output.mode == .spatial {
            SwitchRow("Head tracking", player.tracksHead ? "Speakers stay put in the room as you turn" : "Speakers stay fixed around your head",
                      isOn: $player.tracksHead)
        }
    }

    @ViewBuilder private var surroundSettings: some View {
        if player.canGetRealSurround || player.canSpread {
            heading("Surround")
            if player.canGetRealSurround {
                SwitchRow("Real surround", "Dolby Atmos songs in 5.1. Other apps are silent while music plays here.", isOn: $player.wantsRealSurround)
            }
            if player.canSpread {
                SwitchRow("Spread stereo", "Simulated surround for songs that are only stereo", isOn: $player.spreadsStereo)
            }
        }
    }

    private func heading(_ text: String) -> some View { Text(text).signText().foregroundStyle(Color.softInk) }
}

private struct LoginSwitch: View {
    @State private var isOn = LoginItem.isOn
    @State private var problem: String?

    var body: some View {
        SwitchRow("Open at login", problem, isOn: Binding(get: { isOn }, set: {
            problem = LoginItem.set($0)
            isOn = LoginItem.isOn
        }))
    }
}

private struct SwitchRow: View {
    let title: String
    let detail: String?
    @Binding var isOn: Bool

    init(_ title: String, _ detail: String? = nil, isOn: Binding<Bool>) {
        self.title = title
        self.detail = detail
        _isOn = isOn
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Toggle(isOn: $isOn) { Text(title).frame(maxWidth: .infinity, alignment: .leading) }
                .toggleStyle(.switch)
                .controlSize(.small)
            if let detail {
                Text(detail).font(.caption).foregroundStyle(Color.softInk).fixedSize(horizontal: false, vertical: true)
                    .padding(.trailing, 44)
            }
        }
    }
}
