import Foundation
import Observation
import SwiftUI

public enum TileDragSource: Equatable {
  case rack(playerIndex: Int)
  case board(BoardPosition)
}

public struct ActiveTileDrag: Equatable {
  public let tile: Tile
  public let source: TileDragSource
  public let isInverted: Bool
  public var location: CGPoint
  public let tileSize: CGFloat
}

@Observable
public final class TileDragController {
  public var activeDrag: ActiveTileDrag? = nil
  public var boardGridFrame: CGRect = .zero
  /// Number of clockwise 90-degree turns applied to the board (can be any integer).
  public var boardQuarterTurns: Int = 0
  /// Enables 3D perspective tabletop tilt and extruded slab depth on the board (2D by default).
  public var is3DMode: Bool = false
  /// Interactive 3D board pitch (X-axis tilt in degrees, 0...38).
  public var boardTiltX: Double = 14.0
  /// Interactive 3D board roll/yaw (Y-axis tilt in degrees, -24...24).
  public var boardTiltY: Double = 0.0
  /// Interactive 3D board zoom scale (0.85...1.6).
  public var boardScale: CGFloat = 1.0
  /// Live incremental Z-rotation angle during a two-finger twist gesture.
  public var liveTwistDegrees: Double = 0.0
  /// Per-player rack frames in `"boardCanvas"` coordinates, for rack reordering.
  public var rackFrames: [Int: CGRect] = [:]

  public init() {}

  public var boardRotationDegrees: Double {
    Double(boardQuarterTurns * 90) + liveTwistDegrees
  }

  public var hasCustom3DTransform: Bool {
    abs(boardTiltX - 14.0) > 0.5 || abs(boardTiltY) > 0.5 || abs(boardScale - 1.0) > 0.02
  }

  public func reset3DTransform() {
    boardTiltX = 14.0
    boardTiltY = 0.0
    boardScale = 1.0
    liveTwistDegrees = 0.0
  }

  /// Returns the smooth target rotation angle for a floating dragged tile:
  /// matches the player's rack orientation outside the board, and rotates to
  /// match the board's orientation (via shortest angle) while hovering over it.
  public func floatingTileRotationDegrees(for drag: ActiveTileDrag) -> Double {
    let rackAngle: Double = drag.isInverted ? 180 : 0
    guard boardGridFrame.contains(drag.location) else {
      return rackAngle
    }
    let normalizedBoard = Double((((boardQuarterTurns % 4) + 4) % 4) * 90)
    var delta = (normalizedBoard - rackAngle).truncatingRemainder(dividingBy: 360)
    if delta > 180 { delta -= 360 }
    if delta <= -180 { delta += 360 }
    return rackAngle + delta
  }

  public var hoveredBoardPosition: BoardPosition? {
    guard let drag = activeDrag else { return nil }
    return boardPosition(at: drag.location)
  }

  public func boardPosition(at point: CGPoint) -> BoardPosition? {
    guard boardGridFrame.width > 0, boardGridFrame.height > 0 else { return nil }
    guard boardGridFrame.contains(point) else { return nil }
    let u = (point.x - boardGridFrame.minX) / boardGridFrame.width
    let v = (point.y - boardGridFrame.minY) / boardGridFrame.height

    let normalizedTurns = ((boardQuarterTurns % 4) + 4) % 4
    let boardColFrac: CGFloat
    let boardRowFrac: CGFloat
    switch normalizedTurns {
    case 1:  // 90° clockwise
      boardColFrac = v
      boardRowFrac = 1.0 - u
    case 2:  // 180°
      boardColFrac = 1.0 - u
      boardRowFrac = 1.0 - v
    case 3:  // 270° clockwise
      boardColFrac = 1.0 - v
      boardRowFrac = u
    default: // 0°
      boardColFrac = u
      boardRowFrac = v
    }

    let col = min(WordGameEngine.boardSize - 1, max(0, Int(boardColFrac * CGFloat(WordGameEngine.boardSize))))
    let row = min(WordGameEngine.boardSize - 1, max(0, Int(boardRowFrac * CGFloat(WordGameEngine.boardSize))))
    let pos = BoardPosition(row: row, col: col)
    return pos.isValid ? pos : nil
  }

  public func isDragging(tileID: UUID) -> Bool {
    activeDrag?.tile.id == tileID
  }

  public func beginOrUpdate(
    tile: Tile,
    source: TileDragSource,
    isInverted: Bool,
    location: CGPoint,
    tileSize: CGFloat
  ) {
    if var existing = activeDrag, existing.tile.id == tile.id {
      existing.location = location
      activeDrag = existing
    } else {
      activeDrag = ActiveTileDrag(
        tile: tile,
        source: source,
        isInverted: isInverted,
        location: location,
        tileSize: tileSize
      )
    }
  }

  public func finish(in game: WordGameEngine) {
    guard let drag = activeDrag else { return }
    defer { activeDrag = nil }

    // 1. Check if dropped on the 15x15 board
    if let targetPos = boardPosition(at: drag.location) {
      let isActivePlayersTile: Bool = {
        switch drag.source {
        case let .rack(playerIndex):
          return playerIndex == game.currentPlayerIndex
        case .board:
          return true
        }
      }()

      if isActivePlayersTile && game.board[targetPos.row][targetPos.col] == nil {
        game.placeTile(drag.tile.id, at: targetPos)
        return
      }
    }

    // 2. If dragged from the rack and dropped inside the SAME player's rack, reorder!
    if case let .rack(playerIndex) = drag.source,
       let rackFrame = rackFrames[playerIndex],
       rackFrame.insetBy(dx: -16, dy: -28).contains(drag.location),
       game.players.indices.contains(playerIndex)
    {
      let rack = game.players[playerIndex].rack
      if rack.count > 1 {
        let normalizedX = (drag.location.x - rackFrame.minX) / max(1, rackFrame.width)
        let adjustedX = drag.isInverted ? (1.0 - normalizedX) : normalizedX
        let targetIndex = min(rack.count - 1, max(0, Int(adjustedX * CGFloat(rack.count))))
        let targetTileID = rack[targetIndex].id
        if targetTileID != drag.tile.id {
          game.reorderRack(forPlayerIndex: playerIndex, draggedID: drag.tile.id, onto: targetTileID)
        }
      }
      return
    }

    // 3. If dragged from an uncommitted board square and dropped outside the board, return to rack
    if case let .board(sourcePos) = drag.source {
      if !boardGridFrame.contains(drag.location) {
        game.returnTileToRack(at: sourcePos)
      }
    }
  }

  public func cancel() {
    activeDrag = nil
  }
}
