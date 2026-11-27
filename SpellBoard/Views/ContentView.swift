import SwiftUI

public struct ContentView: View {
  @State private var game = WordGameEngine()
  @State private var dragController = TileDragController()
  @State private var showingNewGame = false
  @State private var showingSwapSheet = false
  @State private var showingRules = false
  @State private var showingHistory = false
  @State private var showingPassConfirm = false
  @State private var showingGameOver = false

  private let clockTimer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

  public init() {}

  public var body: some View {
    GeometryReader { proxy in
      let isLandscape = proxy.size.width > proxy.size.height
      ZStack {
        LiquidGlassBackdrop()

        if game.isTabletopTwoPlayerActive {
          if isLandscape {
            tabletopLandscapeLayout(size: proxy.size)
          } else {
            tabletopPortraitLayout(size: proxy.size)
          }
        } else {
          if isLandscape {
            multiPlayerLandscapeLayout(size: proxy.size)
          } else {
            multiPlayerPortraitLayout(size: proxy.size)
          }
        }

        if !game.isTabletopTwoPlayerActive && game.isShowingPassCurtain && !game.isGameOver {
          PassCurtainOverlay(
            nextPlayer: game.currentPlayer,
            lastMove: game.moveHistory.first
          ) {
            withAnimation(.easeInOut(duration: 0.25)) {
              game.revealCurrentPlayerRack()
            }
          }
          .transition(.opacity)
        }

        // Floating dragged tile that tracks finger 1:1 across the entire iPad canvas
        if let drag = dragController.activeDrag {
          let tileAngle = dragController.floatingTileRotationDegrees(for: drag)
          TileView(
            tile: drag.tile,
            size: drag.tileSize,
            isSelected: true,
            isPending: true
          )
          .rotationEffect(.degrees(tileAngle))
          .animation(.spring(response: 0.24, dampingFraction: 0.78), value: tileAngle)
          .scaleEffect(1.18)
          .shadow(color: .black.opacity(0.45), radius: 16, y: 10)
          .position(drag.location)
          .allowsHitTesting(false)
          .zIndex(999)
        }
      }
      .coordinateSpace(name: "boardCanvas")
    }
    .preferredColorScheme(.dark)
    .onReceive(clockTimer) { _ in
      game.tickTimer()
    }
    .sheet(isPresented: $showingNewGame) {
      NewGameSheet(
        currentStrict: game.strictDictionary,
        currentCurtain: game.usePassCurtain,
        currentTabletop: game.tabletopFaceToFace,
        currentTimeLimitMinutes: game.timeLimitMinutes
      ) { names, strict, curtain, tabletop, timeLimit in
        game.startNewGame(
          playerNames: names,
          strictDictionary: strict,
          usePassCurtain: curtain,
          tabletopFaceToFace: tabletop,
          timeLimitMinutes: timeLimit
        )
        game.revealCurrentPlayerRack()
      }
    }
    .sheet(isPresented: $showingSwapSheet) {
      SwapTilesSheet(
        rack: game.currentPlayer.rack,
        bagCount: game.bag.count
      ) { tileIDs in
        _ = game.swapTiles(tileIDs)
      }
    }
    .sheet(isPresented: $showingRules) {
      RulesSheet()
    }
    .sheet(isPresented: $showingHistory) {
      MoveHistorySheet(history: game.moveHistory)
    }
    .sheet(
      isPresented: Binding(
        get: { game.pendingBlankPosition != nil },
        set: { presented in
          if !presented, let pos = game.pendingBlankPosition {
            game.returnTileToRack(at: pos)
          }
        }
      )
    ) {
      if let pos = game.pendingBlankPosition {
        BlankTilePickerSheet(
          onPick: { ch in
            game.assignBlankLetter(ch, at: pos)
          },
          onCancel: {
            game.returnTileToRack(at: pos)
          }
        )
      }
    }
    .sheet(isPresented: $showingGameOver) {
      if let summary = game.endSummary {
        GameOverSheet(summary: summary) {
          showingNewGame = true
        }
      }
    }
    .onChange(of: game.isGameOver) { _, over in
      if over {
        showingGameOver = true
      }
    }
    .alert("Pass Your Turn?", isPresented: $showingPassConfirm) {
      Button("Pass Turn", role: .destructive) {
        game.passTurn()
      }
      Button("Cancel", role: .cancel) {}
    } message: {
      Text("You will score 0 points this turn. If all players pass twice in a row, the game ends.")
    }
  }

  // MARK: - 2-Player Tabletop Face-to-Face Portrait Layout (Player 2 Inverted Top, Player 1 Upright Bottom)

