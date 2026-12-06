import SwiftUI

/// The week's lines beside the reflections that prompted them, and favourite passages.
struct JournalView: View {
    @EnvironmentObject private var journal: Journal
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Journal").font(Typeface.heading(26)).tracking(-0.5)
                Spacer()
                Button("Done") { dismiss() }
                    .buttonStyle(PaperButtonStyle(primary: true, compact: true))
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 18)
            Hairrule()

            HStack(alignment: .top, spacing: 36) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(alignment: .firstTextBaseline) {
                            Text("This week").font(Typeface.heading(22))
                            Spacer()
                            Text("\(journal.thisWeek.count) line\(journal.thisWeek.count == 1 ? "" : "s") written")
                                .font(Typeface.body(13)).foregroundStyle(Paper.stone)
                        }
                        Text("Each line you set down after a breath, beside the reflection that prompted it. Kept only on this Mac.")
                            .font(Typeface.body(13)).foregroundStyle(Paper.stone)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.bottom, 12)
                        Hairrule()
                        if journal.entries.isEmpty {
                            Text("Nothing yet. After your next breath, write one line under the reflection.")
                                .font(Typeface.body(14)).foregroundStyle(Paper.stone)
                                .padding(.vertical, 16)
                        }
                        ForEach(journal.entries) { entry in
                            HStack(alignment: .top, spacing: 20) {
                                Text(entry.date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute()))
                                    .font(Typeface.mono(12)).foregroundStyle(Paper.stone)
                                    .frame(width: 110, alignment: .leading)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(entry.reflection.text).font(Typeface.heading(16))
                                        .fixedSize(horizontal: false, vertical: true)
                                    Text("\(entry.reflection.author), \(entry.reflection.source)")
                                        .font(Typeface.body(12)).foregroundStyle(Paper.stone)
                                    Text(entry.note).font(Typeface.body(15)).padding(.top, 6)
                                        .fixedSize(horizontal: false, vertical: true)
                                        .textSelection(.enabled)
                                }
                                Spacer(minLength: 0)
                                Button("Remove") { journal.remove(entry) }
                                    .buttonStyle(PaperButtonStyle(compact: true))
                            }
                            .padding(.vertical, 14)
                            Hairrule()
                        }
                    }
                }
                .frame(maxWidth: .infinity)

                VStack(alignment: .leading, spacing: 10) {
                    Text("Favourites").font(Typeface.heading(22))
                    if journal.favourites.isEmpty {
                        Text("Star a reflection on the results to keep it here.")
                            .font(Typeface.body(13)).foregroundStyle(Paper.stone)
                    }
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(journal.favourites, id: \.self) { r in
                                HStack(alignment: .top, spacing: 10) {
                                    Button { journal.toggleFavourite(r) } label: {
                                        Image(systemName: "star.fill").foregroundStyle(Paper.ochre)
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("Remove from favourites")
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(r.text).font(Typeface.heading(15)).fixedSize(horizontal: false, vertical: true)
                                        Text("\(r.author), \(r.source)").font(Typeface.body(12)).foregroundStyle(Paper.stone)
                                    }
                                }
                                .padding(.vertical, 10)
                                Hairrule()
                            }
                        }
                    }
                    .frame(maxHeight: 300)
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        PaperCheckbox(isOn: $journal.preferFavourites)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Show favourites more often").font(Typeface.body(14, weight: .semibold))
                            Text("About one breath in three draws from your favourites.")
                                .font(Typeface.body(13)).foregroundStyle(Paper.stone)
                        }
                    }
                    .padding(.top, 6)
                    Hairrule().padding(.vertical, 8)
                    HStack(spacing: 24) {
                        VStack(alignment: .leading) {
                            Text("Reflections seen").font(Typeface.body(13)).foregroundStyle(Paper.stone)
                            Text("\(Reflections.seenCount) of \(Reflections.all.count)").font(Typeface.mono(20))
                        }
                        VStack(alignment: .leading) {
                            Text("Lines written").font(Typeface.body(13)).foregroundStyle(Paper.stone)
                            Text("\(journal.entries.count)").font(Typeface.mono(20))
                        }
                    }
                }
                .frame(width: 300)
            }
            .padding(28)
        }
        .frame(width: 860, height: 640)
        .background(Paper.bg)
        .foregroundStyle(Paper.ink)
        .preferredColorScheme(.light)
    }
}
