import Settings
import Testing

@testable import LibraryBrowser

private final class Clock {
    var seconds = 100.0
}

@Test func aPauseStartsANewQuery() {
    let clock = Clock()
    let select = TypeSelect(now: { clock.seconds })
    #expect(select.add("b") == "b")
    clock.seconds += 0.5
    #expect(select.add("e") == "be")
    #expect(select.isTyping)
    clock.seconds += TypeSelect.resetSeconds
    #expect(!select.isTyping)
    #expect(select.add("c") == "c")
    select.reset()
    #expect(select.add("r") == "r")
    #expect(select.add("r") == "rr")
}

@Test func theFirstRowStartingWithTheQueryWinsIgnoringCaseAndAccents() {
    let names = ["Abba", "Résumé", "rr-notes", "Radiohead", "resume"]
    #expect(TypeSelect.firstIndex(startingWith: "re", in: names) == 1)
    #expect(TypeSelect.firstIndex(startingWith: "RA", in: names) == 3)
    #expect(TypeSelect.firstIndex(startingWith: "rr", in: names) == 2)
    #expect(TypeSelect.firstIndex(startingWith: "z", in: names) == nil)
}

/// The ASCII path folds exactly as Foundation does, for every ASCII character and mixes of them.
@Test func asciiFoldsAsFoundationDoes() {
    let characters = (0..<0x80).map { String(UnicodeScalar(UInt8($0))) }
    for character in characters {
        #expect(TypeSelect.fold(character) == TypeSelect.foldingAny(character), "\(character)")
    }
    let printable = characters[0x20..<0x7F].joined()
    #expect(TypeSelect.fold(printable) == TypeSelect.foldingAny(printable))
    for text in ["AC/DC", "The B-52's", "Sigur Rós", "", "MiXeD 123 ~^`"] {
        #expect(TypeSelect.fold(text) == TypeSelect.foldingAny(text), "\(text)")
    }
}
