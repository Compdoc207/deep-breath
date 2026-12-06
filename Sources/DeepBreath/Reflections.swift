import Foundation

/// A Stoic reflection to steady yourself while the Mac recovers.
/// Public-domain translations: Marcus Aurelius tr. George Long (1862), Seneca tr. Richard M. Gummere (1917–25),
/// Epictetus tr. Thomas W. Higginson (1865) and George Long (1877).
struct Reflection: Hashable, Codable {
    let text: String
    let author: String
    let source: String
}

enum Reflections {
    static let all: [Reflection] = [
        // Marcus Aurelius, Meditations
        Reflection(text: "Such as are thy habitual thoughts, such also will be the character of thy mind; for the soul is dyed by the thoughts.",
                   author: "Marcus Aurelius", source: "Meditations 5.16"),
        Reflection(text: "Constantly then give to thyself this retreat, and renew thyself.",
                   author: "Marcus Aurelius", source: "Meditations 4.3"),
        Reflection(text: "If thou art pained by any external thing, it is not this thing that disturbs thee, but thy own judgement about it. And it is in thy power to wipe out this judgement now.",
                   author: "Marcus Aurelius", source: "Meditations 8.47"),
        Reflection(text: "Look within. Within is the fountain of good, and it will ever bubble up, if thou wilt ever dig.",
                   author: "Marcus Aurelius", source: "Meditations 7.59"),
        Reflection(text: "Occupy thyself with few things, says the philosopher, if thou wouldst be tranquil.",
                   author: "Marcus Aurelius", source: "Meditations 4.24"),
        Reflection(text: "Be like the promontory against which the waves continually break, but it stands firm and tames the fury of the water around it.",
                   author: "Marcus Aurelius", source: "Meditations 4.49"),
        Reflection(text: "No longer talk at all about the kind of man that a good man ought to be, but be such.",
                   author: "Marcus Aurelius", source: "Meditations 10.16"),
        Reflection(text: "Do not disturb thyself by thinking of the whole of thy life.",
                   author: "Marcus Aurelius", source: "Meditations 8.36"),
        Reflection(text: "Let not future things disturb thee, for thou wilt come to them, if it shall be necessary, having with thee the same reason which now thou usest for present things.",
                   author: "Marcus Aurelius", source: "Meditations 7.8"),
        Reflection(text: "In the morning when thou risest unwillingly, let this thought be present: I am rising to the work of a human being.",
                   author: "Marcus Aurelius", source: "Meditations 5.1"),
        Reflection(text: "The perfection of moral character consists in this, in passing every day as the last, and in being neither violently excited nor torpid nor playing the hypocrite.",
                   author: "Marcus Aurelius", source: "Meditations 7.69"),
        Reflection(text: "The best way of avenging thyself is not to become like the wrong doer.",
                   author: "Marcus Aurelius", source: "Meditations 6.6"),
        Reflection(text: "Do not act as if thou wert going to live ten thousand years. Death hangs over thee. While thou livest, while it is in thy power, be good.",
                   author: "Marcus Aurelius", source: "Meditations 4.17"),
        Reflection(text: "For nowhere either with more quiet or more freedom from trouble does a man retire than into his own soul.",
                   author: "Marcus Aurelius", source: "Meditations 4.3"),
        Reflection(text: "The present is the only thing of which a man can be deprived, if it is true that this is the only thing which he has.",
                   author: "Marcus Aurelius", source: "Meditations 2.14"),
        Reflection(text: "Thy present opinion founded on understanding, and thy present conduct directed to social good, and thy present disposition of contentment with everything which happens: that is enough.",
                   author: "Marcus Aurelius", source: "Meditations 9.6"),

        // Seneca, Moral Letters to Lucilius and On the Shortness of Life
        Reflection(text: "Hold every hour in your grasp. Lay hold of to-day's task, and you will not need to depend so much upon to-morrow's.",
                   author: "Seneca", source: "Letters 1"),
        Reflection(text: "Nothing, Lucilius, is ours, except time.",
                   author: "Seneca", source: "Letters 1"),
        Reflection(text: "Everywhere means nowhere.",
                   author: "Seneca", source: "Letters 2"),
        Reflection(text: "It is not the man who has too little, but the man who craves more, that is poor.",
                   author: "Seneca", source: "Letters 2"),
        Reflection(text: "There are more things, Lucilius, likely to frighten us than there are to crush us; we suffer more often in imagination than in reality.",
                   author: "Seneca", source: "Letters 13"),
        Reflection(text: "You need a change of soul rather than a change of climate.",
                   author: "Seneca", source: "Letters 28"),
        Reflection(text: "If one does not know to which port one is sailing, no wind is favourable.",
                   author: "Seneca", source: "Letters 71"),
        Reflection(text: "Begin at once to live, and count each separate day as a separate life.",
                   author: "Seneca", source: "Letters 101"),

        // Epictetus, Enchiridion and Discourses
        Reflection(text: "Some things are in our control and others not.",
                   author: "Epictetus", source: "Enchiridion 1"),
        Reflection(text: "Men are disturbed not by things, but by the principles and notions which they form concerning things.",
                   author: "Epictetus", source: "Enchiridion 5"),
        Reflection(text: "Don't demand that things happen as you wish, but wish them to happen as they do happen, and you will go on well.",
                   author: "Epictetus", source: "Enchiridion 8"),
        Reflection(text: "First say to yourself what you would be; and then do what you have to do.",
                   author: "Epictetus", source: "Discourses 3.23"),
    ]

    private static let deckKey = "reflections.deck.v1"
    private static let positionKey = "reflections.position.v1"

    /// The next reflection. With favourites preferred, about one breath in three draws from them;
    /// otherwise it comes from a shuffled deck, so none repeats until every one has been shown.
    static func next(journal: Journal? = nil) -> Reflection {
        if let journal, journal.preferFavourites, !journal.favourites.isEmpty, Int.random(in: 0..<3) == 0,
           let pick = journal.favourites.randomElement() {
            return pick
        }
        return nextFromDeck()
    }

    static var seenCount: Int {
        min(all.count, UserDefaults.standard.integer(forKey: positionKey))
    }

    private static func nextFromDeck() -> Reflection {
        let d = UserDefaults.standard
        var deck = (d.array(forKey: deckKey) as? [Int]) ?? []
        var position = d.integer(forKey: positionKey)
        if deck.count != all.count || position >= deck.count {
            let last = deck.indices.contains(position - 1) ? deck[position - 1] : nil
            deck = Array(all.indices).shuffled()
            if let last, deck.first == last, deck.count > 1 { deck.swapAt(0, deck.count - 1) }
            position = 0
        }
        let pick = all[deck[position]]
        d.set(deck, forKey: deckKey)
        d.set(position + 1, forKey: positionKey)
        return pick
    }
}
