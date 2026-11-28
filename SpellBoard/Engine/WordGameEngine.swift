import Foundation
import Observation

@Observable
public final class WordGameEngine {
  public static let boardSize = BoardPosition.boardSize
  public static let rackCapacity = 7
  public static let bingoBonus = 50

  public private(set) var board: [[PlacedTile?]]
  public let bonusGrid: [[BonusType]]
  public private(set) var players: [Player] = []
  public private(set) var currentPlayerIndex: Int = 0
  public private(set) var bag: [Tile] = []
  public private(set) var moveHistory: [MoveRecord] = []
  public private(set) var turnNumber: Int = 1
  public private(set) var consecutivePasses: Int = 0
  public private(set) var lastCommittedTurn: Int = 0
  public private(set) var lastCommittedByComputer: Bool = false
  /// Animated 1.0 -> 0.0 fade intensity for tiles just placed by the computer.
  public var computerHighlightIntensity: Double = 0.0

  public var strictDictionary: Bool = true
  public var usePassCurtain: Bool = false
  public var tabletopFaceToFace: Bool = true
  public var isVsComputer: Bool = false
  public var aiDifficulty: AIDifficulty = .medium
  public var isComputerThinking: Bool = false
  /// Minutes per player (0 = untimed).
  public var timeLimitMinutes: Int = 0
  public var isTimerPaused: Bool = false

  public var selectedRackTileID: UUID? = nil
  public var pendingBlankPosition: BoardPosition? = nil
  public var isShowingPassCurtain: Bool = false
  public var isGameOver: Bool = false
  public var endSummary: GameEndSummary? = nil
  public var bannerMessage: String? = nil

  private let dictionary: WordDictionary

  public init(dictionary: WordDictionary = .shared) {
    self.dictionary = dictionary
    self.bonusGrid = Self.makeOfficialBonusGrid()
    self.board = Array(
      repeating: Array(repeating: nil, count: Self.boardSize),
      count: Self.boardSize
    )
    startNewGame(
      playerNames: ["Player 1", "Player 2"],
      strictDictionary: true,
      usePassCurtain: false,
      tabletopFaceToFace: true
    )
    self.isShowingPassCurtain = false
  }

  public var isTabletopTwoPlayerActive: Bool {
    tabletopFaceToFace && players.count == 2 && !isVsComputer
  }

  public var isComputerTurn: Bool {
    !isGameOver && players.indices.contains(currentPlayerIndex) && players[currentPlayerIndex].isComputer
  }

  public var currentPlayer: Player {
    players[currentPlayerIndex]
  }

  public var pendingPlacements: [PlacedTile] {
    var result: [PlacedTile] = []
    for row in 0..<Self.boardSize {
      for col in 0..<Self.boardSize {
        if let cell = board[row][col], !cell.isCommitted {
          result.append(cell)
        }
      }
    }
    return result
  }

  public var hasAnyCommittedTiles: Bool {
    for row in 0..<Self.boardSize {
      for col in 0..<Self.boardSize {
        if let cell = board[row][col], cell.isCommitted {
          return true
        }
      }
    }
    return false
  }

  public var canSwapTiles: Bool {
    bag.count >= Self.rackCapacity && pendingPlacements.isEmpty && !isGameOver
  }

  // MARK: - Game Setup

