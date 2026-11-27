import SwiftUI

public struct RackView: View {
  @Bindable public var game: WordGameEngine
  @Bindable public var dragController: TileDragController
  public let playerIndex: Int
  public let tileSize: CGFloat
  public let isInverted: Bool

  public init(
    game: WordGameEngine,
    dragController: TileDragController,
    playerIndex: Int? = nil,
    tileSize: CGFloat = 54,
    isInverted: Bool = false
  ) {
    self.game = game
    self.dragController = dragController
    self.playerIndex = playerIndex ?? game.currentPlayerIndex
    self.tileSize = tileSize
    self.isInverted = isInverted
  }

  private var player: Player? {
    guard game.players.indices.contains(playerIndex) else { return nil }
    return game.players[playerIndex]
  }

  private var isActiveTurn: Bool {
    playerIndex == game.currentPlayerIndex && !game.isGameOver
  }

  public var body: some View {
    if let player {
      HStack(spacing: 9) {
        if player.rack.isEmpty {
          Text(isActiveTurn ? "All tiles placed on board" : "No tiles left")
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(.white.opacity(0.65))
            .frame(height: tileSize)
            .padding(.horizontal, 20)
        } else {
          ForEach(Array(player.rack.enumerated()), id: \.element.id) { index, tile in
            let isSelected = isActiveTurn && game.selectedRackTileID == tile.id
            let isBeingDragged = dragController.isDragging(tileID: tile.id)
            let isFaceDown = !game.isTabletopTwoPlayerActive && game.isShowingPassCurtain

            ZStack {
              // Empty slot placeholder when tile is lifted
              RoundedRectangle(cornerRadius: max(4, tileSize * 0.14), style: .continuous)
                .fill(Color.white.opacity(0.08))
                .frame(width: tileSize, height: tileSize)
                .opacity(isBeingDragged ? 1 : 0)

              TileView(
                tile: tile,
                size: tileSize,
                isSelected: isSelected,
                isFaceDown: isFaceDown
              )
              .opacity(isBeingDragged ? 0 : (isActiveTurn ? 1.0 : 0.78))
            }
            .contentShape(Rectangle())
            .accessibilityElement(children: .ignore)
            .accessibilityIdentifier("p\(playerIndex)_rack_tile_\(index)")
            .accessibilityLabel(
              "\(player.name) "
                + (tile.isBlank ? "Blank tile" : "Tile \(tile.displayLetter) \(tile.points) points")
            )
            .gesture(
              DragGesture(minimumDistance: 0, coordinateSpace: .named("boardCanvas"))
                .onChanged { value in
                  guard !isFaceDown && !game.isGameOver else { return }
                  let dist = hypot(
                    value.location.x - value.startLocation.x,
                    value.location.y - value.startLocation.y
                  )
                  if dist >= 5 || dragController.isDragging(tileID: tile.id) {
                    if isActiveTurn {
                      game.selectedRackTileID = nil
                    }
                    dragController.beginOrUpdate(
                      tile: tile,
                      source: .rack(playerIndex: playerIndex),
                      isInverted: isInverted,
                      location: value.location,
                      tileSize: tileSize
                    )
                  }
                }
                .onEnded { value in
                  guard !isFaceDown && !game.isGameOver else {
                    dragController.cancel()
                    return
                  }
                  if dragController.isDragging(tileID: tile.id) {
                    dragController.finish(in: game)
                  } else if isActiveTurn {
                    // Short press = tap-to-select!
                    game.selectRackTile(tile.id)
                  }
                }
            )
          }
        }
      }
      .padding(.horizontal, 14)
      .padding(.vertical, 9)
      .background(
        GeometryReader { geo in
          let frame = geo.frame(in: .named("boardCanvas"))
          Color.clear
            .onAppear { dragController.rackFrames[playerIndex] = frame }
            .onChange(of: frame) { _, newFrame in
              dragController.rackFrames[playerIndex] = newFrame
            }
        }
      )
      .liquidGlassCard(
        cornerRadius: 18,
        tint: isActiveTurn ? player.accent.color.opacity(0.22) : Color.white.opacity(0.04),
        interactive: false
      )
      .overlay(
        RoundedRectangle(cornerRadius: 18, style: .continuous)
          .strokeBorder(
            isActiveTurn ? player.accent.color.opacity(0.70) : Color.white.opacity(0.12),
            lineWidth: isActiveTurn ? 1.6 : 0.8
          )
      )
    }
  }
}
