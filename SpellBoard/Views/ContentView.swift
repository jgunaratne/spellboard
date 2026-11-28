import SwiftUI

public struct ContentView: View {
  @Environment(\.horizontalSizeClass) private var horizontalSizeClass
  @Environment(\.verticalSizeClass) private var verticalSizeClass
  @State private var game = WordGameEngine()
  @State private var dragController = TileDragController()
  @State private var showingNewGame = false
  @State private var showingSwapSheet = false
  @State private var showingRules = false
  @State private var showingHistory = false
  @State private var showingPassConfirm = false
  @State private var showingGameOver = false
  @State private var computerFadeTask: Task<Void, Never>? = nil

  private let clockTimer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

  public init() {}

  public var body: some View {
    GeometryReader { proxy in
      let isLandscape = proxy.size.width > proxy.size.height
      let isCompactPhoneLandscape = verticalSizeClass == .compact
      let isCompactPhonePortrait = !isCompactPhoneLandscape && (horizontalSizeClass == .compact || proxy.size.width < 600)
      ZStack {
        LiquidGlassBackdrop()

        if isCompactPhoneLandscape {
          compactPhoneLandscapeLayout(size: proxy.size)
        } else if isCompactPhonePortrait {
          compactPhoneLayout(size: proxy.size)
        } else if game.isVsComputer {
          soloComputerLayout(size: proxy.size, isLandscape: isLandscape)
        } else if game.isTabletopTwoPlayerActive {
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
            isPending: true,
            showShadow: false
          )
          .rotationEffect(.degrees(tileAngle))
          .animation(.spring(response: 0.24, dampingFraction: 0.78), value: tileAngle)
          .scaleEffect(1.18)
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
    .task(id: "\(game.turnNumber)-\(game.currentPlayerIndex)-\(game.isVsComputer)-\(game.isGameOver)") {
      guard game.isComputerTurn else { return }
      game.isComputerThinking = true
      let snapshot = game.makeBoardSnapshot()
      let difficulty = game.aiDifficulty

      // Run AI search off main thread with a brief natural pacing pause
      async let delay: Void = {
        try? await Task.sleep(nanoseconds: 650_000_000)
      }()
      async let move: ComputerDecision = Task.detached(priority: .userInitiated) {
        ComputerOpponent.chooseMove(snapshot: snapshot, difficulty: difficulty)
      }.value

      let (_, decision) = await (delay, move)
      guard !Task.isCancelled, game.isComputerTurn else { return }
      withAnimation(.spring(response: 0.35, dampingFraction: 0.80)) {
        game.applyComputerDecision(decision)
      }
      if case .play = decision {
        computerFadeTask?.cancel()
        game.computerHighlightIntensity = 1.0
        computerFadeTask = Task { @MainActor in
          try? await Task.sleep(nanoseconds: 1_200_000_000)
          guard !Task.isCancelled else { return }
          withAnimation(.easeInOut(duration: 2.2)) {
            game.computerHighlightIntensity = 0.0
          }
        }
      }
    }
    .sheet(isPresented: $showingNewGame) {
      NewGameSheet(
        currentStrict: game.strictDictionary,
        currentCurtain: game.usePassCurtain,
        currentTabletop: game.tabletopFaceToFace,
        currentTimeLimitMinutes: game.timeLimitMinutes,
        currentVsComputer: game.isVsComputer,
        currentDifficulty: game.aiDifficulty
      ) { names, strict, curtain, tabletop, timeLimit, vsComputer, difficulty in
        game.startNewGame(
          playerNames: names,
          strictDictionary: strict,
          usePassCurtain: curtain,
          tabletopFaceToFace: tabletop,
          timeLimitMinutes: timeLimit,
          vsComputer: vsComputer,
          aiDifficulty: difficulty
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

  // MARK: - Compact iPhone Landscape Layout (Side-by-Side Board + Control Column)

  private func compactPhoneLandscapeLayout(size: CGSize) -> some View {
    let inset: CGFloat = 10
    let spacing: CGFloat = 12
    let availableHeight = max(240, size.height - inset * 2)
    let availableWidth = max(480, size.width - inset * 2)
    let boardDim = max(240, min(availableHeight, availableWidth * 0.48))
    let rightWidth = max(240, availableWidth - boardDim - spacing)
    let rackTileSize = min(44, max(30, floor((rightWidth - 54) / 7)))

    let activeHumanIndex = game.isVsComputer ? 0 : game.currentPlayerIndex
    let activePlayer = game.players.indices.contains(activeHumanIndex) ? game.players[activeHumanIndex] : game.currentPlayer
    let isHumanTurn = activeHumanIndex == game.currentPlayerIndex && !game.isGameOver
    let evaluation = isHumanTurn ? game.evaluateCurrentMove() : .empty
    let validScore: Int? = {
      if case let .valid(_, score, _) = evaluation { return score }
      return nil
    }()

    return HStack(spacing: spacing) {
      // Left: Full-height square 15x15 Board
      BoardView(game: game, dragController: dragController, boardDimension: boardDim)

      // Right: Toolbar, Scoreboard, Status, Rack, and Actions
      VStack(spacing: 8) {
        LiquidGlassContainer(spacing: 8) {
          HStack(spacing: 8) {
            bagPill
            Spacer()
            compactPhoneOptionsCluster
          }
        }

        LiquidGlassContainer(spacing: 8) {
          HStack(spacing: 8) {
            ForEach(Array(game.players.enumerated()), id: \.element.id) { idx, player in
              compactPhonePlayerChip(
                player: player,
                isCurrent: idx == game.currentPlayerIndex && !game.isGameOver
              )
            }
          }
        }

        if game.isVsComputer && game.players.indices.contains(1) {
          RackView(
            game: game,
            dragController: dragController,
            playerIndex: 1,
            tileSize: min(28, rackTileSize),
            isInverted: false
          )
          .frame(maxWidth: .infinity, alignment: .center)
          .allowsHitTesting(false)
        }

        Spacer(minLength: 0)

        LiquidGlassContainer(spacing: 8) {
          VStack(spacing: 8) {
            stationStatusPill(
              player: activePlayer,
              isCurrent: isHumanTurn,
              evaluation: evaluation
            )
            .frame(maxWidth: .infinity)

            RackView(
              game: game,
              dragController: dragController,
              playerIndex: activeHumanIndex,
              tileSize: rackTileSize,
              isInverted: false
            )
            .frame(maxWidth: .infinity, alignment: .center)

            stationActionBar(
              playerIndex: activeHumanIndex,
              player: activePlayer,
              isCurrent: isHumanTurn,
              validScore: validScore
            )
            .frame(maxWidth: .infinity, alignment: .center)
          }
        }

        Spacer(minLength: 0)
      }
      .frame(width: rightWidth, height: availableHeight)
    }
    .padding(inset)
    .frame(width: size.width, height: size.height)
  }

  private var compactPhoneOptionsCluster: some View {
    HStack(spacing: 2) {
      Menu {
        Button {
          withAnimation(.spring(response: 0.42, dampingFraction: 0.82)) {
            dragController.is3DMode.toggle()
          }
        } label: {
          Label(
            dragController.is3DMode ? "Flat 2D Board" : "3D Board",
            systemImage: dragController.is3DMode ? "square.grid.2x2" : "cube.fill"
          )
        }

        if dragController.is3DMode && dragController.hasCustom3DTransform {
          Button {
            withAnimation(.spring(response: 0.42, dampingFraction: 0.80)) {
              dragController.reset3DTransform()
            }
          } label: {
            Label("Reset 3D View", systemImage: "arrow.counterclockwise")
          }
        }

        Button {
          withAnimation(.spring(response: 0.42, dampingFraction: 0.80)) {
            dragController.boardQuarterTurns += 2
          }
        } label: {
          Label("Flip Board 180°", systemImage: "arrow.up.arrow.down")
        }

        Button {
          withAnimation(.spring(response: 0.42, dampingFraction: 0.80)) {
            dragController.boardQuarterTurns += 1
          }
        } label: {
          Label("Rotate Board 90°", systemImage: "rotate.right")
        }

        if game.isTimerEnabled {
          Button {
            game.toggleTimerPause()
          } label: {
            Label(
              game.isTimerPaused ? "Resume Timer" : "Pause Timer",
              systemImage: game.isTimerPaused ? "play.fill" : "pause.fill"
            )
          }
        }

        Divider()

        Button {
          showingHistory = true
        } label: {
          Label("Move History", systemImage: "clock.arrow.circlepath")
        }

        Button {
          showingRules = true
        } label: {
          Label("Rules", systemImage: "questionmark.circle")
        }
      } label: {
        Image(systemName: "gearshape")
          .font(.system(size: 16, weight: .medium))
          .foregroundStyle(.white.opacity(0.92))
          .frame(width: 36, height: 36)
      }
      .accessibilityLabel("Board Options")

      toolbarIconButton(
        icon: "plus.circle.fill",
        label: "New Game",
        disabled: false,
        tint: Color(red: 0.97, green: 0.86, blue: 0.54),
        id: "new_game_button"
      ) {
        showingNewGame = true
      }
    }
    .padding(.horizontal, 4)
    .liquidGlassCapsule(tint: nil, interactive: false)
  }

  // MARK: - Compact iPhone Layout (Universal iPhone + iPad Support)

  private func compactPhoneLayout(size: CGSize) -> some View {
    let horizontalInset: CGFloat = 12
    let contentWidth = max(280, size.width - horizontalInset * 2)
    let extraComputerRackHeight: CGFloat = game.isVsComputer ? 46 : 0
    let boardDim = max(260, min(contentWidth, size.height - 295 - extraComputerRackHeight))
    let rackTileSize = min(44, max(32, floor((contentWidth - 62) / 7)))
    let activeHumanIndex = game.isVsComputer ? 0 : game.currentPlayerIndex
    let activePlayer = game.players.indices.contains(activeHumanIndex) ? game.players[activeHumanIndex] : game.currentPlayer
    let isHumanTurn = activeHumanIndex == game.currentPlayerIndex && !game.isGameOver
    let evaluation = isHumanTurn ? game.evaluateCurrentMove() : .empty
    let validScore: Int? = {
      if case let .valid(_, score, _) = evaluation { return score }
      return nil
    }()

    return VStack(spacing: 8) {
      // Top Compact Toolbar: Bag + Menu + New Game
      LiquidGlassContainer(spacing: 8) {
        HStack(spacing: 8) {
          bagPill
          Spacer()
          HStack(spacing: 2) {
            Menu {
              Button {
                withAnimation(.spring(response: 0.42, dampingFraction: 0.82)) {
                  dragController.is3DMode.toggle()
                }
              } label: {
                Label(
                  dragController.is3DMode ? "Flat 2D Board" : "3D Board",
                  systemImage: dragController.is3DMode ? "square.grid.2x2" : "cube.fill"
                )
              }

              if dragController.is3DMode && dragController.hasCustom3DTransform {
                Button {
                  withAnimation(.spring(response: 0.42, dampingFraction: 0.80)) {
                    dragController.reset3DTransform()
                  }
                } label: {
                  Label("Reset 3D View", systemImage: "arrow.counterclockwise")
                }
              }

              Button {
                withAnimation(.spring(response: 0.42, dampingFraction: 0.80)) {
                  dragController.boardQuarterTurns += 2
                }
              } label: {
                Label("Flip Board 180°", systemImage: "arrow.up.arrow.down")
              }

              Button {
                withAnimation(.spring(response: 0.42, dampingFraction: 0.80)) {
                  dragController.boardQuarterTurns += 1
                }
              } label: {
                Label("Rotate Board 90°", systemImage: "rotate.right")
              }

              if game.isTimerEnabled {
                Button {
                  game.toggleTimerPause()
                } label: {
                  Label(
                    game.isTimerPaused ? "Resume Timer" : "Pause Timer",
                    systemImage: game.isTimerPaused ? "play.fill" : "pause.fill"
                  )
                }
              }

              Divider()

              Button {
                showingHistory = true
              } label: {
                Label("Move History", systemImage: "clock.arrow.circlepath")
              }

              Button {
                showingRules = true
              } label: {
                Label("Rules", systemImage: "questionmark.circle")
              }
            } label: {
              Image(systemName: "gearshape")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(.white.opacity(0.92))
                .frame(width: 36, height: 36)
            }
            .accessibilityLabel("Board Options")

            toolbarIconButton(
              icon: "plus.circle.fill",
              label: "New Game",
              disabled: false,
              tint: Color(red: 0.97, green: 0.86, blue: 0.54),
              id: "new_game_button"
            ) {
              showingNewGame = true
            }
          }
          .padding(.horizontal, 4)
          .liquidGlassCapsule(tint: nil, interactive: false)
        }
      }

      // Compact Scoreboard Row
      LiquidGlassContainer(spacing: 8) {
        HStack(spacing: 8) {
          ForEach(Array(game.players.enumerated()), id: \.element.id) { idx, player in
            compactPhonePlayerChip(
              player: player,
              isCurrent: idx == game.currentPlayerIndex && !game.isGameOver
            )
          }
        }
      }

      if game.isVsComputer && game.players.indices.contains(1) {
        RackView(
          game: game,
          dragController: dragController,
          playerIndex: 1,
          tileSize: min(30, rackTileSize),
          isInverted: false
        )
        .frame(maxWidth: .infinity, alignment: .center)
        .allowsHitTesting(false)
      }

      Spacer(minLength: 0)

      // Centered 15x15 Board
      BoardView(game: game, dragController: dragController, boardDimension: boardDim)

      Spacer(minLength: 0)

      // Live Status + Compact Rack + Action Bar
      LiquidGlassContainer(spacing: 8) {
        VStack(spacing: 8) {
          stationStatusPill(
            player: activePlayer,
            isCurrent: isHumanTurn,
            evaluation: evaluation
          )
          .frame(maxWidth: .infinity)

          RackView(
            game: game,
            dragController: dragController,
            playerIndex: activeHumanIndex,
            tileSize: rackTileSize,
            isInverted: false
          )
          .frame(maxWidth: .infinity, alignment: .center)

          stationActionBar(
            playerIndex: activeHumanIndex,
            player: activePlayer,
            isCurrent: isHumanTurn,
            validScore: validScore
          )
          .frame(maxWidth: .infinity, alignment: .center)
        }
      }
    }
    .padding(.horizontal, horizontalInset)
    .padding(.vertical, 6)
    .frame(width: size.width, height: size.height)
  }

  private func compactPhonePlayerChip(player: Player, isCurrent: Bool) -> some View {
    HStack(spacing: 6) {
      Circle()
        .fill(player.accent.color.gradient)
        .frame(width: 8, height: 8)

      VStack(alignment: .leading, spacing: 1) {
        HStack(spacing: 4) {
          Text(player.name)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(.white)
            .fixedSize(horizontal: false, vertical: true)
          if isCurrent && player.isComputer && game.isComputerThinking {
            ProgressView()
              .controlSize(.mini)
              .tint(.white)
          }
        }
        if game.isTimerEnabled {
          timerLabel(seconds: player.remainingSeconds, isCurrent: isCurrent)
        }
      }

      Spacer(minLength: 2)

      Text("\(player.score)")
        .font(.system(size: 18, weight: .semibold))
        .monospacedDigit()
        .foregroundStyle(isCurrent ? Color(red: 0.99, green: 0.90, blue: 0.64) : .white.opacity(0.82))
        .fixedSize(horizontal: true, vertical: false)
    }
    .padding(.horizontal, 10)
    .padding(.vertical, 6)
    .frame(maxWidth: .infinity)
    .liquidGlassCapsule(tint: isCurrent ? player.accent.color.opacity(0.24) : nil, interactive: false)
    .opacity(isCurrent ? 1.0 : 0.72)
  }

  // MARK: - Solo vs. Computer Layout (Mathematically Centered Board + Upright Human Station)

  private func soloComputerLayout(size: CGSize, isLandscape: Bool) -> some View {
    let boardDim = isLandscape
      ? max(300, min(size.height - 248, size.width - 240))
      : max(300, min(size.width - 40, size.height - 430))

    return ZStack {
      // 1. Mathematically centered 15x15 Board
      BoardView(game: game, dragController: dragController, boardDimension: boardDim)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)

      if isLandscape {
        HStack {
          Spacer()
          verticalUtilityBar
            .padding(.trailing, 16)
        }
      }

      // 2. Top Computer Opponent Pill + Visible Computer Rack & Bottom Upright Human Station
      VStack(spacing: 0) {
        if isLandscape {
          ZStack {
            HStack(spacing: 12) {
              if game.players.indices.contains(1) {
                computerOpponentPill(player: game.players[1])
              }
              Spacer(minLength: 0)
            }
            if game.players.indices.contains(1) {
              RackView(
                game: game,
                dragController: dragController,
                playerIndex: 1,
                tileSize: 42,
                isInverted: false
              )
              .allowsHitTesting(false)
            }
          }
          .frame(maxWidth: .infinity)
        } else {
          VStack(spacing: 8) {
            HStack(spacing: 12) {
              if game.players.indices.contains(1) {
                computerOpponentPill(player: game.players[1])
              }
              Spacer(minLength: 8)
              sharedUtilityBar
            }

            if game.players.indices.contains(1) {
              RackView(
                game: game,
                dragController: dragController,
                playerIndex: 1,
                tileSize: 42,
                isInverted: false
              )
              .frame(maxWidth: .infinity, alignment: .center)
              .allowsHitTesting(false)
            }
          }
        }

        Spacer(minLength: 0)

        tabletopPlayerStation(playerIndex: 0, tileSize: isLandscape ? 46 : 52, isCompact: isLandscape)
          .accessibilityElement(children: .contain)
          .accessibilityIdentifier("human_player_station")
      }
      .padding(.horizontal, 16)
      .padding(.vertical, 10)
    }
  }

  private func computerOpponentPill(player: Player) -> some View {
    let isCurrent = game.isComputerTurn
    return LiquidGlassContainer(spacing: 8) {
      HStack(spacing: 10) {
        Image(systemName: "desktopcomputer")
          .font(.system(size: 15, weight: .semibold))
          .foregroundStyle(isCurrent ? player.accent.color : .white.opacity(0.70))

        VStack(alignment: .leading, spacing: 2) {
          HStack(spacing: 6) {
            Text(player.name)
              .font(.system(size: 14, weight: .semibold))
              .foregroundStyle(.white)
              .fixedSize(horizontal: true, vertical: false)
            if isCurrent && game.isComputerThinking {
              HStack(spacing: 4) {
                ProgressView()
                  .controlSize(.mini)
                  .tint(.white)
                Text("Thinking")
                  .font(.system(size: 10, weight: .semibold))
                  .foregroundStyle(.white.opacity(0.9))
              }
              .fixedSize(horizontal: true, vertical: false)
              .padding(.horizontal, 7)
              .padding(.vertical, 2)
              .background(player.accent.color.opacity(0.85), in: Capsule())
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
          .font(.system(size: 22, weight: .semibold))
          .monospacedDigit()
          .foregroundStyle(isCurrent ? Color(red: 0.99, green: 0.90, blue: 0.64) : .white.opacity(0.85))
          .fixedSize(horizontal: true, vertical: false)
          .padding(.leading, 4)
      }
      .padding(.horizontal, 14)
      .padding(.vertical, 8)
      .liquidGlassCapsule(tint: isCurrent ? player.accent.color.opacity(0.24) : nil, interactive: false)
    }
  }

  // MARK: - 2-Player Tabletop Face-to-Face Portrait Layout (Mathematically Centered Board + Single-Layer Liquid Glass)

  private func tabletopPortraitLayout(size: CGSize) -> some View {
    // Reserve symmetric headroom for top & bottom floating stations + utility pill so board stays dead-center
    let boardDim = max(300, min(size.width - 40, size.height - 460))

    return ZStack {
      // 1. Mathematically centered 3D Board at (50%, 50%)
      BoardView(game: game, dragController: dragController, boardDimension: boardDim)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)

      // 2. Top & Bottom Floating Liquid Glass Stations pinned symmetrically to top/bottom edges
      VStack(spacing: 0) {
        tabletopPlayerStation(playerIndex: 1, tileSize: 50, isCompact: false)
          .rotationEffect(.degrees(180))
          .accessibilityElement(children: .contain)
          .accessibilityIdentifier("player2_inverted_station")

        // Compact floating utility toolbar positioned cleanly below top station without shifting board
        sharedUtilityBar
          .padding(.top, 10)

        Spacer(minLength: 0)

        tabletopPlayerStation(playerIndex: 0, tileSize: 50, isCompact: false)
          .accessibilityElement(children: .contain)
          .accessibilityIdentifier("player1_upright_station")
      }
      .padding(.horizontal, 16)
      .padding(.vertical, 10)
    }
  }

  // MARK: - 2-Player Tabletop Face-to-Face Landscape Layout (Mathematically Centered Board)

  private func tabletopLandscapeLayout(size: CGSize) -> some View {
    let boardDim = max(300, min(size.height - 248, size.width - 220))

    return ZStack {
      // 1. Mathematically centered 3D Board at (50%, 50%)
      BoardView(game: game, dragController: dragController, boardDimension: boardDim)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)

      // 2. Floating trailing vertical Liquid Glass utility capsule
      HStack {
        Spacer()
        verticalUtilityBar
          .padding(.trailing, 16)
      }

      // 3. Top & Bottom single-row floating Liquid Glass docks
      VStack(spacing: 0) {
        tabletopPlayerStation(playerIndex: 1, tileSize: 44, isCompact: true)
          .rotationEffect(.degrees(180))
          .accessibilityElement(children: .contain)
          .accessibilityIdentifier("player2_inverted_station")

        Spacer(minLength: 0)

        tabletopPlayerStation(playerIndex: 0, tileSize: 44, isCompact: true)
          .accessibilityElement(children: .contain)
          .accessibilityIdentifier("player1_upright_station")
      }
      .padding(.horizontal, 16)
      .padding(.vertical, 10)
    }
  }

  // MARK: - Tabletop Player Station (Single-Layer Apple Liquid Glass)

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
        // Landscape: mathematically center RackView at 50% width regardless of left/right control widths
        LiquidGlassContainer(spacing: 12) {
          ZStack {
            HStack(spacing: 12) {
              playerBadge(player: player, isCurrent: isCurrent)
              Spacer(minLength: 8)
              stationActionBar(
                playerIndex: playerIndex,
                player: player,
                isCurrent: isCurrent,
                validScore: validScore
              )
            }

            RackView(
              game: game,
              dragController: dragController,
              playerIndex: playerIndex,
              tileSize: tileSize,
              isInverted: playerIndex == 1
            )
          }
          .frame(maxWidth: .infinity)
        }
        .opacity(isCurrent ? 1.0 : 0.78)
      } else {
        // Portrait: two clean floating tiers with RackView explicitly centered
        LiquidGlassContainer(spacing: 10) {
          VStack(spacing: 10) {
            HStack(spacing: 10) {
              playerBadge(player: player, isCurrent: isCurrent)

              stationStatusPill(
                player: player,
                isCurrent: isCurrent,
                evaluation: evaluation
              )

              Spacer(minLength: 6)

              stationActionBar(
                playerIndex: playerIndex,
                player: player,
                isCurrent: isCurrent,
                validScore: validScore
              )
            }

            RackView(
              game: game,
              dragController: dragController,
              playerIndex: playerIndex,
              tileSize: tileSize,
              isInverted: playerIndex == 1
            )
            .frame(maxWidth: .infinity, alignment: .center)
          }
        }
        .opacity(isCurrent ? 1.0 : 0.78)
      }
    }
  }

  private func playerBadge(player: Player, isCurrent: Bool) -> some View {
    HStack(spacing: 10) {
      Circle()
        .fill(player.accent.color.gradient)
        .frame(width: 10, height: 10)
        .shadow(color: isCurrent ? player.accent.color.opacity(0.8) : .clear, radius: 5)

      VStack(alignment: .leading, spacing: 2) {
        HStack(spacing: 6) {
          Text(player.name)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(.white)
            .fixedSize(horizontal: true, vertical: false)
          if isCurrent {
            Text("TURN")
              .font(.system(size: 9, weight: .bold))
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
            .foregroundStyle(.white.opacity(0.62))
            .fixedSize(horizontal: true, vertical: false)

          if game.isTimerEnabled {
            timerLabel(seconds: player.remainingSeconds, isCurrent: isCurrent)
          }
        }
      }

      Text("\(player.score)")
        .font(.system(size: 22, weight: .semibold))
        .monospacedDigit()
        .foregroundStyle(isCurrent ? Color(red: 0.99, green: 0.90, blue: 0.64) : .white.opacity(0.85))
        .fixedSize(horizontal: true, vertical: false)
        .padding(.leading, 4)
    }
    .padding(.horizontal, 14)
    .padding(.vertical, 8)
    .liquidGlassCapsule(tint: isCurrent ? player.accent.color.opacity(0.22) : nil, interactive: false)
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

  /// Grouped Apple-style Liquid Glass action bar (single glass toolbar capsule + primary Play capsule, zero glass-on-glass).
  private func stationActionBar(
    playerIndex: Int,
    player: Player,
    isCurrent: Bool,
    validScore: Int?
  ) -> some View {
    HStack(spacing: 8) {
      // Secondary actions grouped cleanly inside ONE unified Liquid Glass toolbar capsule
      HStack(spacing: 2) {
        toolbarIconButton(
          icon: "shuffle",
          label: "Shuffle",
          disabled: player.rack.count < 2 || game.isGameOver,
          id: "p\(playerIndex)_shuffle_button"
        ) {
          withAnimation(.spring(response: 0.28, dampingFraction: 0.78)) {
            game.shuffleRack(forPlayerIndex: playerIndex)
          }
        }

        toolbarIconButton(
          icon: "arrow.uturn.backward",
          label: "Recall",
          disabled: !isCurrent || game.pendingPlacements.isEmpty,
          id: "p\(playerIndex)_recall_button"
        ) {
          game.recallAllPendingTiles()
        }

        toolbarIconButton(
          icon: "arrow.triangle.2.circlepath",
          label: "Swap",
          disabled: !isCurrent || !game.canSwapTiles,
          id: "p\(playerIndex)_swap_button"
        ) {
          showingSwapSheet = true
        }

        toolbarIconButton(
          icon: "forward.end",
          label: "Pass",
          disabled: !isCurrent || game.isGameOver,
          id: "p\(playerIndex)_pass_button"
        ) {
          showingPassConfirm = true
        }
      }
      .padding(.horizontal, 4)
      .padding(.vertical, 2)
      .liquidGlassCapsule(tint: nil, interactive: false)

      // Primary Play Word Liquid Glass capsule
      Button {
        _ = game.commitCurrentMove()
      } label: {
        HStack(spacing: 5) {
          Image(systemName: "checkmark.seal.fill")
            .font(.system(size: 13, weight: .semibold))
          if let score = validScore {
            Text("Play +\(score)")
          } else {
            Text("Play")
          }
        }
        .font(.system(size: 14, weight: .semibold))
        .fixedSize(horizontal: true, vertical: false)
        .foregroundStyle(isCurrent && validScore != nil ? .white : .white.opacity(0.38))
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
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

  private func toolbarIconButton(
    icon: String,
    label: String,
    disabled: Bool,
    tint: Color? = nil,
    id: String,
    action: @escaping () -> Void
  ) -> some View {
    Button(action: action) {
      Image(systemName: icon)
        .font(.system(size: 15, weight: .medium))
        .foregroundStyle(
          disabled
            ? .white.opacity(0.28)
            : (tint ?? .white.opacity(0.92))
        )
        .frame(width: 38, height: 38)
        .contentShape(Circle())
    }
    .buttonStyle(.plain)
    .disabled(disabled)
    .accessibilityLabel(label)
    .accessibilityIdentifier(id)
  }

  private var utilityDivider: some View {
    Rectangle()
      .fill(Color.white.opacity(0.18))
      .frame(width: 1, height: 18)
      .padding(.horizontal, 2)
  }

  /// Single-layer floating Liquid Glass toolbar (no nested glass-on-glass).
  private var sharedUtilityBar: some View {
    LiquidGlassContainer(spacing: 10) {
      HStack(spacing: 10) {
        bagPill

        HStack(spacing: 2) {
          if game.isTimerEnabled {
            toolbarIconButton(
              icon: game.isTimerPaused ? "play.fill" : "pause.fill",
              label: game.isTimerPaused ? "Resume Timer" : "Pause Timer",
              disabled: game.isGameOver,
              tint: game.isTimerPaused ? Color(red: 1.0, green: 0.78, blue: 0.30) : nil,
              id: "pause_timer_button"
            ) {
              game.toggleTimerPause()
            }
            utilityDivider
          }

          toolbarIconButton(
            icon: dragController.is3DMode ? "cube.fill" : "square.grid.2x2",
            label: dragController.is3DMode ? "Switch to Flat 2D Board" : "Switch to 3D Board",
            disabled: false,
            tint: dragController.is3DMode ? Color(red: 0.42, green: 0.94, blue: 0.72) : nil,
            id: "toggle_3d_board_button"
          ) {
            withAnimation(.spring(response: 0.42, dampingFraction: 0.82)) {
              dragController.is3DMode.toggle()
            }
          }

          if dragController.is3DMode && dragController.hasCustom3DTransform {
            toolbarIconButton(
              icon: "arrow.counterclockwise",
              label: "Reset 3D Board View",
              disabled: false,
              tint: Color(red: 0.98, green: 0.86, blue: 0.50),
              id: "reset_3d_view_button"
            ) {
              withAnimation(.spring(response: 0.42, dampingFraction: 0.80)) {
                dragController.reset3DTransform()
              }
            }
          }

          toolbarIconButton(
            icon: "arrow.up.arrow.down",
            label: "Flip Board 180 Degrees",
            disabled: false,
            id: "flip_board_180_button"
          ) {
            withAnimation(.spring(response: 0.42, dampingFraction: 0.80)) {
              dragController.boardQuarterTurns += 2
            }
          }

          toolbarIconButton(
            icon: "rotate.right",
            label: "Rotate Board 90 Degrees",
            disabled: false,
            id: "rotate_board_90_button"
          ) {
            withAnimation(.spring(response: 0.42, dampingFraction: 0.80)) {
              dragController.boardQuarterTurns += 1
            }
          }

          utilityDivider

          toolbarIconButton(
            icon: "clock.arrow.circlepath",
            label: "Move History",
            disabled: false,
            id: "history_button"
          ) {
            showingHistory = true
          }

          toolbarIconButton(
            icon: "questionmark.circle",
            label: "Rules",
            disabled: false,
            id: "rules_button"
          ) {
            showingRules = true
          }

          toolbarIconButton(
            icon: "plus.circle.fill",
            label: "New Game",
            disabled: false,
            tint: Color(red: 0.97, green: 0.86, blue: 0.54),
            id: "new_game_button"
          ) {
            showingNewGame = true
          }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .liquidGlassCapsule(tint: nil, interactive: false)
      }
    }
  }

  private var verticalUtilityBar: some View {
    LiquidGlassContainer(spacing: 10) {
      VStack(spacing: 10) {
        bagPill

        VStack(spacing: 2) {
          if game.isTimerEnabled {
            toolbarIconButton(
              icon: game.isTimerPaused ? "play.fill" : "pause.fill",
              label: game.isTimerPaused ? "Resume Timer" : "Pause Timer",
              disabled: game.isGameOver,
              tint: game.isTimerPaused ? Color(red: 1.0, green: 0.78, blue: 0.30) : nil,
              id: "pause_timer_button"
            ) {
              game.toggleTimerPause()
            }
          }

          toolbarIconButton(
            icon: dragController.is3DMode ? "cube.fill" : "square.grid.2x2",
            label: dragController.is3DMode ? "Switch to Flat 2D Board" : "Switch to 3D Board",
            disabled: false,
            tint: dragController.is3DMode ? Color(red: 0.42, green: 0.94, blue: 0.72) : nil,
            id: "toggle_3d_board_button"
          ) {
            withAnimation(.spring(response: 0.42, dampingFraction: 0.82)) {
              dragController.is3DMode.toggle()
            }
          }

          if dragController.is3DMode && dragController.hasCustom3DTransform {
            toolbarIconButton(
              icon: "arrow.counterclockwise",
              label: "Reset 3D Board View",
              disabled: false,
              tint: Color(red: 0.98, green: 0.86, blue: 0.50),
              id: "reset_3d_view_button"
            ) {
              withAnimation(.spring(response: 0.42, dampingFraction: 0.80)) {
                dragController.reset3DTransform()
              }
            }
          }

          toolbarIconButton(
            icon: "arrow.up.arrow.down",
            label: "Flip Board 180 Degrees",
            disabled: false,
            id: "flip_board_180_button"
          ) {
            withAnimation(.spring(response: 0.42, dampingFraction: 0.80)) {
              dragController.boardQuarterTurns += 2
            }
          }

          toolbarIconButton(
            icon: "rotate.right",
            label: "Rotate Board 90 Degrees",
            disabled: false,
            id: "rotate_board_90_button"
          ) {
            withAnimation(.spring(response: 0.42, dampingFraction: 0.80)) {
              dragController.boardQuarterTurns += 1
            }
          }

          toolbarIconButton(
            icon: "clock.arrow.circlepath",
            label: "Move History",
            disabled: false,
            id: "history_button"
          ) {
            showingHistory = true
          }

          toolbarIconButton(
            icon: "questionmark.circle",
            label: "Rules",
            disabled: false,
            id: "rules_button"
          ) {
            showingRules = true
          }

          toolbarIconButton(
            icon: "plus.circle.fill",
            label: "New Game",
            disabled: false,
            tint: Color(red: 0.97, green: 0.86, blue: 0.54),
            id: "new_game_button"
          ) {
            showingNewGame = true
          }
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 6)
        .liquidGlassCapsule(tint: nil, interactive: false)
      }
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
        bagPill
        Spacer()
        if game.isTimerEnabled {
          pauseTimerButton
        }
        rulesButton
        newGameButton
      }

      HStack(spacing: 8) {
        Text("Turn \(game.turnNumber)")
          .font(.system(size: 13, weight: .semibold))
          .fixedSize(horizontal: true, vertical: false)
          .foregroundStyle(.white.opacity(0.75))
          .padding(.horizontal, 10)
          .padding(.vertical, 6)
          .liquidGlassCapsule(interactive: false)
        Spacer()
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

  private var reset3DButton: some View {
    Button {
      withAnimation(.spring(response: 0.42, dampingFraction: 0.80)) {
        dragController.reset3DTransform()
      }
    } label: {
      Image(systemName: "arrow.counterclockwise")
        .font(.system(size: 13, weight: .semibold))
        .foregroundStyle(Color(red: 0.98, green: 0.86, blue: 0.50))
        .frame(width: 32, height: 32)
        .liquidGlassCircle()
    }
    .buttonStyle(.plain)
    .accessibilityLabel("Reset 3D Board View")
    .accessibilityIdentifier("reset_3d_view_button")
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
