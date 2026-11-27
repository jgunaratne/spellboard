import Foundation

public struct ComputerPlacement: Sendable {
  public let tileID: UUID
  public let position: BoardPosition
  public let assignedBlankLetter: Character?
}

public enum ComputerDecision: Sendable {
  case play(placements: [ComputerPlacement], primaryWord: String, score: Int)
  case swap(tileIDs: [UUID])
  case pass
}

/// Snapshot of board state safe to evaluate on a background thread.
public struct BoardSnapshot: Sendable {
  public struct Cell: Sendable {
    public let letter: Character
    public let points: Int
  }

  public let grid: [[Cell?]]
  public let bonusGrid: [[BonusType]]
  public let rack: [RackTile]
  public let bagCount: Int
  public let hasCommittedTiles: Bool

  public struct RackTile: Sendable {
    public let id: UUID
    public let letter: Character?
    public let points: Int
  }
}

public enum ComputerOpponent {
  private static let boardSize = WordGameEngine.boardSize
  private static let bingoBonus = WordGameEngine.bingoBonus

  public static func chooseMove(
    snapshot: BoardSnapshot,
    difficulty: AIDifficulty,
    dictionary: WordDictionary = .shared
  ) -> ComputerDecision {
    let candidates = findCandidateMoves(snapshot: snapshot, dictionary: dictionary)

    if !candidates.isEmpty {
      let sorted = candidates.sorted { $0.score < $1.score }
      let chosen: CandidateMove
      switch difficulty {
      case .easy:
        // Pick a friendly lower-scoring word (prefer shorter words)
        let easyPool = sorted.filter { $0.word.count <= 5 }
        let pool = easyPool.isEmpty ? sorted : easyPool
        let upperBound = max(1, Int(Double(pool.count) * 0.40))
        chosen = pool[Int.random(in: 0..<upperBound)]

      case .medium:
        // Pick from the 55th to 85th percentile for a balanced challenge
        let low = Int(Double(sorted.count - 1) * 0.55)
        let high = Int(Double(sorted.count - 1) * 0.85)
        chosen = sorted[Int.random(in: low...max(low, high))]

      case .hard:
        // Always play the highest-scoring move found
        chosen = sorted.last!
      }
      return .play(placements: chosen.placements, primaryWord: chosen.word, score: chosen.score)
    }

    // No legal word found: swap weak tiles if bag permits, otherwise pass
    if snapshot.bagCount >= WordGameEngine.rackCapacity && !snapshot.rack.isEmpty {
      let nonBlanks = snapshot.rack.filter { $0.letter != nil }
      let toSwap = nonBlanks.prefix(min(5, nonBlanks.count)).map(\.id)
      if !toSwap.isEmpty {
        return .swap(tileIDs: toSwap)
      }
    }
    return .pass
  }

  // MARK: - Candidate Search

  private struct CandidateMove {
    let placements: [ComputerPlacement]
    let word: String
    let score: Int
  }

  private static func findCandidateMoves(
    snapshot: BoardSnapshot,
    dictionary: WordDictionary
  ) -> [CandidateMove] {
    guard !snapshot.rack.isEmpty, dictionary.isLoaded else { return [] }

    var rackCounts = [Int](repeating: 0, count: 26)
    var blankCount = 0
    for tile in snapshot.rack {
      if let ch = tile.letter, let idx = letterIndex(ch) {
        rackCounts[idx] += 1
      } else {
        blankCount += 1
      }
    }

    var results: [CandidateMove] = []
    results.reserveCapacity(256)

    // Opening move on empty board: scan words formable purely from rack & place across (7, 7)
    if !snapshot.hasCommittedTiles {
      for word in dictionary.allWords {
        let len = word.count
        guard len >= 2 && len <= snapshot.rack.count else { continue }
        guard canForm(word: word, available: rackCounts, blanks: blankCount) else { continue }

        let chars = Array(word)
        let minCol = max(0, 7 - len + 1)
        let maxCol = min(7, boardSize - len)
        for startCol in minCol...maxCol {
          if let move = evaluatePlacement(
            chars: chars,
            startRow: 7,
            startCol: startCol,
            horizontal: true,
            snapshot: snapshot,
            dictionary: dictionary
          ) {
            results.append(move)
          }
        }
        if results.count >= 450 { break }
      }
      return results
    }

    // Subsequent moves: scan active rows and columns
    let activeRows = activeLineIndices(grid: snapshot.grid, horizontal: true)
    let activeCols = activeLineIndices(grid: snapshot.grid, horizontal: false)

    for row in activeRows {
      searchLine(
        lineIndex: row,
        horizontal: true,
        rackCounts: rackCounts,
        blankCount: blankCount,
        snapshot: snapshot,
        dictionary: dictionary,
        results: &results
      )
      if results.count >= 600 { break }
    }

    for col in activeCols {
      searchLine(
        lineIndex: col,
        horizontal: false,
        rackCounts: rackCounts,
        blankCount: blankCount,
        snapshot: snapshot,
        dictionary: dictionary,
        results: &results
      )
      if results.count >= 900 { break }
    }

    return results
  }

