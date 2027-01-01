import SwiftUI

/// Sound on or off, and how loud; kept for next time.
struct SoundControl: View {
    @AppStorage("soundOn") private var on = true
    @AppStorage("soundVolume") private var volume = 0.8
    var body: some View {
        HStack(spacing: 7) {
            Button(action: { on.toggle() }) {
                HStack(spacing: 5) {
                    Image(systemName: !on || volume < 0.01 ? "speaker.slash.fill" : volume < 0.5 ? "speaker.wave.1.fill" : "speaker.wave.2.fill").font(.system(size: 10, weight: .bold)).frame(width: 16)
                    Text("SOUND").font(.system(size: 8.2, weight: .bold, design: .rounded)).tracking(0.9)
                }.foregroundColor(.white.opacity(on ? 0.85 : 0.5)).contentShape(Rectangle())
            }.buttonStyle(.plain).help(on ? "Turn the sound off" : "Turn the sound on")
            if on { Slider(value: $volume, in: 0...1).controlSize(.mini).frame(width: 84).help("Volume") }
        }
        .padding(.horizontal, 8).padding(.vertical, 5).background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.black.opacity(0.42)))
    }
}
