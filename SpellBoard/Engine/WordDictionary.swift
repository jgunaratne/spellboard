import Foundation

public final class WordDictionary: Sendable {
  public static let shared = WordDictionary()

  private let words: Set<String>
  public let isLoaded: Bool

  private init() {
    let url =
      Bundle.main.url(forResource: "words", withExtension: "txt")
      ?? Bundle.main.url(forResource: "words", withExtension: "txt", subdirectory: "Resources")

    guard let fileURL = url,
          let contents = try? String(contentsOf: fileURL, encoding: .utf8)
    else {
      self.words = []
      self.isLoaded = false
      return
    }

    var set = Set<String>()
    set.reserveCapacity(65_000)
    contents.enumerateLines { line, _ in
      let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
      if !trimmed.isEmpty {
        set.insert(trimmed)
      }
    }
    self.words = set
    self.isLoaded = !set.isEmpty
  }

  public var wordCount: Int {
    words.count
  }

  public func isValid(_ word: String) -> Bool {
    guard isLoaded else { return true }
    return words.contains(word.uppercased())
  }
}