  private static func activeLineIndices(grid: [[BoardSnapshot.Cell?]], horizontal: Bool) -> [Int] {
    var active = Set<Int>()
    for r in 0..<boardSize {
      for c in 0..<boardSize where grid[r][c] != nil {
        let idx = horizontal ? r : c
        active.insert(idx)
        if idx > 0 { active.insert(idx - 1) }
        if idx < boardSize - 1 { active.insert(idx + 1) }
      }
    }
    return Array(active).sorted()
  }

  private static func searchLine(
    lineIndex: Int,
    horizontal: Bool,
    rackCounts: [Int],
    blankCount: Int,
    snapshot: BoardSnapshot,
    dictionary: WordDictionary,
    results: inout [CandidateMove]
  ) {
    // Build combined letter availability (rack + existing tiles on this line)
    var lineCounts = rackCounts
    var lineHasAnchor = [Bool](repeating: false, count: boardSize)
    var anyAnchor = false

    for i in 0..<boardSize {
      let r = horizontal ? lineIndex : i
      let c = horizontal ? i : lineIndex
      if let cell = snapshot.grid[r][c], let idx = letterIndex(cell.letter) {
        lineCounts[idx] += 1
        lineHasAnchor[i] = true
        anyAnchor = true
      } else {
        // Check orthogonal neighbors for anchor
        let n1 = horizontal ? (r - 1, c) : (r, c - 1)
        let n2 = horizontal ? (r + 1, c) : (r, c + 1)
        if (n1.0 >= 0 && n1.1 >= 0 && snapshot.grid[n1.0][n1.1] != nil)
          || (n2.0 < boardSize && n2.1 < boardSize && snapshot.grid[n2.0][n2.1] != nil)
        {
          lineHasAnchor[i] = true
          anyAnchor = true
        }
      }
    }
    guard anyAnchor else { return }

    var lineFound = 0
    for word in dictionary.allWords {
      let len = word.count
      guard len >= 2 && len <= boardSize else { continue }
      guard canForm(word: word, available: lineCounts, blanks: blankCount) else { continue }

      let chars = Array(word)
      let maxStart = boardSize - len
      for start in 0...maxStart {
        // Quick boundary check: cell before start and after end must be empty
        if start > 0 {
          let br = horizontal ? lineIndex : (start - 1)
          let bc = horizontal ? (start - 1) : lineIndex
          if snapshot.grid[br][bc] != nil { continue }
        }
        if start + len < boardSize {
          let ar = horizontal ? lineIndex : (start + len)
          let ac = horizontal ? (start + len) : lineIndex
          if snapshot.grid[ar][ac] != nil { continue }
        }

        // Quick anchor + existing-tile match check
        var touchesAnchor = false
        var placesNewTile = false
        var matchesBoard = true
        for offset in 0..<len {
          let posIdx = start + offset
          if lineHasAnchor[posIdx] { touchesAnchor = true }
          let r = horizontal ? lineIndex : posIdx
          let c = horizontal ? posIdx : lineIndex
          if let existing = snapshot.grid[r][c] {
            if existing.letter != chars[offset] {
              matchesBoard = false
              break
            }
          } else {
            placesNewTile = true
          }
        }
        guard matchesBoard && touchesAnchor && placesNewTile else { continue }

        let startRow = horizontal ? lineIndex : start
        let startCol = horizontal ? start : lineIndex
        if let move = evaluatePlacement(
          chars: chars,
          startRow: startRow,
          startCol: startCol,
          horizontal: horizontal,
          snapshot: snapshot,
          dictionary: dictionary
        ) {
          results.append(move)
          lineFound += 1
          if lineFound >= 85 { return }
        }
      }
    }
  }

