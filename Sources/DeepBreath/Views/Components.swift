import SwiftUI
import AppKit

/// The memory gauge: a 14pt ring on a sand track, the power tree inside carrying the clean score.
struct GaugeView: View {
    var used: UInt64
    var total: UInt64
    var score: Double
    var ring: Color
    var breathing = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var inhaled = false

    private var fraction: Double {
        total > 0 ? min(1, Double(used) / Double(total)) : 0
    }

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            let stroke = size * 14 / 200
            ZStack {
                Circle()
                    .stroke(Paper.line, lineWidth: stroke)
                    .padding(stroke / 2)
                Circle()
                    .trim(from: 0, to: fraction)
                    .stroke(ring, style: StrokeStyle(lineWidth: stroke, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .padding(stroke / 2)
                    .opacity(breathing && inhaled ? 0.55 : 1)
                    .animation(reduceMotion ? nil : .easeOut(duration: 2.4), value: fraction)
                    .animation(.easeOut(duration: 0.6), value: ring)
                VStack(spacing: size * 0.035) {
                    TreeMark(colour: TreeColour.color(score))
                        .frame(height: size * 0.2)
                        .animation(reduceMotion ? nil : .easeOut(duration: 1.2), value: score)
                    Text(Fmt.gb(used))
                        .font(Typeface.mono(size * 0.16))
                        .foregroundStyle(Paper.ink)
                        .contentTransition(.numericText())
                        .animation(reduceMotion ? nil : .easeOut(duration: 1.2), value: used)
                    Text("GB used of \(Fmt.gb(total, digits: 0)) GB")
                        .font(Typeface.body(max(11, size * 0.047)))
                        .foregroundStyle(Paper.stone)
                }
                .offset(y: size * 0.02)
            }
            .frame(width: size, height: size)
            .position(x: geo.size.width / 2, y: geo.size.height / 2)
        }
        .aspectRatio(1, contentMode: .fit)
        .onAppear { startBreathing() }
        .onChange(of: breathing) { _, _ in startBreathing() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(Fmt.gb(used)) gigabytes used of \(Fmt.gb(total, digits: 0))")
    }

    private func startBreathing() {
        guard breathing, !reduceMotion else { inhaled = false; return }
        withAnimation(.easeInOut(duration: 4).repeatForever(autoreverses: true)) { inhaled = true }
    }
}

/// Normal, Elevated, Critical in the clean tree colours, with how long the Mac has been at that level.
struct PressureScaleView: View {
    var pressure: Pressure
    var since: Date?
    var swap: UInt64
    var compact = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("Memory pressure").font(Typeface.body(13)).foregroundStyle(Paper.stone)
                Spacer()
                Text(pressure.label).font(Typeface.mono(13)).foregroundStyle(Paper.ink)
            }
            HStack(spacing: 3) {
                ForEach(0..<3, id: \.self) { i in
                    let on = i <= pressure.rawValue
                    RoundedRectangle(cornerRadius: 1)
                        .fill(on ? pressure.colour : Paper.linen)
                        .overlay(RoundedRectangle(cornerRadius: 1).stroke(on ? Color.clear : Paper.line, lineWidth: 1))
                        .frame(height: 6)
                        .animation(.easeOut(duration: 0.15), value: pressure)
                }
            }
            .padding(.top, 8)
            HStack {
                Text("Normal"); Spacer(); Text("Elevated"); Spacer(); Text("Critical")
            }
            .font(Typeface.body(12))
            .foregroundStyle(Paper.stone)
            .padding(.top, 5)
            if !compact {
                Rectangle().fill(Paper.line).frame(height: 1).padding(.top, 10)
                Text(note)
                    .font(Typeface.body(13))
                    .foregroundStyle(Paper.stone)
                    .padding(.top, 10)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var note: String {
        var parts: [String] = []
        if let since { parts.append("\(pressure.label) for \(Fmt.duration(since: since)).") }
        parts.append("Swap: \(Fmt.gbLabel(swap)) in use.")
        return parts.joined(separator: " ")
    }
}

struct StatCell: View {
    var label: String
    var value: AnyView
    var detail: String
    var detailIsGood = false

    init<V: View>(_ label: String, detail: String, good: Bool = false, @ViewBuilder value: () -> V) {
        self.label = label
        self.detail = detail
        self.detailIsGood = good
        self.value = AnyView(value())
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(Typeface.body(13)).foregroundStyle(Paper.stone)
            value
            Text(detail)
                .font(Typeface.body(13, weight: detailIsGood ? .semibold : .regular))
                .foregroundStyle(detailIsGood ? Paper.moss : Paper.stone)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .overlay(Rectangle().stroke(Paper.line, lineWidth: 0.5))
    }
}

/// A 2-column grid of hairline cells, like a ledger page.
struct StatGrid<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 0), GridItem(.flexible(), spacing: 0)], spacing: 0) {
            content
        }
        .overlay(Rectangle().stroke(Paper.line, lineWidth: 0.5))
    }
}

struct BigNumber: View {
    var text: String
    var colour: Color = Paper.ink
    var body: some View {
        Text(text)
            .font(Typeface.mono(22))
            .foregroundStyle(colour)
            .lineLimit(1)
            .contentTransition(.numericText())
    }
}

/// Square tick box: 2px corners, moss tick. Never a pill switch.
struct PaperCheckbox: View {
    @Binding var isOn: Bool
    var body: some View {
        Button { isOn.toggle() } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 2)
                    .fill(isOn ? Paper.moss : Paper.linen)
                RoundedRectangle(cornerRadius: 2)
                    .stroke(isOn ? Paper.moss : Paper.tick, lineWidth: 1)
                if isOn {
                    Image(systemName: "checkmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(Paper.linen)
                }
            }
            .frame(width: 15, height: 15)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(.easeOut(duration: 0.15), value: isOn)
    }
}

/// A tick mark for done items, a terracotta dot for items that need Kev.
struct StatusMark: View {
    enum Kind { case done, needsYou, pending, working, soft }
    var kind: Kind
    var body: some View {
        Group {
            switch kind {
            case .done:
                Image(systemName: "checkmark").font(.system(size: 11, weight: .semibold)).foregroundStyle(Paper.moss)
            case .soft:
                Image(systemName: "checkmark").font(.system(size: 11, weight: .semibold)).foregroundStyle(Paper.stone)
            case .needsYou:
                Circle().fill(Paper.terra).frame(width: 7, height: 7)
            case .pending:
                RoundedRectangle(cornerRadius: 2).stroke(Paper.tick, lineWidth: 1).frame(width: 12, height: 12)
            case .working:
                ProgressView().controlSize(.small).scaleEffect(0.7)
            }
        }
        .frame(width: 16, height: 16)
    }
}

struct Hairrule: View {
    var body: some View { Rectangle().fill(Paper.line).frame(height: 1) }
}