  private func tabletopPortraitLayout(size: CGSize) -> some View {
    let boardDim = max(300, min(size.width - 28, size.height - 436))

    return VStack(spacing: 8) {
      // TOP: Player 2 (rotated 180 degrees for opponent sitting at top of iPad)
      tabletopPlayerStation(playerIndex: 1, tileSize: 50, isCompact: false)
        .rotationEffect(.degrees(180))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("player2_inverted_station")

      Spacer(minLength: 0)

      // CENTER: Shared utility bar + 15x15 Liquid Glass Board
      VStack(spacing: 8) {
        sharedUtilityBar
        BoardView(game: game, dragController: dragController, boardDimension: boardDim)
      }

      Spacer(minLength: 0)

      // BOTTOM: Player 1 (upright for player sitting at bottom of iPad)
      tabletopPlayerStation(playerIndex: 0, tileSize: 50, isCompact: false)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("player1_upright_station")
    }
    .padding(.horizontal, 14)
    .padding(.vertical, 8)
  }

  // MARK: - 2-Player Tabletop Face-to-Face Landscape Layout

  private func tabletopLandscapeLayout(size: CGSize) -> some View {
    let boardDim = max(300, min(size.height - 238, size.width - 240))

    return VStack(spacing: 8) {
      // TOP: Player 2 single-row horizontal Liquid Glass dock (rotated 180 degrees)
      tabletopPlayerStation(playerIndex: 1, tileSize: 44, isCompact: true)
        .rotationEffect(.degrees(180))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("player2_inverted_station")

      // CENTER: Board flanked by Liquid Glass utility pills
      HStack(spacing: 16) {
        Spacer(minLength: 0)
        BoardView(game: game, dragController: dragController, boardDimension: boardDim)
        VStack(spacing: 10) {
          bagPill
          if game.isTimerEnabled {
            pauseTimerButton
          }
          toggle3DBoardButton
          flipBoardButton
          rotateBoard90Button
          historyButton
          rulesButton
          newGameButton
        }
        Spacer(minLength: 0)
      }

      // BOTTOM: Player 1 single-row horizontal Liquid Glass dock (upright)
      tabletopPlayerStation(playerIndex: 0, tileSize: 44, isCompact: true)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("player1_upright_station")
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 8)
  }

  // MARK: - Tabletop Player Station (Liquid Glass)

  @ViewBuilder
  private func tabletopPlayerStation(
    playerIndex: Int,
    tileSize: CGFloat,
    isCompact: Bool
  ) -> some View {
    if game.players.indices.contains(playerIndex) {
      let player = game.players[playerIndex]
      let isCurrent = playerIndex == game.currentPlayerIndex && !game.isGameOver
      let evaluation = isCurrent ? game.evaluateCurrentMove() : .empty
      let validScore: Int? = {
        if case let .valid(_, score, _) = evaluation { return score }
        return nil
      }()

      if isCompact {
        // Single-row Landscape dock
        LiquidGlassContainer(spacing: 10) {
          HStack(spacing: 12) {
            playerBadge(player: player, isCurrent: isCurrent)
            Spacer(minLength: 4)
            RackView(
              game: game,
              dragController: dragController,
              playerIndex: playerIndex,
              tileSize: tileSize,
              isInverted: playerIndex == 1
            )
            Spacer(minLength: 4)
            stationActionPills(
              playerIndex: playerIndex,
              player: player,
              isCurrent: isCurrent,
              validScore: validScore
            )
          }
          .padding(.horizontal, 14)
          .padding(.vertical, 8)
          .liquidGlassCard(
            cornerRadius: 24,
            tint: isCurrent ? player.accent.color.opacity(0.18) : Color.white.opacity(0.03),
            interactive: false
          )
        }
      } else {
        // Two-row Portrait station: Controls & Score on inner edge, Rack on outer edge closest to player
        LiquidGlassContainer(spacing: 8) {
          VStack(spacing: 8) {
            // Row 1: Score + Live Status + Liquid Glass Action Pills
            HStack(spacing: 10) {
              playerBadge(player: player, isCurrent: isCurrent)

              // Live status / word preview pill
              stationStatusPill(
                player: player,
                isCurrent: isCurrent,
                evaluation: evaluation
              )

              Spacer(minLength: 4)

              stationActionPills(
                playerIndex: playerIndex,
                player: player,
                isCurrent: isCurrent,
                validScore: validScore
              )
            }

            // Row 2: Player's 7-Tile Rack
            RackView(
              game: game,
              dragController: dragController,
              playerIndex: playerIndex,
              tileSize: tileSize,
              isInverted: playerIndex == 1
            )
          }
          .padding(.horizontal, 14)
          .padding(.vertical, 10)
          .liquidGlassCard(
            cornerRadius: 26,
            tint: isCurrent ? player.accent.color.opacity(0.18) : Color.white.opacity(0.03),
            interactive: false
          )
        }
      }
    }
  }

