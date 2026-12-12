import SwiftUI

/// The guided breath: three rounds of breathe in 4, hold 4, breathe out 6 (42 seconds),
/// running alongside the clean. The tree fades as you breathe in and returns as you breathe out.
enum BreathPattern {
    enum Phase: Int {
        case inhale, hold, exhale

        var label: String {
            switch self {
            case .inhale: return "Breathe in"
            case .hold: return "Hold"
            case .exhale: return "Breathe out"
            }
        }
        var seconds: Double {
            switch self {
            case .inhale: return 4
            case .hold: return 4
            case .exhale: return 6
            }
        }
    }

    static let phases: [Phase] = [.inhale, .hold, .exhale]
    static let rounds = 3
    static let roundLength = phases.reduce(0) { $0 + $1.seconds }
    static let total = roundLength * Double(rounds)

    struct State: Equatable {
        var round: Int          // 1...rounds
        var phase: Phase
        var progress: Double    // 0...1 through the phase
        var secondsLeft: Int    // in this phase
        var finished: Bool
        var secondInPhase = 0   // 0 at each change
    }

    static func state(at elapsed: Double) -> State {
        guard elapsed < total else {
            return State(round: rounds, phase: .exhale, progress: 1, secondsLeft: 0, finished: true)
        }
        let t = max(0, elapsed)
        let round = Int(t / roundLength)
        var inRound = t - Double(round) * roundLength
        for phase in phases {
            if inRound < phase.seconds {
                return State(round: round + 1, phase: phase, progress: inRound / phase.seconds,
                             secondsLeft: Int(ceil(phase.seconds - inRound)), finished: false,
                             secondInPhase: Int(inRound))
            }
            inRound -= phase.seconds
        }
        return State(round: round + 1, phase: .exhale, progress: 1, secondsLeft: 0, finished: false)
    }

    /// The tree's opacity: fades to 0.4 on the in-breath, stays while holding, returns on the out-breath.
    static func treeOpacity(_ s: State) -> Double {
        if s.finished { return 1 }
        switch s.phase {
        case .inhale: return 1 - 0.6 * ease(s.progress)
        case .hold: return 0.4
        case .exhale: return 0.4 + 0.6 * ease(s.progress)
        }
    }

    private static func ease(_ x: Double) -> Double { 0.5 - cos(x * .pi) / 2 }
}

/// The pacer under the gauge: three segments (in 4, hold 4, out 6), the current one filling.
struct BreathPacerView: View {
    var state: BreathPattern.State
    var onSkip: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(state.finished ? "Well done" : "\(state.phase.label)")
                    .font(Typeface.heading(19))
                if !state.finished {
                    Text("\(state.secondsLeft)").font(Typeface.mono(15)).foregroundStyle(Paper.stone)
                }
                Spacer()
                Text(state.finished ? "3 rounds" : "round \(state.round) of \(BreathPattern.rounds)")
                    .font(Typeface.mono(13)).foregroundStyle(Paper.stone)
            }
            HStack(spacing: 3) {
                ForEach(BreathPattern.phases, id: \.rawValue) { phase in
                    VStack(alignment: .leading, spacing: 5) {
                        GeometryReader { g in
                            ZStack(alignment: .leading) {
                                RoundedRectangle(cornerRadius: 1).stroke(Paper.line, lineWidth: 1)
                                RoundedRectangle(cornerRadius: 1).fill(Paper.moss)
                                    .frame(width: g.size.width * fill(for: phase))
                            }
                        }
                        .frame(height: 6)
                        Text("\(shortLabel(phase)) \(Int(phase.seconds))")
                            .font(Typeface.body(12))
                            .foregroundStyle(phase == state.phase && !state.finished ? Paper.ink : Paper.stone)
                    }
                    .frame(maxWidth: .infinity)
                    .layoutPriority(phase.seconds)
                }
            }
            .padding(.top, 10)
            HStack {
                Text("The tree fades as you breathe in and returns as you breathe out.")
                    .font(Typeface.body(13)).foregroundStyle(Paper.stone)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                if !state.finished {
                    Button("Skip", action: onSkip).buttonStyle(PaperButtonStyle(compact: true))
                }
            }
            .padding(.top, 10)
        }
        .accessibilityElement(children: .combine)
    }

    private func fill(for phase: BreathPattern.Phase) -> Double {
        if state.finished { return 1 }
        if phase.rawValue < state.phase.rawValue { return 1 }
        if phase == state.phase { return state.progress }
        return 0
    }

    private func shortLabel(_ p: BreathPattern.Phase) -> String {
        switch p {
        case .inhale: return "In"
        case .hold: return "Hold"
        case .exhale: return "Out"
        }
    }
}
