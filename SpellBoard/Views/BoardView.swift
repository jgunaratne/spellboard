import SwiftUI

public struct BoardView: View {
  @Bindable public var game: WordGameEngine
  @Bindable public var dragController: TileDragController
  public let boardDimension: CGFloat

  @State private var gestureStartTiltX: Double? = nil
  @State private var gestureStartTiltY: Double? = nil
  @State private var gestureStartScale: CGFloat? = nil

  private let columns = ["A", "B", "C", "D", "E", "F", "G", "H", "I", "J", "K", "L", "M", "N", "O"]

  public init(
    game: WordGameEngine,
    dragController: TileDragController,
    boardDimension: CGFloat
  ) {
    self.game = game
    self.dragController = dragController
    self.boardDimension = boardDimension
  }

  private var isCompactBoard: Bool { boardDimension < 460 }
  private var bezelSize: CGFloat { isCompactBoard ? 12 : 20 }
  private var innerDimension: CGFloat { max(240, boardDimension - bezelSize * 2) }
  private var cellSpacing: CGFloat { isCompactBoard ? 1.0 : 1.5 }
  private var cellSize: CGFloat {
    (innerDimension - cellSpacing * CGFloat(WordGameEngine.boardSize + 1)) / CGFloat(WordGameEngine.boardSize)
  }

