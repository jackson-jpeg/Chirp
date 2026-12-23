import Testing
@testable import Chirp

/// Chat's "Heard by all N" means everyone in the birdhouse now heard the text.
@Suite("Chat's Heard by all")
struct HeardByTests {
    @Test("Everyone here heard it")
    func all() {
        #expect(ChatOutgoingRow.heardByAll(["maya", "jon", "priya"], others: ["maya", "jon", "priya"]))
        #expect(ChatOutgoingRow.heardByAll(["maya", "jon", "sam"], others: ["maya", "jon"]))   // Sam left since
    }

    @Test("As many people, but not the same ones")
    func notAll() {
        // Sam heard it and left; Priya came after and never got it.
        #expect(!ChatOutgoingRow.heardByAll(["maya", "jon", "sam"], others: ["maya", "jon", "priya"]))
        #expect(!ChatOutgoingRow.heardByAll(["maya"], others: ["maya"]))   // one friend: say the name
        #expect(!ChatOutgoingRow.heardByAll([], others: []))
    }
}