  private func playerBadge(player: Player, isCurrent: Bool) -> some View {
    HStack(spacing: 8) {
      Circle()
        .fill(player.accent.color.gradient)
        .frame(width: 10, height: 10)
        .shadow(color: isCurrent ? player.accent.color : .clear, radius: 5)

      VStack(alignment: .leading, spacing: 2) {
        HStack(spacing: 5) {
          Text(player.name)
            .font(.system(size: 14, weight: .bold))
            .foregroundStyle(.white)
            .fixedSize(horizontal: true, vertical: false)
          if isCurrent {
            Text("TURN")
              .font(.system(size: 9, weight: .black))
              .foregroundStyle(.white)
              .fixedSize(horizontal: true, vertical: false)
              .padding(.horizontal, 6)
              .padding(.vertical, 2)
              .background(player.accent.color, in: Capsule())
          }
        }
        HStack(spacing: 6) {
          Text("\(player.rack.count) tiles")
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(.white.opacity(0.60))
            .fixedSize(horizontal: true, vertical: false)

          if game.isTimerEnabled {
            timerLabel(seconds: player.remainingSeconds, isCurrent: isCurrent)
          }
        }
      }

      Text("\(player.score)")
        .font(.system(size: 22, weight: .bold))
        .monospacedDigit()
        .foregroundStyle(isCurrent ? Color(red: 0.99, green: 0.89, blue: 0.62) : .white.opacity(0.85))
        .fixedSize(horizontal: true, vertical: false)
        .padding(.leading, 4)
    }
    .padding(.horizontal, 12)
    .padding(.vertical, 6)
    .liquidGlassCapsule(tint: isCurrent ? player.accent.color.opacity(0.26) : nil, interactive: false)
  }

  private func timerLabel(seconds: Int, isCurrent: Bool) -> some View {
    let timerColor: Color = {
      if game.isTimerPaused { return .white.opacity(0.45) }
      if seconds <= 30 { return Color(red: 1.0, green: 0.36, blue: 0.36) }
      if seconds <= 120 { return Color(red: 1.0, green: 0.76, blue: 0.28) }
      return isCurrent ? .white.opacity(0.95) : .white.opacity(0.55)
    }()

    return HStack(spacing: 3) {
      Image(systemName: game.isTimerPaused ? "pause.circle.fill" : "timer")
        .font(.system(size: 10, weight: .semibold))
      Text(WordGameEngine.formattedTime(seconds))
        .font(.system(size: 11, weight: .semibold))
        .monospacedDigit()
    }
    .foregroundStyle(timerColor)
    .fixedSize(horizontal: true, vertical: false)
    .padding(.horizontal, 6)
    .padding(.vertical, 2)
    .background(
      timerColor.opacity(seconds <= 120 && !game.isTimerPaused ? 0.18 : 0.08),
      in: Capsule()
    )
    .accessibilityLabel("Time remaining \(WordGameEngine.formattedTime(seconds))")
  }