  public var body: some View {
    let is3D = dragController.is3DMode
    let activeTiltX = is3D ? dragController.boardTiltX : 0
    let activeTiltY = is3D ? dragController.boardTiltY : 0
    let activeScale = is3D ? dragController.boardScale : 1.0
    let slabDepth: CGFloat = is3D ? max(6, CGFloat(activeTiltX) * 0.85) : 0
    let slabOffsetX: CGFloat = is3D ? CGFloat(-activeTiltY) * 0.35 : 0

    ZStack {
      // Floating tabletop cast shadow beneath the 3D board
      if is3D {
        RoundedRectangle(cornerRadius: 26, style: .continuous)
          .fill(Color.black.opacity(0.50))
          .frame(width: boardDimension * 0.96, height: boardDimension * 0.96)
          .blur(radius: 22)
          .offset(x: slabOffsetX * 1.5, y: slabDepth + 14)
      }

      // 3D Extruded board slab (walnut + frosted glass edge thickness)
      if is3D {
        RoundedRectangle(cornerRadius: 22, style: .continuous)
          .fill(
            LinearGradient(
              colors: [
                Color(red: 0.24, green: 0.17, blue: 0.12),
                Color(red: 0.11, green: 0.08, blue: 0.06),
              ],
              startPoint: .top,
              endPoint: .bottom
            )
          )
          .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
              .strokeBorder(
                LinearGradient(
                  colors: [Color.white.opacity(0.28), Color.white.opacity(0.06)],
                  startPoint: .top,
                  endPoint: .bottom
                ),
                lineWidth: 1.2
              )
          )
          .frame(width: boardDimension, height: boardDimension)
          .offset(x: slabOffsetX, y: slabDepth)
      }

      // Main Board Surface
      ZStack {
        VStack(spacing: 0) {
          // Top column labels (A-O)
          HStack(spacing: cellSpacing) {
            Color.clear.frame(width: bezelSize, height: bezelSize)
            ForEach(0..<WordGameEngine.boardSize, id: \.self) { col in
              Text(columns[col])
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(.white.opacity(0.68))
                .frame(width: cellSize, height: bezelSize)
            }
            Color.clear.frame(width: bezelSize, height: bezelSize)
          }

          HStack(spacing: 0) {
            // Left row labels (1-15)
            VStack(spacing: cellSpacing) {
              ForEach(0..<WordGameEngine.boardSize, id: \.self) { row in
                Text("\(row + 1)")
                  .font(.system(size: 9, weight: .bold))
                  .foregroundStyle(.white.opacity(0.68))
                  .frame(width: bezelSize, height: cellSize)
              }
            }

            // 15x15 Grid
            VStack(spacing: cellSpacing) {
              ForEach(0..<WordGameEngine.boardSize, id: \.self) { row in
                HStack(spacing: cellSpacing) {
                  ForEach(0..<WordGameEngine.boardSize, id: \.self) { col in
                    BoardCellView(
                      game: game,
                      dragController: dragController,
                      position: BoardPosition(row: row, col: col),
                      bonus: game.bonusGrid[row][col],
                      placedTile: game.board[row][col],
                      size: cellSize,
                      onBoardPanChanged: handle3DBoardPanChanged,
                      onBoardPanEnded: handle3DBoardPanEnded
                    )
                  }
                }
              }
            }
            .padding(cellSpacing)
            .background(Color.black.opacity(0.36))
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

            Color.clear.frame(width: bezelSize, height: innerDimension)
          }

          Color.clear.frame(height: bezelSize)
        }
        .rotationEffect(.degrees(dragController.boardRotationDegrees))
        .animation(.spring(response: 0.40, dampingFraction: 0.82), value: dragController.boardQuarterTurns)
      }
      .frame(width: boardDimension, height: boardDimension)
      .background(
        RoundedRectangle(cornerRadius: 24, style: .continuous)
          .fill(
            LinearGradient(
              colors: [
                Color(red: 0.13, green: 0.18, blue: 0.21).opacity(0.92),
                Color(red: 0.08, green: 0.12, blue: 0.15).opacity(0.95),
              ],
              startPoint: .topLeading,
              endPoint: .bottomTrailing
            )
          )
      )
      .overlay(
        RoundedRectangle(cornerRadius: 24, style: .continuous)
          .strokeBorder(
            LinearGradient(
              colors: [Color.white.opacity(0.32), Color.white.opacity(0.08)],
              startPoint: .topLeading,
              endPoint: .bottomTrailing
            ),
            lineWidth: 1.2
          )
      )
      .drawingGroup()
      .colorEffect(
        ShaderLibrary.boardSpecularSurface(
          .float2(CGSize(width: boardDimension, height: boardDimension)),
          .float(Float(activeTiltX)),
          .float(Float(activeTiltY))
        )
      )
    }
    .scaleEffect(activeScale)
    .rotation3DEffect(
      .degrees(activeTiltX),
      axis: (x: 1, y: 0, z: 0),
      anchor: .center,
      perspective: 0.42
    )
    .rotation3DEffect(
      .degrees(activeTiltY),
      axis: (x: 0, y: 1, z: 0),
      anchor: .center,
      perspective: 0.42
    )
    .animation(.spring(response: 0.42, dampingFraction: 0.82), value: is3D)
    .frame(width: boardDimension, height: boardDimension)
    .background(
      GeometryReader { geo in
        let outerFrame = geo.frame(in: .named("boardCanvas"))
        let inset = bezelSize + cellSpacing
        let gridFrame = outerFrame.insetBy(dx: inset, dy: inset)
        Color.clear
          .onAppear { dragController.boardGridFrame = gridFrame }
          .onChange(of: gridFrame) { _, newFrame in
            dragController.boardGridFrame = newFrame
          }
      }
    )
    // Interactive 3D Pinch-to-Zoom + Two-Finger Twist-to-Rotate + Bezel Drag-to-Tilt
    .simultaneousGesture(
      MagnifyGesture()
        .onChanged { value in
          guard dragController.is3DMode, dragController.activeDrag == nil else { return }
          if gestureStartScale == nil {
            gestureStartScale = dragController.boardScale
          }
          let proposed = (gestureStartScale ?? 1.0) * value.magnification
          dragController.boardScale = min(1.55, max(0.85, proposed))
        }
        .onEnded { _ in
          gestureStartScale = nil
        }
    )
    .simultaneousGesture(
      RotateGesture()
        .onChanged { value in
          guard dragController.is3DMode, dragController.activeDrag == nil else { return }
          dragController.liveTwistDegrees = value.rotation.degrees
        }
        .onEnded { value in
          guard dragController.is3DMode else {
            dragController.liveTwistDegrees = 0
            return
          }
          let snappedTurns = Int((value.rotation.degrees / 90.0).rounded())
          withAnimation(.spring(response: 0.38, dampingFraction: 0.82)) {
            dragController.boardQuarterTurns += snappedTurns
            dragController.liveTwistDegrees = 0
          }
        }
    )
    .onTapGesture(count: 2) {
      guard dragController.is3DMode, dragController.hasCustom3DTransform else { return }
      withAnimation(.spring(response: 0.42, dampingFraction: 0.80)) {
        dragController.reset3DTransform()
      }
    }
  }

  private func handle3DBoardPanChanged(_ translation: CGSize) {
    guard dragController.is3DMode, dragController.activeDrag == nil else { return }
    if gestureStartTiltX == nil {
      gestureStartTiltX = dragController.boardTiltX
      gestureStartTiltY = dragController.boardTiltY
    }
    let nextX = (gestureStartTiltX ?? 14.0) - Double(translation.height) * 0.12
    let nextY = (gestureStartTiltY ?? 0.0) + Double(translation.width) * 0.12
    dragController.boardTiltX = min(38.0, max(0.0, nextX))
    dragController.boardTiltY = min(24.0, max(-24.0, nextY))
  }

  private func handle3DBoardPanEnded() {
    gestureStartTiltX = nil
    gestureStartTiltY = nil
  }
}

private struct BoardCellView: View {
  @Bindable var game: WordGameEngine
  @Bindable var dragController: TileDragController
  let position: BoardPosition
  let bonus: BonusType
  let placedTile: PlacedTile?
  let size: CGFloat
  let onBoardPanChanged: (CGSize) -> Void
  let onBoardPanEnded: () -> Void

  @State private var isManipulatingBoard = false

  private var isHoveredDropTarget: Bool {
    guard placedTile == nil, let drag = dragController.activeDrag else { return false }
    let isActivePlayersTile: Bool = {
      switch drag.source {
      case let .rack(playerIndex): return playerIndex == game.currentPlayerIndex
      case .board: return true
      }
    }()
    return isActivePlayersTile && dragController.hoveredBoardPosition == position
  }

