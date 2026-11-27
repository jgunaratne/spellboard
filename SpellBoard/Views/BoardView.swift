import SwiftUI

public struct BoardView: View {
  @Bindable public var game: WordGameEngine
  @Bindable public var dragController: TileDragController
  public let boardDimension: CGFloat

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

  private var bezelSize: CGFloat { 18 }
  private var innerDimension: CGFloat { max(240, boardDimension - bezelSize * 2) }
  private var cellSpacing: CGFloat { 1.5 }
  private var cellSize: CGFloat {
    (innerDimension - cellSpacing * CGFloat(WordGameEngine.boardSize + 1)) / CGFloat(WordGameEngine.boardSize)
  }

  public var body: some View {
    let is3D = dragController.is3DMode
    let slabDepth: CGFloat = is3D ? 13 : 0

    TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
      let shaderTime = Float(context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3600))

      ZStack {
        // Floating tabletop cast shadow beneath the 3D board
        if is3D {
          RoundedRectangle(cornerRadius: 26, style: .continuous)
            .fill(Color.black.opacity(0.52))
            .frame(width: boardDimension * 0.96, height: boardDimension * 0.96)
            .blur(radius: 22)
            .offset(y: 26)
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
            .offset(y: slabDepth)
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
                        shaderTime: shaderTime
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
          .animation(.spring(response: 0.45, dampingFraction: 0.80), value: dragController.boardQuarterTurns)
        }
        .frame(width: boardDimension, height: boardDimension)
        .liquidGlassCard(cornerRadius: 22, tint: Color.white.opacity(0.06), interactive: false)
        .colorEffect(
          ShaderLibrary.boardSpecularSurface(
            .float2(CGSize(width: boardDimension, height: boardDimension)),
            .float(shaderTime),
            .float(is3D ? 1.0 : 0.25)
          )
        )
        .overlay(
          RoundedRectangle(cornerRadius: 22, style: .continuous)
            .strokeBorder(
              LinearGradient(
                colors: [Color.white.opacity(0.42), Color.white.opacity(0.08)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
              ),
              lineWidth: 1.2
            )
        )
      }
      .rotation3DEffect(
        .degrees(is3D ? 14 : 0),
        axis: (x: 1, y: 0, z: 0),
        anchor: .center,
        perspective: 0.42
      )
      .animation(.spring(response: 0.45, dampingFraction: 0.82), value: is3D)
    }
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
  }
}

private struct BoardCellView: View {
  @Bindable var game: WordGameEngine
  @Bindable var dragController: TileDragController
  let position: BoardPosition
  let bonus: BonusType
  let placedTile: PlacedTile?
  let size: CGFloat
  let shaderTime: Float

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
    let phaseOffset = Float(position.row + position.col) * 0.45

    ZStack {
      let baseSquare = RoundedRectangle(cornerRadius: max(2.5, size * 0.12), style: .continuous)
        .fill(bonus.backgroundColor)

      if bonus != .none && placedTile == nil {
        baseSquare
          .colorEffect(
            ShaderLibrary.bonusTileShimmer(
              .float2(CGSize(width: size, height: size)),
              .float(shaderTime),
              .float(phaseOffset)
            )
          )
      } else {
        baseSquare
      }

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
        TileView(
          tile: placed.tile,
          size: size - 2,
          isSelected: false,
          isPending: !placed.isCommitted,
          isLastTurn: isLast
        )
        .offset(y: dragController.is3DMode ? (!placed.isCommitted ? -3.0 : -1.5) : 0)
        .shadow(
          color: .black.opacity(dragController.is3DMode ? 0.45 : 0.20),
          radius: dragController.is3DMode ? (!placed.isCommitted ? 6 : 3) : 1,
          y: dragController.is3DMode ? (!placed.isCommitted ? 5 : 3) : 1
        )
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
          guard let placed = placedTile, !placed.isCommitted else { return }
          let dist = hypot(
            value.location.x - value.startLocation.x,
            value.location.y - value.startLocation.y
          )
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
        }
        .onEnded { _ in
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