  private func stationStatusPill(
    player: Player,
    isCurrent: Bool,
    evaluation: MoveEvaluation
  ) -> some View {
    Group {
      if !isCurrent {
        Text("Waiting for \(game.currentPlayer.name)")
          .font(.system(size: 12, weight: .medium))
          .foregroundStyle(.white.opacity(0.55))
          .multilineTextAlignment(.leading)
          .fixedSize(horizontal: false, vertical: true)
      } else {
        switch evaluation {
        case .empty:
          Text(game.bannerMessage ?? "Tap or drag tiles to board")
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(.white.opacity(0.85))
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)

        case .needsBlankLetter:
          Label("Pick blank letter", systemImage: "sparkle")
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(.yellow)
            .fixedSize(horizontal: false, vertical: true)

        case let .invalid(reason):
          HStack(alignment: .top, spacing: 5) {
            Image(systemName: "exclamationmark.triangle.fill")
              .font(.system(size: 12, weight: .semibold))
            Text(reason)
              .font(.system(size: 12, weight: .semibold))
              .multilineTextAlignment(.leading)
              .fixedSize(horizontal: false, vertical: true)
          }
          .foregroundStyle(Color(red: 1.0, green: 0.78, blue: 0.56))

        case let .valid(words, totalScore, isBingo):
          HStack(spacing: 6) {
            Image(systemName: "checkmark.circle.fill")
              .foregroundStyle(Color(red: 0.30, green: 0.90, blue: 0.62))
            Text(words.map(\.word).joined(separator: " + "))
              .font(.system(size: 13, weight: .bold))
              .foregroundStyle(.white)
              .fixedSize(horizontal: false, vertical: true)
            Text("+\(totalScore)\(isBingo ? " BINGO!" : "")")
              .font(.system(size: 13, weight: .bold))
              .foregroundStyle(Color(red: 0.36, green: 0.95, blue: 0.65))
              .fixedSize(horizontal: true, vertical: false)
          }
        }
      }
    }
    .padding(.horizontal, 12)
    .padding(.vertical, 6)
    .liquidGlassCard(cornerRadius: 16, tint: nil, interactive: false)
    .layoutPriority(1)
  }

  private func stationActionPills(
    playerIndex: Int,
    player: Player,
    isCurrent: Bool,
    validScore: Int?
  ) -> some View {
    HStack(spacing: 6) {
      // Shuffle is always available so the waiting player can organize their rack
      glassIconButton(
        icon: "shuffle",
        label: "Shuffle",
        disabled: player.rack.count < 2 || game.isGameOver,
        id: "p\(playerIndex)_shuffle_button"
      ) {
        withAnimation(.spring(response: 0.28, dampingFraction: 0.78)) {
          game.shuffleRack(forPlayerIndex: playerIndex)
        }
      }

      glassIconButton(
        icon: "arrow.uturn.backward",
        label: "Recall",
        disabled: !isCurrent || game.pendingPlacements.isEmpty,
        id: "p\(playerIndex)_recall_button"
      ) {
        game.recallAllPendingTiles()
      }

      glassIconButton(
        icon: "arrow.triangle.2.circlepath",
        label: "Swap",
        disabled: !isCurrent || !game.canSwapTiles,
        id: "p\(playerIndex)_swap_button"
      ) {
        showingSwapSheet = true
      }

      glassIconButton(
        icon: "forward.end",
        label: "Pass",
        disabled: !isCurrent || game.isGameOver,
        id: "p\(playerIndex)_pass_button"
      ) {
        showingPassConfirm = true
      }

      // Play Word primary Liquid Glass capsule
      Button {
        _ = game.commitCurrentMove()
      } label: {
        HStack(spacing: 5) {
          Image(systemName: "checkmark.seal.fill")
            .font(.system(size: 13, weight: .bold))
          if let score = validScore {
            Text("Play +\(score)")
          } else {
            Text("Play")
          }
        }
        .font(.system(size: 13, weight: .bold))
        .fixedSize(horizontal: true, vertical: false)
        .foregroundStyle(isCurrent && validScore != nil ? .white : .white.opacity(0.4))
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .liquidGlassCapsule(
          tint: isCurrent && validScore != nil
            ? Color(red: 0.16, green: 0.70, blue: 0.48)
            : nil,
          interactive: isCurrent && validScore != nil
        )
      }
      .buttonStyle(.plain)
      .disabled(!isCurrent || validScore == nil || game.isGameOver)
      .accessibilityIdentifier("p\(playerIndex)_play_word_button")
    }
  }

  private func glassIconButton(
    icon: String,
    label: String,
    disabled: Bool,
    id: String,
    action: @escaping () -> Void
  ) -> some View {
    Button(action: action) {
      Image(systemName: icon)
        .font(.system(size: 14, weight: .semibold))
        .foregroundStyle(disabled ? .white.opacity(0.28) : .white.opacity(0.92))
        .frame(width: 36, height: 36)
        .liquidGlassCircle(tint: nil, interactive: !disabled)
    }
    .buttonStyle(.plain)
    .disabled(disabled)
    .accessibilityLabel(label)
    .accessibilityIdentifier(id)
  }

  private var sharedUtilityBar: some View {
    LiquidGlassContainer(spacing: 8) {
      HStack(spacing: 8) {
        brandHeader
        Spacer()
        bagPill
        if game.isTimerEnabled {
          pauseTimerButton
        }
        toggle3DBoardButton
        flipBoardButton
        rotateBoard90Button
        historyButton
        rulesButton
        newGameButton
      }
      .padding(.horizontal, 12)
      .padding(.vertical, 6)
      .liquidGlassCapsule(tint: Color.white.opacity(0.04), interactive: false)
    }
  }

  // MARK: - 3-4 Player Pass & Play Layouts (Liquid Glass)

  private func multiPlayerLandscapeLayout(size: CGSize) -> some View {
    let sidebarWidth: CGFloat = min(350, max(300, size.width * 0.29))
    let availableBoardHeight = size.height - 134
    let availableBoardWidth = size.width - sidebarWidth - 48
    let boardDim = max(360, min(availableBoardHeight, availableBoardWidth))

    return HStack(spacing: 20) {
      VStack(spacing: 14) {
        Spacer(minLength: 4)
        BoardView(game: game, dragController: dragController, boardDimension: boardDim)
        RackView(game: game, dragController: dragController, tileSize: 54)
        Spacer(minLength: 4)
      }
      .frame(maxWidth: .infinity)

      sidebarPanel
        .frame(width: sidebarWidth)
    }
    .padding(.horizontal, 20)
    .padding(.vertical, 12)
  }

  private func multiPlayerPortraitLayout(size: CGSize) -> some View {
    let boardDim = max(320, min(size.width - 32, size.height - 440))

    return VStack(spacing: 10) {
      sharedUtilityBar

      HStack(spacing: 10) {
        ForEach(Array(game.players.enumerated()), id: \.element.id) { idx, player in
          playerCard(player: player, isCurrent: idx == game.currentPlayerIndex && !game.isGameOver)
        }
      }

      Spacer(minLength: 2)
      BoardView(game: game, dragController: dragController, boardDimension: boardDim)
      Spacer(minLength: 2)

      moveStatusCard
      RackView(game: game, dragController: dragController, tileSize: 52)
      actionControlsGrid
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 10)
  }

  // MARK: - Shared Components

  private var sidebarPanel: some View {
    VStack(spacing: 14) {
      HStack {
        brandHeader
        Spacer()
        rulesButton
        newGameButton
      }

      HStack(spacing: 8) {
        bagPill
        Spacer()
        Text("Turn \(game.turnNumber)")
          .font(.system(size: 13, weight: .semibold))
          .fixedSize(horizontal: true, vertical: false)
          .foregroundStyle(.white.opacity(0.75))
          .padding(.horizontal, 10)
          .padding(.vertical, 6)
          .liquidGlassCapsule(interactive: false)
      }

      VStack(spacing: 8) {
        ForEach(Array(game.players.enumerated()), id: \.element.id) { idx, player in
          playerCard(player: player, isCurrent: idx == game.currentPlayerIndex && !game.isGameOver)
        }
      }

      moveStatusCard
      actionControlsGrid

      VStack(alignment: .leading, spacing: 8) {
        Text("MOVE HISTORY")
          .font(.system(size: 11, weight: .heavy))
          .tracking(1.4)
          .foregroundStyle(.white.opacity(0.55))

        if game.moveHistory.isEmpty {
          Text("Place tiles on ★ to start.")
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(.white.opacity(0.45))
            .fixedSize(horizontal: false, vertical: true)
        } else {
          ScrollView {
            LazyVStack(alignment: .leading, spacing: 6) {
              ForEach(game.moveHistory) { record in
                historyRow(record)
              }
            }
          }
        }
      }
      .padding(12)
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      .liquidGlassCard(cornerRadius: 16)
    }
    .padding(14)
    .liquidGlassCard(cornerRadius: 24)
  }

  private var brandHeader: some View {
    HStack(spacing: 8) {
      ZStack {
        RoundedRectangle(cornerRadius: 7, style: .continuous)
          .fill(Color(red: 0.97, green: 0.92, blue: 0.76))
          .frame(width: 26, height: 26)
        Text("S")
          .font(.system(size: 16, weight: .black))
          .foregroundStyle(Color(red: 0.16, green: 0.12, blue: 0.08))
      }
      Text("SPELLBOARD")
        .font(.system(size: 15, weight: .bold))
        .tracking(1.1)
        .foregroundStyle(.white)
        .fixedSize(horizontal: true, vertical: false)
      if game.isTabletopTwoPlayerActive {
        Text("TABLETOP")
          .font(.system(size: 10, weight: .bold))
          .tracking(1.0)
          .foregroundStyle(.white.opacity(0.65))
          .fixedSize(horizontal: true, vertical: false)
          .padding(.horizontal, 7)
          .padding(.vertical, 3)
          .background(Color.white.opacity(0.10), in: Capsule())
      }
    }
  }

  private var bagPill: some View {
    HStack(spacing: 5) {
      Image(systemName: "bag.fill")
        .font(.system(size: 11))
        .foregroundStyle(Color(red: 0.96, green: 0.84, blue: 0.50))
      Text("\(game.bag.count) in bag")
        .font(.system(size: 12, weight: .semibold))
        .monospacedDigit()
        .foregroundStyle(.white)
        .fixedSize(horizontal: true, vertical: false)
    }
    .padding(.horizontal, 11)
    .padding(.vertical, 6)
    .liquidGlassCapsule(interactive: false)
  }

  private var pauseTimerButton: some View {
    Button {
      game.toggleTimerPause()
    } label: {
      Image(systemName: game.isTimerPaused ? "play.fill" : "pause.fill")
        .font(.system(size: 13, weight: .semibold))
        .foregroundStyle(game.isTimerPaused ? Color(red: 1.0, green: 0.78, blue: 0.30) : .white.opacity(0.90))
        .frame(width: 32, height: 32)
        .liquidGlassCircle(tint: game.isTimerPaused ? Color.orange.opacity(0.28) : nil)
    }
    .buttonStyle(.plain)
    .accessibilityLabel(game.isTimerPaused ? "Resume Timer" : "Pause Timer")
    .accessibilityIdentifier("pause_timer_button")
  }

  private var toggle3DBoardButton: some View {
    Button {
      withAnimation(.spring(response: 0.45, dampingFraction: 0.82)) {
        dragController.is3DMode.toggle()
      }
    } label: {
      Image(systemName: dragController.is3DMode ? "cube.fill" : "square.grid.2x2")
        .font(.system(size: 13, weight: .semibold))
        .foregroundStyle(dragController.is3DMode ? Color(red: 0.42, green: 0.94, blue: 0.72) : .white.opacity(0.90))
        .frame(width: 32, height: 32)
        .liquidGlassCircle(tint: dragController.is3DMode ? Color(red: 0.16, green: 0.68, blue: 0.46).opacity(0.28) : nil)
    }
    .buttonStyle(.plain)
    .accessibilityLabel(dragController.is3DMode ? "Switch to Flat 2D Board" : "Switch to 3D Board")
    .accessibilityIdentifier("toggle_3d_board_button")
  }

  private var flipBoardButton: some View {
    Button {
      withAnimation(.spring(response: 0.45, dampingFraction: 0.80)) {
        dragController.boardQuarterTurns += 2
      }
    } label: {
      Image(systemName: "arrow.up.arrow.down")
        .font(.system(size: 14, weight: .semibold))
        .foregroundStyle(.white.opacity(0.90))
        .frame(width: 32, height: 32)
        .liquidGlassCircle()
    }
    .buttonStyle(.plain)
    .accessibilityLabel("Flip Board 180 Degrees")
    .accessibilityIdentifier("flip_board_180_button")
  }

  private var rotateBoard90Button: some View {
    Button {
      withAnimation(.spring(response: 0.45, dampingFraction: 0.80)) {
        dragController.boardQuarterTurns += 1
      }
    } label: {
      Image(systemName: "rotate.right")
        .font(.system(size: 14, weight: .semibold))
        .foregroundStyle(.white.opacity(0.90))
        .frame(width: 32, height: 32)
        .liquidGlassCircle()
    }
    .buttonStyle(.plain)
    .accessibilityLabel("Rotate Board 90 Degrees")
    .accessibilityIdentifier("rotate_board_90_button")
  }

  private var historyButton: some View {
    Button {
      showingHistory = true
    } label: {
      Image(systemName: "clock.arrow.circlepath")
        .font(.system(size: 15, weight: .semibold))
        .foregroundStyle(.white.opacity(0.88))
        .frame(width: 32, height: 32)
        .liquidGlassCircle()
    }
    .buttonStyle(.plain)
    .accessibilityLabel("Move History")
  }

  private var rulesButton: some View {
    Button {
      showingRules = true
    } label: {
      Image(systemName: "questionmark.circle")
        .font(.system(size: 16, weight: .semibold))
        .foregroundStyle(.white.opacity(0.88))
        .frame(width: 32, height: 32)
        .liquidGlassCircle()
    }
    .buttonStyle(.plain)
    .accessibilityLabel("Rules")
  }

  private var newGameButton: some View {
    Button {
      showingNewGame = true
    } label: {
      Image(systemName: "plus.circle.fill")
        .font(.system(size: 16, weight: .semibold))
        .foregroundStyle(Color(red: 0.97, green: 0.86, blue: 0.54))
        .frame(width: 32, height: 32)
        .liquidGlassCircle()
    }
    .buttonStyle(.plain)
    .accessibilityLabel("New Game")
    .accessibilityIdentifier("new_game_button")
  }

  private func playerCard(player: Player, isCurrent: Bool) -> some View {
    HStack(spacing: 10) {
      RoundedRectangle(cornerRadius: 4, style: .continuous)
        .fill(player.accent.color)
        .frame(width: 5, height: 32)

      VStack(alignment: .leading, spacing: 2) {
        HStack(spacing: 6) {
          Text(player.name)
            .font(.system(size: 14, weight: .bold))
            .foregroundStyle(.white)
            .fixedSize(horizontal: false, vertical: true)
          if isCurrent {
            Text("TURN")
              .font(.system(size: 9, weight: .black))
              .foregroundStyle(.white)
              .fixedSize(horizontal: true, vertical: false)
              .padding(.horizontal, 6)
              .padding(.vertical, 2)
              .background(player.accent.color, in: Capsule())
          }
        }
        HStack(spacing: 6) {
          Text("\(player.rack.count) tiles")
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(.white.opacity(0.55))
            .fixedSize(horizontal: true, vertical: false)
          if game.isTimerEnabled {
            timerLabel(seconds: player.remainingSeconds, isCurrent: isCurrent)
          }
        }
      }

      Spacer()

      Text("\(player.score)")
        .font(.system(size: 22, weight: .bold))
        .monospacedDigit()
        .foregroundStyle(isCurrent ? Color(red: 0.98, green: 0.88, blue: 0.60) : .white.opacity(0.88))
        .fixedSize(horizontal: true, vertical: false)
    }
    .padding(.horizontal, 12)
    .padding(.vertical, 8)
    .liquidGlassCard(
      cornerRadius: 14,
      tint: isCurrent ? player.accent.color.opacity(0.24) : nil
    )
  }

  private var moveStatusCard: some View {
    let evaluation = game.evaluateCurrentMove()
    return HStack(spacing: 10) {
      switch evaluation {
      case .empty:
        Image(systemName: "hand.point.up.left.fill")
          .foregroundStyle(Color(red: 0.92, green: 0.80, blue: 0.50))
        Text(game.bannerMessage ?? "\(game.currentPlayer.name)'s turn — tap or drag tiles")
          .font(.system(size: 13, weight: .medium))
          .foregroundStyle(.white.opacity(0.85))
          .fixedSize(horizontal: false, vertical: true)
        Spacer()

      case .needsBlankLetter:
        Image(systemName: "sparkle").foregroundStyle(.yellow)
        Text("Pick a letter for your blank tile")
          .font(.system(size: 13, weight: .semibold))
          .foregroundStyle(.white)
          .fixedSize(horizontal: false, vertical: true)
        Spacer()

      case let .invalid(reason):
        Image(systemName: "exclamationmark.triangle.fill")
          .foregroundStyle(Color(red: 0.95, green: 0.55, blue: 0.30))
        Text(reason)
          .font(.system(size: 13, weight: .semibold))
          .foregroundStyle(Color(red: 1.0, green: 0.84, blue: 0.72))
          .fixedSize(horizontal: false, vertical: true)
        Spacer()

      case let .valid(words, totalScore, isBingo):
        Image(systemName: "checkmark.circle.fill")
          .foregroundStyle(Color(red: 0.25, green: 0.84, blue: 0.56))
        Text(words.map(\.word).joined(separator: " + "))
          .font(.system(size: 14, weight: .bold))
          .foregroundStyle(.white)
          .fixedSize(horizontal: false, vertical: true)
        Spacer()
        Text("+\(totalScore)\(isBingo ? " ★" : "")")
          .font(.system(size: 18, weight: .bold))
          .monospacedDigit()
          .foregroundStyle(Color(red: 0.32, green: 0.92, blue: 0.62))
          .fixedSize(horizontal: true, vertical: false)
      }
    }
    .padding(.horizontal, 12)
    .padding(.vertical, 10)
    .liquidGlassCard(cornerRadius: 14)
  }

  private var actionControlsGrid: some View {
    let evaluation = game.evaluateCurrentMove()
    let validScore: Int? = {
      if case let .valid(_, score, _) = evaluation { return score }
      return nil
    }()

    return VStack(spacing: 8) {
      Button {
        _ = game.commitCurrentMove()
      } label: {
        HStack(spacing: 8) {
          Image(systemName: "checkmark.seal.fill")
          if let score = validScore {
            Text("Play Word (+\(score) pts)")
          } else {
            Text("Play Word")
          }
        }
        .font(.system(size: 16, weight: .bold))
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .liquidGlassCapsule(
          tint: validScore != nil ? Color(red: 0.16, green: 0.68, blue: 0.46) : nil,
          interactive: validScore != nil
        )
      }
      .buttonStyle(.plain)
      .disabled(validScore == nil || game.isGameOver)
      .accessibilityIdentifier("play_word_button")

      HStack(spacing: 8) {
        secondaryButton(
          title: "Recall",
          icon: "arrow.uturn.backward",
          disabled: game.pendingPlacements.isEmpty || game.isGameOver
        ) {
          game.recallAllPendingTiles()
        }
        secondaryButton(
          title: "Shuffle",
          icon: "shuffle",
          disabled: game.currentPlayer.rack.count < 2 || game.isGameOver
        ) {
          withAnimation(.spring(response: 0.28, dampingFraction: 0.78)) {
            game.shuffleRack()
          }
        }
        secondaryButton(
          title: "Swap",
          icon: "arrow.triangle.2.circlepath",
          disabled: !game.canSwapTiles
        ) {
          showingSwapSheet = true
        }
        secondaryButton(
          title: "Pass",
          icon: "forward.end",
          disabled: game.isGameOver
        ) {
          showingPassConfirm = true
        }
      }
    }
  }

  private func secondaryButton(
    title: String,
    icon: String,
    disabled: Bool,
    action: @escaping () -> Void
  ) -> some View {
    Button(action: action) {
      VStack(spacing: 3) {
        Image(systemName: icon)
          .font(.system(size: 14, weight: .semibold))
        Text(title)
          .font(.system(size: 11, weight: .bold))
          .fixedSize(horizontal: true, vertical: false)
      }
      .foregroundStyle(disabled ? .white.opacity(0.28) : .white.opacity(0.9))
      .frame(maxWidth: .infinity)
      .padding(.vertical, 8)
      .liquidGlassCard(cornerRadius: 12, interactive: !disabled)
    }
    .buttonStyle(.plain)
    .disabled(disabled)
  }

  private func historyRow(_ record: MoveRecord) -> some View {
    HStack(alignment: .top, spacing: 8) {
      Circle()
        .fill(record.accent.color)
        .frame(width: 7, height: 7)
        .padding(.top, 4)

      Text(record.playerName)
        .font(.system(size: 12, weight: .bold))
        .foregroundStyle(.white.opacity(0.9))
        .fixedSize(horizontal: true, vertical: false)

      switch record.action {
      case let .played(words, score, isBingo):
        Text(words.joined(separator: ", "))
          .font(.system(size: 12, weight: .semibold))
          .foregroundStyle(Color(red: 0.96, green: 0.87, blue: 0.62))
          .fixedSize(horizontal: false, vertical: true)
        Spacer()
        Text("+\(score)\(isBingo ? "★" : "")")
          .font(.system(size: 12, weight: .bold))
          .monospacedDigit()
          .foregroundStyle(Color(red: 0.35, green: 0.88, blue: 0.60))
          .fixedSize(horizontal: true, vertical: false)

      case let .swapped(count):
        Text("swapped \(count)")
          .font(.system(size: 12, weight: .medium))
          .foregroundStyle(.white.opacity(0.6))
        Spacer()

      case .passed:
        Text("passed")
          .font(.system(size: 12, weight: .medium))
          .foregroundStyle(.white.opacity(0.5))
        Spacer()
      }
    }
    .padding(.vertical, 2)
  }
}