  private static func evaluatePlacement(
    chars: [Character],
    startRow: Int,
    startCol: Int,
    horizontal: Bool,
    snapshot: BoardSnapshot,
    dictionary: WordDictionary
  ) -> CandidateMove? {
    let dRow = horizontal ? 0 : 1
    let dCol = horizontal ? 1 : 0

    var availableRack = snapshot.rack
    var placements: [ComputerPlacement] = []
    var mainRawPoints = 0
    var mainWordMultiplier = 1
    var crossWordsScore = 0

    for (offset, ch) in chars.enumerated() {
      let r = startRow + dRow * offset
      let c = startCol + dCol * offset
      if let existing = snapshot.grid[r][c] {
        if existing.letter != ch { return nil }
        mainRawPoints += existing.points
      } else {
        // Consume matching tile or blank from rack
        let pickedIndex: Int
        let usedBlank: Bool
        if let exactIdx = availableRack.firstIndex(where: { $0.letter == ch }) {
          pickedIndex = exactIdx
          usedBlank = false
        } else if let blankIdx = availableRack.firstIndex(where: { $0.letter == nil }) {
          pickedIndex = blankIdx
          usedBlank = true
        } else {
          return nil
        }

        let tile = availableRack.remove(at: pickedIndex)
        let bonus = snapshot.bonusGrid[r][c]
        let tilePoints = tile.points
        mainRawPoints += tilePoints * bonus.letterMultiplier
        mainWordMultiplier *= bonus.wordMultiplier

        placements.append(
          ComputerPlacement(
            tileID: tile.id,
            position: BoardPosition(row: r, col: c),
            assignedBlankLetter: usedBlank ? ch : nil
          )
        )

        // Validate perpendicular cross-word if any orthogonal neighbor exists
        if let crossScore = evaluateCrossWord(
          atRow: r,
          col: c,
          letter: ch,
          tilePoints: tilePoints,
          bonus: bonus,
          horizontal: !horizontal,
          snapshot: snapshot,
          dictionary: dictionary
        ) {
          if crossScore < 0 { return nil } // Invalid cross-word
          crossWordsScore += crossScore
        }
      }
    }

    guard !placements.isEmpty else { return nil }
    let mainScore = mainRawPoints * mainWordMultiplier
    let bingo = placements.count == WordGameEngine.rackCapacity ? bingoBonus : 0
    return CandidateMove(
      placements: placements,
      word: String(chars),
      score: mainScore + crossWordsScore + bingo
    )
  }

  /// Returns `nil` if no perpendicular word (length 1), `-1` if invalid word, or positive score if valid.
  private static func evaluateCrossWord(
    atRow row: Int,
    col: Int,
    letter: Character,
    tilePoints: Int,
    bonus: BonusType,
    horizontal: Bool,
    snapshot: BoardSnapshot,
    dictionary: WordDictionary
  ) -> Int? {
    let dRow = horizontal ? 0 : 1
    let dCol = horizontal ? 1 : 0

    var r = row - dRow
    var c = col - dCol
    var prefix: [(Character, Int)] = []
    while r >= 0 && c >= 0, let cell = snapshot.grid[r][c] {
      prefix.append((cell.letter, cell.points))
      r -= dRow
      c -= dCol
    }

    r = row + dRow
    c = col + dCol
    var suffix: [(Character, Int)] = []
    while r < boardSize && c < boardSize, let cell = snapshot.grid[r][c] {
      suffix.append((cell.letter, cell.points))
      r += dRow
      c += dCol
    }

    guard !prefix.isEmpty || !suffix.isEmpty else { return nil }

    var wordChars: [Character] = []
    var rawPoints = 0
    for item in prefix.reversed() {
      wordChars.append(item.0)
      rawPoints += item.1
    }
    wordChars.append(letter)
    rawPoints += tilePoints * bonus.letterMultiplier
    for item in suffix {
      wordChars.append(item.0)
      rawPoints += item.1
    }

    let word = String(wordChars)
    guard dictionary.isValid(word) else { return -1 }
    return rawPoints * bonus.wordMultiplier
  }

  private static func canForm(word: String, available: [Int], blanks: Int) -> Bool {
    var needed = [Int](repeating: 0, count: 26)
    var blanksLeft = blanks
    for scalar in word.unicodeScalars {
      let v = Int(scalar.value) - 65
      guard v >= 0 && v < 26 else { return false }
      needed[v] += 1
      if needed[v] > available[v] {
        if blanksLeft > 0 {
          blanksLeft -= 1
        } else {
          return false
        }
      }
    }
    return true
  }

  private static func letterIndex(_ ch: Character) -> Int? {
    guard let scalar = ch.unicodeScalars.first else { return nil }
    let v = Int(scalar.value) - 65
    return (v >= 0 && v < 26) ? v : nil
  }
}
