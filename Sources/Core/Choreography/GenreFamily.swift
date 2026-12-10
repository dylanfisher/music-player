/// The families of music a track's genre and styles tags name, and what each says of the track
/// before a note is heard (ADR 0248). One table: each family's words and its prior. Only the
/// genre and styles fields are read, never the artist or the title, since an artist called
/// "peakgabber" can make ambient music; a genre none of the words match, such as "Electronic",
/// gives no prior.
package enum GenreFamily: String, CaseIterable {
    case ambient, downtempo, house, techno
    case hardTechno = "hard techno"
    case trance
    case drumAndBass = "drum and bass"
    case dubstep, rock, metal, pop, jazz, classical

    /// The words and phrases that name it, lowercased, as the normalized tag spells them:
    /// separators as spaces and "&" and "n" between words as "and".
    var words: [String] {
        switch self {
        case .ambient:
            [
                "ambient", "drone", "new age", "dark ambient", "field recording", "soundscape",
                "meditation", "space music", "minimalism", "dungeon synth",
            ]
        case .downtempo:
            ["downtempo", "trip hop", "chillout", "chill out", "lounge", "dub", "idm", "lo fi"]
        case .house: ["house", "deep house", "tech house", "garage", "disco", "nu disco"]
        case .techno:
            ["techno", "minimal", "acid", "electro", "ebm", "detroit techno"]
        case .hardTechno:
            [
                "hard techno", "industrial", "hardcore", "gabber", "hardstyle", "schranz",
                "noise", "power electronics", "frenchcore", "speedcore",
            ]
        case .trance: ["trance", "psytrance", "psy trance", "goa", "progressive trance"]
        case .drumAndBass:
            ["drum and bass", "dnb", "jungle", "breakcore", "breakbeat", "breaks", "neurofunk"]
        case .dubstep:
            [
                "dubstep", "bass music", "uk bass", "trap", "riddim", "brostep", "grime",
                "future bass",
            ]
        case .rock: ["rock", "punk", "grunge", "indie", "shoegaze", "post rock"]
        case .metal: ["metal", "black metal", "death metal", "doom", "thrash", "metalcore"]
        case .pop: ["pop", "synth pop", "synthpop", "r and b", "rnb", "hip hop", "rap", "soul"]
        case .jazz: ["jazz", "funk", "blues", "fusion", "bossa nova", "bebop", "hard bop"]
        case .classical:
            [
                "classical", "orchestral", "piano", "chamber", "opera", "baroque",
                "contemporary classical", "modern classical", "folk", "acoustic", "neoclassical",
            ]
        }
    }

    /// The drops prior from which a family is known for its drops: dubstep, trance, drum and
    /// bass. The director prepares their drops longer and hits them harder (ADR 0249).
    static let dropLedPrior: Float = 0.6

    /// What the family says of a track, before it's heard.
    var prior: TrackCharacter.Traits {
        switch self {
        case .ambient: Self.traits(0.05, 0.1, 0.05, 0.95)
        case .downtempo: Self.traits(0.25, 0.35, 0.2, 0.6)
        case .house: Self.traits(0.45, 0.6, 0.45, 0.2)
        case .techno: Self.traits(0.75, 0.7, 0.4, 0.1)
        case .hardTechno: Self.traits(0.95, 0.9, 0.5, 0)
        case .trance: Self.traits(0.6, 0.8, 0.8, 0.1)
        case .drumAndBass: Self.traits(0.7, 0.95, 0.6, 0.05)
        case .dubstep: Self.traits(0.8, 0.5, 1, 0.05)
        case .rock: Self.traits(0.55, 0.6, 0.25, 0.15)
        case .metal: Self.traits(0.85, 0.7, 0.3, 0.05)
        case .pop: Self.traits(0.4, 0.5, 0.35, 0.25)
        case .jazz: Self.traits(0.3, 0.5, 0.15, 0.35)
        case .classical: Self.traits(0.1, 0.3, 0.2, 0.7)
        }
    }

    private static func traits(_ hardness: Float, _ pace: Float, _ drops: Float, _ calm: Float)
        -> TrackCharacter.Traits
    {
        TrackCharacter.Traits(hardness: hardness, pace: pace, drops: drops, calm: calm)
    }

    /// Every phrase with its family, longest first, so "hard techno" is read before "techno"
    /// and "drum and bass" before "bass".
    private static let phrases: [(phrase: String, family: GenreFamily)] =
        allCases.flatMap { family in family.words.map { (" \($0) ", family) } }
        .sorted { $0.phrase.count > $1.phrase.count }

    /// The characters that separate a tag's items: "House/Techno" names two families.
    static let separators: Set<Character> = [",", ";", "/", "|"]
    /// The most characters of a tag read, so a broken one can't take long.
    static let longestTag = 1000

    /// The families `genre` and `styles` name, in the table's order, each once. A phrase,
    /// once read, isn't read again inside a longer one. Within one item the last family named
    /// is the one, as a compound's head word says what it is: "Drone Metal" is metal, not
    /// halfway between ambient and metal.
    package static func families(genre: String?, styles: String?) -> [GenreFamily] {
        var found: Set<GenreFamily> = []
        for tag in [genre, styles].compactMap({ $0?.prefix(longestTag) }) {
            for item in tag.split(whereSeparator: separators.contains) {
                found.formUnion(head(of: String(item)))
            }
        }
        return allCases.filter(found.contains)
    }

    /// The dance families a calm word before them softens, and the families that soften:
    /// "Dub Techno", "Ambient House" and "Ambient Techno" are calmer than techno or house, so
    /// they read as both. "Drone Metal" is still metal.
    static let softened: Set<GenreFamily> = [.house, .techno, .trance, .dubstep, .drumAndBass]
    static let softening: Set<GenreFamily> = [.ambient, .downtempo]

    /// The family of the last phrase `item` names, with a softening family named before it;
    /// none for none.
    private static func head(of item: String) -> [GenreFamily] {
        var text = normalized(item)
        var named: [(at: Int, family: GenreFamily)] = []
        for (phrase, family) in phrases {
            while let range = text.range(of: phrase) {
                named.append((text.distance(from: text.startIndex, to: range.lowerBound), family))
                text.replaceSubrange(range, with: " | ")
            }
        }
        guard let last = named.max(by: { $0.at < $1.at }) else { return [] }
        guard softened.contains(last.family) else { return [last.family] }
        return [last.family]
            + named.filter { $0.at < last.at && softening.contains($0.family) }.map(\.family)
    }

    /// `text` lowercased, every character but letters and digits a space, "&" and a lone
    /// "n" between words "and", padded and with single spaces, so a phrase matches only whole
    /// words.
    static func normalized(_ text: String) -> String {
        let spaced = text.lowercased().replacingOccurrences(of: "&", with: " and ")
            .map { $0.isLetter || $0.isNumber ? $0 : " " }
        let words = String(spaced).split(separator: " ").map { $0 == "n" ? "and" : String($0) }
        return " " + words.joined(separator: " ") + " "
    }
}