private struct MoveHistorySheet: View {
  let history: [MoveRecord]
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    NavigationStack {
      Group {
        if history.isEmpty {
          ContentUnavailableView(
            "No Moves Yet",
            systemImage: "clock.arrow.circlepath",
            description: Text("Played words, swaps, and passes will appear here.")
          )
        } else {
          List(history) { record in
            HStack(spacing: 10) {
              Circle()
                .fill(record.accent.color)
                .frame(width: 10, height: 10)
              Text(record.playerName)
                .font(.headline)
              switch record.action {
              case let .played(words, score, isBingo):
                Text(words.joined(separator: ", "))
                  .font(.body)
                  .foregroundStyle(.secondary)
                  .fixedSize(horizontal: false, vertical: true)
                Spacer()
                Text("+\(score)\(isBingo ? " ★" : "")")
                  .font(.headline)
                  .monospacedDigit()
                  .foregroundStyle(.green)
                  .fixedSize(horizontal: true, vertical: false)
              case let .swapped(count):
                Text("Swapped \(count) tile\(count == 1 ? "" : "s")")
                  .foregroundStyle(.secondary)
                Spacer()
              case .passed:
                Text("Passed")
                  .foregroundStyle(.secondary)
                Spacer()
              }
            }
          }
        }
      }
      .navigationTitle("Move History")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .confirmationAction) {
          Button("Done") { dismiss() }
        }
      }
    }
    .presentationDetents([.medium, .large])
  }
}
