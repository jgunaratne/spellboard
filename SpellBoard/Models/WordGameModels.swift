import Foundation
import SwiftUI

public enum BonusType: Equatable, Sendable {
  case none
  case doubleLetter
  case tripleLetter
  case doubleWord
  case tripleWord
  case center

  public var label: String {
    switch self {
    case .none: return ""
    case .doubleLetter: return "DL"
    case .tripleLetter: return "TL"
    case .doubleWord: return "DW"
    case .tripleWord: return "TW"
    case .center: return "★"
    }
  }

  public var fullDescription: String {
    switch self {
    case .none: return ""
    case .doubleLetter: return "DOUBLE\nLETTER"
    case .tripleLetter: return "TRIPLE\nLETTER"
    case .doubleWord: return "DOUBLE\nWORD"
    case .tripleWord: return "TRIPLE\nWORD"
    case .center: return "★"
    }
  }

  public var letterMultiplier: Int {
    switch self {
    case .doubleLetter: return 2
    case .tripleLetter: return 3
    default: return 1
    }
  }

  public var wordMultiplier: Int {
    switch self {
    case .doubleWord, .center: return 2
    case .tripleWord: return 3
    default: return 1
    }
  }

  public var backgroundColor: Color {
    switch self {
    case .none: return Color(red: 0.925, green: 0.902, blue: 0.847)
    case .doubleLetter: return Color(red: 0.678, green: 0.835, blue: 0.914)
    case .tripleLetter: return Color(red: 0.145, green: 0.439, blue: 0.659)
    case .doubleWord, .center: return Color(red: 0.925, green: 0.659, blue: 0.620)
    case .tripleWord: return Color(red: 0.839, green: 0.278, blue: 0.247)
    }
  }

  public var foregroundColor: Color {
    switch self {
    case .none: return .clear
    case .doubleLetter: return Color(red: 0.12, green: 0.29, blue: 0.42)
    case .tripleLetter: return .white
    case .doubleWord, .center: return Color(red: 0.48, green: 0.14, blue: 0.12)
    case .tripleWord: return .white
    }
  }
}

public struct Tile: Identifiable, Equatable, Hashable {
  public let id: UUID
  /// `nil` indicates a blank (wild) tile.
  public let letter: Character?
  public let points: Int
  /// Chosen letter when a blank tile is placed on the board.
  public var assignedLetter: Character?

  public init(
    id: UUID = UUID(),
    letter: Character?,
    points: Int,
    assignedLetter: Character? = nil
  ) {
    self.id = id
    self.letter = letter
    self.points = points
    self.assignedLetter = assignedLetter
  }

  public var isBlank: Bool {
    letter == nil
  }

  public var effectiveLetter: Character? {
    letter ?? assignedLetter
  }

  public var displayLetter: String {
    if let ch = effectiveLetter {
      return String(ch)
    }
    return ""
  }
}

public struct BoardPosition: Hashable, Equatable, Sendable {
  public let row: Int
  public let col: Int

  public init(row: Int, col: Int) {
    self.row = row
    self.col = col
  }

  public static let boardSize = 15
  public static let center = BoardPosition(row: 7, col: 7)

  public var isValid: Bool {
    row >= 0 && row < Self.boardSize && col >= 0 && col < Self.boardSize
  }

  public var coordinateLabel: String {
    let colScalar = UnicodeScalar(65 + col)!
    return "\(Character(colScalar))\(row + 1)"
  }
}

public struct PlacedTile: Equatable {
  public var tile: Tile
  public let position: BoardPosition
  public let isCommitted: Bool
  public let playedTurn: Int

  public init(
    tile: Tile,
    position: BoardPosition,
    isCommitted: Bool,
    playedTurn: Int
  ) {
    self.tile = tile
    self.position = position
    self.isCommitted = isCommitted
    self.playedTurn = playedTurn
  }
}

public enum PlayerAccent: Int, CaseIterable, Identifiable {
  case emerald = 0
  case amber = 1
  case cobalt = 2
  case coral = 3

  public var id: Int { rawValue }

  public var color: Color {
    switch self {
    case .emerald: return Color(red: 0.18, green: 0.67, blue: 0.48)
    case .amber: return Color(red: 0.89, green: 0.62, blue: 0.18)
    case .cobalt: return Color(red: 0.25, green: 0.56, blue: 0.88)
    case .coral: return Color(red: 0.87, green: 0.37, blue: 0.35)
    }
  }
}

public enum AIDifficulty: String, CaseIterable, Identifiable, Equatable, Sendable {
  case easy = "Easy"
  case medium = "Medium"
  case hard = "Hard"

  public var id: String { rawValue }
}

public struct Player: Identifiable, Equatable {
  public let id: UUID
  public var name: String
  public var accent: PlayerAccent
  public var score: Int
  public var rack: [Tile]
  public var remainingSeconds: Int
  public var isComputer: Bool

  public init(
    id: UUID = UUID(),
    name: String,
    accent: PlayerAccent,
    score: Int = 0,
    rack: [Tile] = [],
    remainingSeconds: Int = 900,
    isComputer: Bool = false
  ) {
    self.id = id
    self.name = name
    self.accent = accent
    self.score = score
    self.rack = rack
    self.remainingSeconds = remainingSeconds
    self.isComputer = isComputer
  }

  public var rackPointsRemaining: Int {
    rack.reduce(0) { $0 + $1.points }
  }
}

public struct ScoredWord: Equatable, Identifiable {
  public var id: String { "\(word)-\(positions.first?.row ?? 0)-\(positions.first?.col ?? 0)" }
  public let word: String
  public let score: Int
  public let positions: [BoardPosition]
}

public enum MoveEvaluation: Equatable {
  case empty
  case needsBlankLetter
  case invalid(reason: String)
  case valid(words: [ScoredWord], totalScore: Int, isBingo: Bool)
}

public enum MoveAction: Equatable {
  case played(words: [String], score: Int, isBingo: Bool)
  case swapped(count: Int)
  case passed
}

public struct MoveRecord: Identifiable, Equatable {
  public let id: UUID
  public let turnNumber: Int
  public let playerName: String
  public let accent: PlayerAccent
  public let action: MoveAction

  public init(
    id: UUID = UUID(),
    turnNumber: Int,
    playerName: String,
    accent: PlayerAccent,
    action: MoveAction
  ) {
    self.id = id
    self.turnNumber = turnNumber
    self.playerName = playerName
    self.accent = accent
    self.action = action
  }
}

public struct PlayerEndAdjustment: Identifiable, Equatable {
  public let id: UUID
  public let name: String
  public let accent: PlayerAccent
  public let scoreBeforeEnd: Int
  public let rackDeduction: Int
  public let wentOutBonus: Int
  public let finalScore: Int
}

public struct GameEndSummary: Equatable {
  public let reason: String
  public let standings: [PlayerEndAdjustment]
  public let bestWord: (player: String, word: String, score: Int)?

  public static func == (lhs: GameEndSummary, rhs: GameEndSummary) -> Bool {
    lhs.reason == rhs.reason
      && lhs.standings == rhs.standings
      && lhs.bestWord?.player == rhs.bestWord?.player
      && lhs.bestWord?.word == rhs.bestWord?.word
      && lhs.bestWord?.score == rhs.bestWord?.score
  }
}