  var body: some View {
    let isDraggingThisCell = placedTile.map { dragController.isDragging(tileID: $0.tile.id) } ?? false

    ZStack {
      RoundedRectangle(cornerRadius: max(2.5, size * 0.12), style: .continuous)
        .fill(bonus.backgroundColor)

      RoundedRectangle(cornerRadius: max(2.5, size * 0.12), style: .continuous)
        .fill(Color(red: 0.22, green: 0.90, blue: 0.62).opacity(isHoveredDropTarget ? 0.38 : 0))
        .overlay(
          RoundedRectangle(cornerRadius: max(2.5, size * 0.12), style: .continuous)
            .strokeBorder(
              isHoveredDropTarget
                ? Color(red: 0.32, green: 0.96, blue: 0.68)
                : (game.selectedRackTileID != nil && placedTile == nil
                    ? Color.white.opacity(0.45)
                    : Color.black.opacity(0.10)),
              lineWidth: isHoveredDropTarget ? 2.5 : 0.6
            )
        )

      if placedTile == nil || isDraggingThisCell {
        if bonus == .center {
          Image(systemName: "star.fill")
            .font(.system(size: max(10, size * 0.46)))
            .foregroundStyle(bonus.foregroundColor)
        } else if bonus != .none {
          Text(bonus.label)
            .font(.system(size: max(8, size * 0.30), weight: .heavy))
            .foregroundStyle(bonus.foregroundColor)
            .minimumScaleFactor(0.6)
        }
      }

      if let placed = placedTile, !isDraggingThisCell {
        let isLast = placed.isCommitted && placed.playedTurn == game.lastCommittedTurn && game.lastCommittedTurn > 0
        let computerHighlight = (isLast && game.lastCommittedByComputer) ? game.computerHighlightIntensity : 0.0
        TileView(
          tile: placed.tile,
          size: size - 2,
          isSelected: false,
          isPending: !placed.isCommitted,
          isLastTurn: isLast && !game.lastCommittedByComputer,
          computerHighlightAmount: computerHighlight,
          showShadow: false
        )
        .offset(y: dragController.is3DMode ? (!placed.isCommitted ? -3.0 : -1.5) : 0)
      }
    }
    .frame(width: size, height: size)
    .contentShape(Rectangle())
    .accessibilityElement(children: .ignore)
    .accessibilityIdentifier("cell_\(position.row)_\(position.col)")
    .accessibilityLabel(accessibilityCellLabel)
    .gesture(
      DragGesture(minimumDistance: 0, coordinateSpace: .named("boardCanvas"))
        .onChanged { value in
          guard !game.isGameOver && !game.isShowingPassCurtain else { return }
          let dist = hypot(
            value.location.x - value.startLocation.x,
            value.location.y - value.startLocation.y
          )

          // Uncommitted tile -> drag tile directly
          if let placed = placedTile, !placed.isCommitted {
            if dist >= 5 || dragController.isDragging(tileID: placed.tile.id) {
              let isPlayer2Inverted = game.isTabletopTwoPlayerActive && game.currentPlayerIndex == 1
              dragController.beginOrUpdate(
                tile: placed.tile,
                source: .board(position),
                isInverted: isPlayer2Inverted,
                location: value.location,
                tileSize: max(48, size)
              )
            }
            return
          }

          // Empty or committed square in 3D mode -> drag to tilt 3D board!
          if dragController.is3DMode && (dist >= 6 || isManipulatingBoard) {
            isManipulatingBoard = true
            let translation = CGSize(
              width: value.location.x - value.startLocation.x,
              height: value.location.y - value.startLocation.y
            )
            onBoardPanChanged(translation)
          }
        }
        .onEnded { _ in
          if isManipulatingBoard {
            isManipulatingBoard = false
            onBoardPanEnded()
            return
          }
          guard !game.isGameOver && !game.isShowingPassCurtain else {
            dragController.cancel()
            return
          }
          if let placed = placedTile, dragController.isDragging(tileID: placed.tile.id) {
            dragController.finish(in: game)
          } else {
            handleTap()
          }
        }
    )
  }

  private var accessibilityCellLabel: String {
    if let placed = placedTile {
      let status = placed.isCommitted ? "committed" : "pending"
      return "\(position.coordinateLabel) \(placed.tile.displayLetter) \(status)"
    }
    if bonus == .center {
      return "\(position.coordinateLabel) center star"
    }
    return bonus == .none ? position.coordinateLabel : "\(position.coordinateLabel) \(bonus.label)"
  }

  private func handleTap() {
    guard !game.isGameOver && !game.isShowingPassCurtain else { return }
    if let placed = placedTile {
      if !placed.isCommitted {
        game.returnTileToRack(at: position)
      }
    } else if let selectedID = game.selectedRackTileID {
      game.placeTile(selectedID, at: position)
    }
  }
}