  public func startNewGame(
    playerNames: [String],
    strictDictionary: Bool,
    usePassCurtain: Bool,
    tabletopFaceToFace: Bool = true,
    timeLimitMinutes: Int = 0,
    vsComputer: Bool = false,
    aiDifficulty: AIDifficulty = .medium
  ) {
    self.strictDictionary = strictDictionary
    self.isVsComputer = vsComputer
    self.aiDifficulty = aiDifficulty
    self.isComputerThinking = false
    self.timeLimitMinutes = max(0, timeLimitMinutes)
    self.isTimerPaused = false
    self.board = Array(
      repeating: Array(repeating: nil, count: Self.boardSize),
      count: Self.boardSize
    )
    self.bag = Self.makeOfficialTileBag().shuffled()
    let initialSeconds = self.timeLimitMinutes * 60

    if vsComputer {
      let humanRaw = (playerNames.first ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
      let humanName = humanRaw.isEmpty ? "You" : humanRaw
      self.tabletopFaceToFace = false
      self.usePassCurtain = false

      var human = Player(name: humanName, accent: .emerald, remainingSeconds: initialSeconds, isComputer: false)
      human.rack = drawTiles(count: Self.rackCapacity)
      var ai = Player(
        name: "Computer (\(aiDifficulty.rawValue))",
        accent: .cobalt,
        remainingSeconds: initialSeconds,
        isComputer: true
      )
      ai.rack = drawTiles(count: Self.rackCapacity)
      self.players = [human, ai]
    } else {
      let sanitizedNames = playerNames
        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        .enumerated()
        .map { idx, name in name.isEmpty ? "Player \(idx + 1)" : name }
      let finalNames = sanitizedNames.count >= 2 ? Array(sanitizedNames.prefix(4)) : ["Player 1", "Player 2"]

      self.tabletopFaceToFace = tabletopFaceToFace && finalNames.count == 2
      self.usePassCurtain = self.tabletopFaceToFace ? false : usePassCurtain
      self.players = finalNames.enumerated().map { idx, name in
        let accent = PlayerAccent(rawValue: idx % PlayerAccent.allCases.count) ?? .emerald
        var player = Player(name: name, accent: accent, remainingSeconds: initialSeconds, isComputer: false)
        player.rack = drawTiles(count: Self.rackCapacity)
        return player
      }
    }
    self.currentPlayerIndex = 0
    self.moveHistory = []
    self.turnNumber = 1
    self.consecutivePasses = 0
    self.lastCommittedTurn = 0
    self.lastCommittedByComputer = false
    self.computerHighlightIntensity = 0.0
    self.selectedRackTileID = nil
    self.pendingBlankPosition = nil
    self.isGameOver = false
    self.endSummary = nil
    self.bannerMessage = nil
    self.isShowingPassCurtain = self.usePassCurtain
  }

  // MARK: - Rack & Board Placement

  public func selectRackTile(_ tileID: UUID) {
    if selectedRackTileID == tileID {
      selectedRackTileID = nil
    } else {
      selectedRackTileID = tileID
    }
  }

  public func placeTile(_ tileID: UUID, at position: BoardPosition) {
    guard position.isValid, !isGameOver else { return }
    guard board[position.row][position.col] == nil else { return }

    if let rackIdx = players[currentPlayerIndex].rack.firstIndex(where: { $0.id == tileID }) {
      var tile = players[currentPlayerIndex].rack.remove(at: rackIdx)
      if tile.isBlank {
        tile.assignedLetter = nil
      }
      board[position.row][position.col] = PlacedTile(
        tile: tile,
        position: position,
        isCommitted: false,
        playedTurn: turnNumber
      )
      selectedRackTileID = nil
      bannerMessage = nil
      if tile.isBlank {
        pendingBlankPosition = position
      }
    } else if let existing = findPendingTile(id: tileID) {
      moveUncommittedTile(from: existing.position, to: position)
    }
  }

  public func moveUncommittedTile(from source: BoardPosition, to destination: BoardPosition) {
    guard source.isValid, destination.isValid, source != destination, !isGameOver else { return }
    guard let placed = board[source.row][source.col], !placed.isCommitted else { return }
    guard board[destination.row][destination.col] == nil else { return }

    board[source.row][source.col] = nil
    board[destination.row][destination.col] = PlacedTile(
      tile: placed.tile,
      position: destination,
      isCommitted: false,
      playedTurn: turnNumber
    )
    bannerMessage = nil
  }

  public func assignBlankLetter(_ letter: Character, at position: BoardPosition) {
    guard position.isValid else { return }
    guard var placed = board[position.row][position.col], !placed.isCommitted, placed.tile.isBlank else {
      return
    }
    placed.tile.assignedLetter = Character(String(letter).uppercased())
    board[position.row][position.col] = placed
    if pendingBlankPosition == position {
      pendingBlankPosition = nil
    }
  }

  public func returnTileToRack(at position: BoardPosition) {
    guard position.isValid else { return }
    guard var placed = board[position.row][position.col], !placed.isCommitted else { return }
    board[position.row][position.col] = nil
    if placed.tile.isBlank {
      placed.tile.assignedLetter = nil
    }
    players[currentPlayerIndex].rack.append(placed.tile)
    if pendingBlankPosition == position {
      pendingBlankPosition = nil
    }
    bannerMessage = nil
  }

  public func recallAllPendingTiles() {
    for row in 0..<Self.boardSize {
      for col in 0..<Self.boardSize {
        if var placed = board[row][col], !placed.isCommitted {
          board[row][col] = nil
          if placed.tile.isBlank {
            placed.tile.assignedLetter = nil
          }
          players[currentPlayerIndex].rack.append(placed.tile)
        }
      }
    }
    pendingBlankPosition = nil
    selectedRackTileID = nil
    bannerMessage = nil
  }

  public func shuffleRack(forPlayerIndex index: Int? = nil) {
    let target = index ?? currentPlayerIndex
    guard players.indices.contains(target) else { return }
    players[target].rack.shuffle()
  }

  public func reorderRack(forPlayerIndex index: Int? = nil, draggedID: UUID, onto targetID: UUID) {
    let target = index ?? currentPlayerIndex
    guard players.indices.contains(target), draggedID != targetID else { return }
    var rack = players[target].rack
    guard let fromIndex = rack.firstIndex(where: { $0.id == draggedID }),
          let toIndex = rack.firstIndex(where: { $0.id == targetID })
    else { return }
    let tile = rack.remove(at: fromIndex)
    rack.insert(tile, at: toIndex)
    players[target].rack = rack
  }

  public func revealCurrentPlayerRack() {
    isShowingPassCurtain = false
  }

  // MARK: - Computer Opponent Integration

  public func makeBoardSnapshot() -> BoardSnapshot {
    let grid: [[BoardSnapshot.Cell?]] = board.map { row in
      row.map { placed in
        guard let placed, placed.isCommitted, let ch = placed.tile.effectiveLetter else { return nil }
        return BoardSnapshot.Cell(letter: ch, points: placed.tile.points)
      }
    }
    let rack = currentPlayer.rack.map {
      BoardSnapshot.RackTile(id: $0.id, letter: $0.letter, points: $0.points)
    }
    return BoardSnapshot(
      grid: grid,
      bonusGrid: bonusGrid,
      rack: rack,
      bagCount: bag.count,
      hasCommittedTiles: hasAnyCommittedTiles
    )
  }

  public func applyComputerDecision(_ decision: ComputerDecision) {
    guard isComputerTurn else { return }
    isComputerThinking = false

    switch decision {
    case let .play(placements, _, _):
      recallAllPendingTiles()
      for step in placements {
        placeTile(step.tileID, at: step.position)
        if let blankLetter = step.assignedBlankLetter {
          assignBlankLetter(blankLetter, at: step.position)
        }
      }
      if !commitCurrentMove() {
        // Safety fallback if anything unexpectedly invalidated the move
        recallAllPendingTiles()
        passTurn()
      }

    case let .swap(tileIDs):
      if !swapTiles(Set(tileIDs)) {
        passTurn()
      }

    case .pass:
      passTurn()
    }
  }

  // MARK: - Per-Player Timer

  public var isTimerEnabled: Bool {
    timeLimitMinutes > 0
  }

  public func toggleTimerPause() {
    guard isTimerEnabled && !isGameOver else { return }
    isTimerPaused.toggle()
  }

  public func tickTimer() {
    guard isTimerEnabled, !isTimerPaused, !isGameOver, !isShowingPassCurtain else { return }
    guard players.indices.contains(currentPlayerIndex) else { return }
    if players[currentPlayerIndex].remainingSeconds > 0 {
      players[currentPlayerIndex].remainingSeconds -= 1
    }
    if players[currentPlayerIndex].remainingSeconds == 0 {
      recallAllPendingTiles()
      finishGame(
        wentOutIndex: nil,
        reason: "\(players[currentPlayerIndex].name) ran out of time!"
      )
    }
  }

  public static func formattedTime(_ totalSeconds: Int) -> String {
    let clamped = max(0, totalSeconds)
    let minutes = clamped / 60
    let seconds = clamped % 60
    return String(format: "%02d:%02d", minutes, seconds)
  }

  // MARK: - Move Evaluation & Official Scoring

  public func evaluateCurrentMove() -> MoveEvaluation {
    let placed = pendingPlacements
    guard !placed.isEmpty else { return .empty }

    if placed.contains(where: { $0.tile.effectiveLetter == nil }) {
      return .needsBlankLetter
    }

    let rows = Set(placed.map { $0.position.row })
    let cols = Set(placed.map { $0.position.col })
    let isHorizontalLine = rows.count == 1
    let isVerticalLine = cols.count == 1

    guard isHorizontalLine || isVerticalLine else {
      return .invalid(reason: "Tiles must be placed in a single row or column.")
    }

    // Check contiguity along the line
    if placed.count > 1 {
      if isHorizontalLine, let row = rows.first {
        let minCol = placed.map { $0.position.col }.min()!
        let maxCol = placed.map { $0.position.col }.max()!
        for col in minCol...maxCol {
          if board[row][col] == nil {
            return .invalid(reason: "Tiles must form a continuous line without gaps.")
          }
        }
      } else if isVerticalLine, let col = cols.first {
        let minRow = placed.map { $0.position.row }.min()!
        let maxRow = placed.map { $0.position.row }.max()!
        for row in minRow...maxRow {
          if board[row][col] == nil {
            return .invalid(reason: "Tiles must form a continuous line without gaps.")
          }
        }
      }
    }

    let firstMove = !hasAnyCommittedTiles
    if firstMove {
      guard board[BoardPosition.center.row][BoardPosition.center.col] != nil else {
        return .invalid(reason: "First word must cover the center star (★).")
      }
      guard placed.count >= 2 else {
        return .invalid(reason: "First word must be at least 2 letters long.")
      }
    } else {
      let touchesExisting = placed.contains { item in
        let r = item.position.row
        let c = item.position.col
        let neighbors = [(r - 1, c), (r + 1, c), (r, c - 1), (r, c + 1)]
        return neighbors.contains { nr, nc in
          nr >= 0 && nr < Self.boardSize && nc >= 0 && nc < Self.boardSize
            && (board[nr][nc]?.isCommitted == true)
        }
      }
      guard touchesExisting else {
        return .invalid(reason: "Word must connect to existing tiles on the board.")
      }
    }

    // Extract primary word and perpendicular cross-words
    var words: [ScoredWord] = []

    if placed.count == 1 {
      let pos = placed[0].position
      if let hWord = extractWord(at: pos, horizontal: true), hWord.word.count >= 2 {
        words.append(hWord)
      }
      if let vWord = extractWord(at: pos, horizontal: false), vWord.word.count >= 2 {
        words.append(vWord)
      }
    } else if isHorizontalLine {
      if let mainWord = extractWord(at: placed[0].position, horizontal: true), mainWord.word.count >= 2 {
        words.append(mainWord)
      }
      for item in placed {
        if let cross = extractWord(at: item.position, horizontal: false), cross.word.count >= 2 {
          words.append(cross)
        }
      }
    } else {
      if let mainWord = extractWord(at: placed[0].position, horizontal: false), mainWord.word.count >= 2 {
        words.append(mainWord)
      }
      for item in placed {
        if let cross = extractWord(at: item.position, horizontal: true), cross.word.count >= 2 {
          words.append(cross)
        }
      }
    }

    guard !words.isEmpty else {
      return .invalid(reason: "Form a word of at least 2 letters.")
    }

    if strictDictionary {
      let invalidWords = words.map(\.word).filter { !dictionary.isValid($0) }
      if !invalidWords.isEmpty {
        let list = invalidWords.joined(separator: ", ")
        return .invalid(reason: "Not in dictionary: \(list)")
      }
    }

    let isBingo = placed.count == Self.rackCapacity
    let baseScore = words.reduce(0) { $0 + $1.score }
    let totalScore = baseScore + (isBingo ? Self.bingoBonus : 0)

    return .valid(words: words, totalScore: totalScore, isBingo: isBingo)
  }

  private func extractWord(at origin: BoardPosition, horizontal: Bool) -> ScoredWord? {
    let dRow = horizontal ? 0 : 1
    let dCol = horizontal ? 1 : 0

    var startRow = origin.row
    var startCol = origin.col
    while startRow - dRow >= 0 && startCol - dCol >= 0
      && board[startRow - dRow][startCol - dCol] != nil
    {
      startRow -= dRow
      startCol -= dCol
    }

    var letters: [Character] = []
    var positions: [BoardPosition] = []
    var rawPoints = 0
    var wordMultiplier = 1

    var r = startRow
    var c = startCol
    while r < Self.boardSize && c < Self.boardSize, let cell = board[r][c] {
      guard let ch = cell.tile.effectiveLetter else { return nil }
      letters.append(ch)
      let pos = BoardPosition(row: r, col: c)
      positions.append(pos)

      if cell.isCommitted {
        rawPoints += cell.tile.points
      } else {
        let bonus = bonusGrid[r][c]
        rawPoints += cell.tile.points * bonus.letterMultiplier
        wordMultiplier *= bonus.wordMultiplier
      }

      r += dRow
      c += dCol
    }

    guard !letters.isEmpty else { return nil }
    return ScoredWord(
      word: String(letters),
      score: rawPoints * wordMultiplier,
      positions: positions
    )
  }

  // MARK: - Turn Actions

  @discardableResult
  public func commitCurrentMove() -> Bool {
    guard !isGameOver else { return false }
    let evaluation = evaluateCurrentMove()
    guard case let .valid(words, totalScore, isBingo) = evaluation else {
      if case let .invalid(reason) = evaluation {
        bannerMessage = reason
      }
      return false
    }

    let placedCount = pendingPlacements.count

    for row in 0..<Self.boardSize {
      for col in 0..<Self.boardSize {
        if let cell = board[row][col], !cell.isCommitted {
          board[row][col] = PlacedTile(
            tile: cell.tile,
            position: cell.position,
            isCommitted: true,
            playedTurn: turnNumber
          )
        }
      }
    }

    players[currentPlayerIndex].score += totalScore
    let needed = max(0, Self.rackCapacity - players[currentPlayerIndex].rack.count)
    let drawn = drawTiles(count: needed)
    players[currentPlayerIndex].rack.append(contentsOf: drawn)

    let record = MoveRecord(
      turnNumber: turnNumber,
      playerName: currentPlayer.name,
      accent: currentPlayer.accent,
      action: .played(words: words.map(\.word), score: totalScore, isBingo: isBingo)
    )
    moveHistory.insert(record, at: 0)

    lastCommittedTurn = turnNumber
    lastCommittedByComputer = currentPlayer.isComputer
    consecutivePasses = 0
    selectedRackTileID = nil
    pendingBlankPosition = nil

    let playedWordsList = words.map(\.word).joined(separator: " + ")
    if isBingo {
      bannerMessage = "\(currentPlayer.name) played \(playedWordsList) — BINGO! (+\(totalScore) pts)"
    } else {
      bannerMessage = "\(currentPlayer.name) played \(playedWordsList) (+\(totalScore) pts)"
    }

    if players[currentPlayerIndex].rack.isEmpty && bag.isEmpty {
      finishGame(wentOutIndex: currentPlayerIndex, reason: "\(currentPlayer.name) played their last tile!")
      return true
    }

    // Sanity guard if placedCount > 0
    _ = placedCount
    advanceTurn()
    return true
  }

  @discardableResult
  public func swapTiles(_ tileIDs: Set<UUID>) -> Bool {
    guard canSwapTiles, !tileIDs.isEmpty, tileIDs.count <= bag.count else { return false }

    var toReturn: [Tile] = []
    players[currentPlayerIndex].rack.removeAll { tile in
      if tileIDs.contains(tile.id) {
        var clean = tile
        clean.assignedLetter = nil
        toReturn.append(clean)
        return true
      }
      return false
    }

    guard !toReturn.isEmpty else { return false }

    // Draw replacements first before returning swapped tiles to the bag
    let replacements = drawTiles(count: toReturn.count)
    bag.append(contentsOf: toReturn)
    bag.shuffle()
    players[currentPlayerIndex].rack.append(contentsOf: replacements)

    let record = MoveRecord(
      turnNumber: turnNumber,
      playerName: currentPlayer.name,
      accent: currentPlayer.accent,
      action: .swapped(count: toReturn.count)
    )
    moveHistory.insert(record, at: 0)

    consecutivePasses += 1
    bannerMessage = "\(currentPlayer.name) swapped \(toReturn.count) tile\(toReturn.count == 1 ? "" : "s")"

    if consecutivePasses >= players.count * 2 {
      finishGame(wentOutIndex: nil, reason: "All players passed/swapped twice in a row.")
      return true
    }

    advanceTurn()
    return true
  }

  public func passTurn() {
    guard !isGameOver else { return }
    recallAllPendingTiles()

    let record = MoveRecord(
      turnNumber: turnNumber,
      playerName: currentPlayer.name,
      accent: currentPlayer.accent,
      action: .passed
    )
    moveHistory.insert(record, at: 0)

    consecutivePasses += 1
    bannerMessage = "\(currentPlayer.name) passed"

    if consecutivePasses >= players.count * 2 {
      finishGame(wentOutIndex: nil, reason: "All players passed twice in a row.")
      return
    }

    advanceTurn()
  }

  // MARK: - Private Helpers

  private func advanceTurn() {
    turnNumber += 1
    currentPlayerIndex = (currentPlayerIndex + 1) % players.count
    selectedRackTileID = nil
    pendingBlankPosition = nil
    if usePassCurtain {
      isShowingPassCurtain = true
    }
  }

  private func finishGame(wentOutIndex: Int?, reason: String) {
    isGameOver = true
    isShowingPassCurtain = false

    let totalOpponentsRackPoints: Int = players.enumerated().reduce(0) { sum, pair in
      let (idx, player) = pair
      if idx == wentOutIndex { return sum }
      return sum + player.rackPointsRemaining
    }

    var adjustments: [PlayerEndAdjustment] = []
    for idx in players.indices {
      let before = players[idx].score
      let deduction = players[idx].rackPointsRemaining
      let bonus = (idx == wentOutIndex) ? totalOpponentsRackPoints : 0
      let finalScore = before - deduction + bonus
      players[idx].score = finalScore
      adjustments.append(
        PlayerEndAdjustment(
          id: players[idx].id,
          name: players[idx].name,
          accent: players[idx].accent,
          scoreBeforeEnd: before,
          rackDeduction: deduction,
          wentOutBonus: bonus,
          finalScore: finalScore
        )
      )
    }

    adjustments.sort { $0.finalScore > $1.finalScore }

    var bestWord: (player: String, word: String, score: Int)? = nil
    for record in moveHistory {
      if case let .played(words, score, _) = record.action, let firstWord = words.first {
        if bestWord == nil || score > bestWord!.score {
          bestWord = (player: record.playerName, word: firstWord, score: score)
        }
      }
    }

    endSummary = GameEndSummary(reason: reason, standings: adjustments, bestWord: bestWord)
  }

  private func drawTiles(count: Int) -> [Tile] {
    let take = min(count, bag.count)
    guard take > 0 else { return [] }
    let drawn = Array(bag.prefix(take))
    bag.removeFirst(take)
    return drawn
  }

  private func findPendingTile(id: UUID) -> PlacedTile? {
    for row in 0..<Self.boardSize {
      for col in 0..<Self.boardSize {
        if let placed = board[row][col], !placed.isCommitted, placed.tile.id == id {
          return placed
        }
      }
    }
    return nil
  }

  // MARK: - Standard Crossword Tile & Board Data

  public static func makeOfficialTileBag() -> [Tile] {
    let distribution: [(Character?, Int, Int)] = [
      ("A", 9, 1), ("B", 2, 3), ("C", 2, 3), ("D", 4, 2), ("E", 12, 1),
      ("F", 2, 4), ("G", 3, 2), ("H", 2, 4), ("I", 9, 1), ("J", 1, 8),
      ("K", 1, 5), ("L", 4, 1), ("M", 2, 3), ("N", 6, 1), ("O", 8, 1),
      ("P", 2, 3), ("Q", 1, 10), ("R", 6, 1), ("S", 4, 1), ("T", 6, 1),
      ("U", 4, 1), ("V", 2, 4), ("W", 2, 4), ("X", 1, 8), ("Y", 2, 4),
      ("Z", 1, 10), (nil, 2, 0),
    ]
    var tiles: [Tile] = []
    tiles.reserveCapacity(100)
    for (letter, count, points) in distribution {
      for _ in 0..<count {
        tiles.append(Tile(letter: letter, points: points))
      }
    }
    return tiles
  }

  public static func makeOfficialBonusGrid() -> [[BonusType]] {
    var grid = Array(
      repeating: Array(repeating: BonusType.none, count: boardSize),
      count: boardSize
    )

    let tw = [
      (0, 0), (0, 7), (0, 14),
      (7, 0), (7, 14),
      (14, 0), (14, 7), (14, 14),
    ]
    let dw = [
      (1, 1), (2, 2), (3, 3), (4, 4),
      (1, 13), (2, 12), (3, 11), (4, 10),
      (13, 1), (12, 2), (11, 3), (10, 4),
      (13, 13), (12, 12), (11, 11), (10, 10),
    ]
    let tl = [
      (1, 5), (1, 9),
      (5, 1), (5, 5), (5, 9), (5, 13),
      (9, 1), (9, 5), (9, 9), (9, 13),
      (13, 5), (13, 9),
    ]
    let dl = [
      (0, 3), (0, 11),
      (2, 6), (2, 8),
      (3, 0), (3, 7), (3, 14),
      (6, 2), (6, 6), (6, 8), (6, 12),
      (7, 3), (7, 11),
      (8, 2), (8, 6), (8, 8), (8, 12),
      (11, 0), (11, 7), (11, 14),
      (12, 6), (12, 8),
      (14, 3), (14, 11),
    ]

    for (r, c) in tw { grid[r][c] = .tripleWord }
    for (r, c) in dw { grid[r][c] = .doubleWord }
    for (r, c) in tl { grid[r][c] = .tripleLetter }
    for (r, c) in dl { grid[r][c] = .doubleLetter }
    grid[7][7] = .center

    return grid
  }
}
