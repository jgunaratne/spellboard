import SwiftUI

// MARK: - Pass & Play Privacy Curtain

public struct PassCurtainOverlay: View {
  public let nextPlayer: Player
  public let lastMove: MoveRecord?
  public let onReveal: () -> Void

  public init(nextPlayer: Player, lastMove: MoveRecord?, onReveal: @escaping () -> Void) {
    self.nextPlayer = nextPlayer
    self.lastMove = lastMove
    self.onReveal = onReveal
  }

  public var body: some View {
    ZStack {
      Color.black.opacity(0.72)
        .ignoresSafeArea()
        .background(.ultraThinMaterial)

      VStack(spacing: 24) {
        Circle()
          .fill(nextPlayer.accent.color.gradient)
          .frame(width: 72, height: 72)
          .overlay(
            Text(String(nextPlayer.name.prefix(1)).uppercased())
              .font(.system(size: 32, weight: .bold))
              .foregroundStyle(.white)
          )
          .shadow(color: nextPlayer.accent.color.opacity(0.5), radius: 14, y: 4)

        VStack(spacing: 8) {
          Text("PASS THE iPAD TO")
            .font(.system(size: 13, weight: .heavy))
            .tracking(2.0)
            .foregroundStyle(Color(red: 0.85, green: 0.78, blue: 0.65).opacity(0.8))

          Text(nextPlayer.name)
            .font(.system(size: 36, weight: .bold))
            .foregroundStyle(.white)
        }

        if let last = lastMove {
          Text(describe(last))
            .font(.system(size: 15, weight: .medium))
            .foregroundStyle(.white.opacity(0.82))
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .background(Color.white.opacity(0.09), in: Capsule())
        }

        Button(action: onReveal) {
          HStack(spacing: 10) {
            Image(systemName: "eye.fill")
            Text("I'm \(nextPlayer.name) — Show My Tiles")
          }
          .font(.system(size: 18, weight: .bold))
          .foregroundStyle(.white)
          .padding(.horizontal, 28)
          .padding(.vertical, 16)
          .background(nextPlayer.accent.color.gradient, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
          .shadow(color: nextPlayer.accent.color.opacity(0.45), radius: 12, y: 6)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("reveal_tiles_button")
      }
      .padding(40)
      .frame(maxWidth: 460)
      .background(
        RoundedRectangle(cornerRadius: 28, style: .continuous)
          .fill(Color(red: 0.11, green: 0.15, blue: 0.13))
          .overlay(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
              .strokeBorder(Color.white.opacity(0.14), lineWidth: 1.2)
          )
      )
      .shadow(color: .black.opacity(0.55), radius: 30, y: 16)
    }
  }

  private func describe(_ record: MoveRecord) -> String {
    switch record.action {
    case let .played(words, score, isBingo):
      let joined = words.joined(separator: ", ")
      return "\(record.playerName) played \(joined) for +\(score) pts\(isBingo ? " (BINGO!)" : "")"
    case let .swapped(count):
      return "\(record.playerName) swapped \(count) tile\(count == 1 ? "" : "s")"
    case .passed:
      return "\(record.playerName) passed their turn"
    }
  }
}

// MARK: - Blank Tile Letter Picker

public struct BlankTilePickerSheet: View {
  public let onPick: (Character) -> Void
  public let onCancel: () -> Void

  private let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ")
  private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 7)

  public var body: some View {
    NavigationStack {
      VStack(spacing: 20) {
        Text("Choose a letter for your blank tile (0 pts)")
          .font(.subheadline)
          .foregroundStyle(.secondary)

        LazyVGrid(columns: columns, spacing: 10) {
          ForEach(alphabet, id: \.self) { ch in
            Button {
              onPick(ch)
            } label: {
              TileView(
                tile: Tile(letter: nil, points: 0, assignedLetter: ch),
                size: 52
              )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Assign blank as \(String(ch))")
          }
        }
        .padding(.horizontal)

        Spacer()
      }
      .padding(.top, 16)
      .navigationTitle("Blank Tile Letter")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Return Tile", action: onCancel)
        }
      }
    }
    .presentationDetents([.medium])
  }
}

// MARK: - Swap Tiles Sheet

public struct SwapTilesSheet: View {
  public let rack: [Tile]
  public let bagCount: Int
  public let onSwap: (Set<UUID>) -> Void
  @Environment(\.dismiss) private var dismiss

  @State private var selectedIDs: Set<UUID> = []

  public var body: some View {
    NavigationStack {
      VStack(spacing: 24) {
        Text("Tap tiles to exchange them with the bag (\(bagCount) tiles left). Swapping uses your turn.")
          .font(.subheadline)
          .foregroundStyle(.secondary)
          .multilineTextAlignment(.center)
          .padding(.horizontal)

        HStack(spacing: 12) {
          ForEach(rack) { tile in
            let isSelected = selectedIDs.contains(tile.id)
            TileView(tile: tile, size: 58, isSelected: isSelected)
              .onTapGesture {
                if isSelected {
                  selectedIDs.remove(tile.id)
                } else {
                  selectedIDs.insert(tile.id)
                }
              }
          }
        }
        .padding(.vertical, 12)

        Button {
          onSwap(selectedIDs)
          dismiss()
        } label: {
          Text(
            selectedIDs.isEmpty
              ? "Select Tiles to Swap"
              : "Swap \(selectedIDs.count) Tile\(selectedIDs.count == 1 ? "" : "s")"
          )
          .font(.headline)
          .frame(maxWidth: 280)
          .padding(.vertical, 14)
        }
        .buttonStyle(.borderedProminent)
        .tint(Color(red: 0.18, green: 0.62, blue: 0.44))
        .disabled(selectedIDs.isEmpty)

        Spacer()
      }
      .padding(.top, 20)
      .navigationTitle("Swap Tiles")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Cancel") { dismiss() }
        }
      }
    }
    .presentationDetents([.medium])
  }
}

// MARK: - New Game Setup Sheet

public struct NewGameSheet: View {
  public let currentStrict: Bool
  public let currentCurtain: Bool
  public let currentTabletop: Bool
  public let currentTimeLimitMinutes: Int
  public let currentVsComputer: Bool
  public let currentDifficulty: AIDifficulty
  public let onStart: ([String], Bool, Bool, Bool, Int, Bool, AIDifficulty) -> Void
  @Environment(\.dismiss) private var dismiss

  @State private var vsComputer: Bool = false
  @State private var aiDifficulty: AIDifficulty = .medium
  @State private var humanName: String = "You"
  @State private var playerCount: Int = 2
  @State private var names: [String] = ["Player 1", "Player 2", "Player 3", "Player 4"]
  @State private var strictDictionary: Bool = true
  @State private var usePassCurtain: Bool = false
  @State private var tabletopFaceToFace: Bool = true
  @State private var timeLimitMinutes: Int = 0

  public init(
    currentStrict: Bool,
    currentCurtain: Bool,
    currentTabletop: Bool = true,
    currentTimeLimitMinutes: Int = 0,
    currentVsComputer: Bool = false,
    currentDifficulty: AIDifficulty = .medium,
    onStart: @escaping ([String], Bool, Bool, Bool, Int, Bool, AIDifficulty) -> Void
  ) {
    self.currentStrict = currentStrict
    self.currentCurtain = currentCurtain
    self.currentTabletop = currentTabletop
    self.currentTimeLimitMinutes = currentTimeLimitMinutes
    self.currentVsComputer = currentVsComputer
    self.currentDifficulty = currentDifficulty
    self.onStart = onStart
    _strictDictionary = State(initialValue: currentStrict)
    _usePassCurtain = State(initialValue: currentCurtain)
    _tabletopFaceToFace = State(initialValue: currentTabletop)
    _timeLimitMinutes = State(initialValue: currentTimeLimitMinutes)
    _vsComputer = State(initialValue: currentVsComputer)
    _aiDifficulty = State(initialValue: currentDifficulty)
  }

  public var body: some View {
    NavigationStack {
      Form {
        Section("Game Mode") {
          Picker("Mode", selection: $vsComputer) {
            Text("Pass & Play").tag(false)
            Text("vs. Computer").tag(true)
          }
          .pickerStyle(.segmented)
        }

        if vsComputer {
          Section("Solo vs. Computer") {
            HStack(spacing: 12) {
              Circle()
                .fill(PlayerAccent.emerald.color)
                .frame(width: 14, height: 14)
              TextField("Your Name", text: $humanName)
                .textInputAutocapitalization(.words)
            }

            Picker("Computer Difficulty", selection: $aiDifficulty) {
              ForEach(AIDifficulty.allCases) { level in
                Text(level.rawValue).tag(level)
              }
            }
            .pickerStyle(.segmented)
          }
        } else {
          Section("Players") {
            Picker("Number of Players", selection: $playerCount) {
              Text("2 Players").tag(2)
              Text("3 Players").tag(3)
              Text("4 Players").tag(4)
            }
            .pickerStyle(.segmented)

            ForEach(0..<playerCount, id: \.self) { index in
              HStack(spacing: 12) {
                Circle()
                  .fill((PlayerAccent(rawValue: index) ?? .emerald).color)
                  .frame(width: 14, height: 14)
                TextField("Player \(index + 1)", text: $names[index])
                  .textInputAutocapitalization(.words)
              }
            }
          }
        }

        Section("Player Timer") {
          Picker("Time Per Player", selection: $timeLimitMinutes) {
            Text("Off").tag(0)
            Text("10 min").tag(10)
            Text("15 min").tag(15)
            Text("25 min").tag(25)
          }
          .pickerStyle(.segmented)
        }

        Section("Rules") {
          if !vsComputer && playerCount == 2 {
            Toggle("Tabletop Face-to-Face (Inverted Top Rack)", isOn: $tabletopFaceToFace)
          }
          Toggle("Strict English Dictionary", isOn: $strictDictionary)
          if !vsComputer && (playerCount > 2 || !tabletopFaceToFace) {
            Toggle("Privacy Screen Between Turns", isOn: $usePassCurtain)
          }
        }

        Section {
          Button {
            onStart(
              vsComputer ? [humanName] : Array(names.prefix(playerCount)),
              strictDictionary,
              usePassCurtain,
              (!vsComputer && playerCount == 2) ? tabletopFaceToFace : false,
              timeLimitMinutes,
              vsComputer,
              aiDifficulty
            )
            dismiss()
          } label: {
            Text("Start New Game")
              .font(.headline)
              .frame(maxWidth: .infinity)
              .padding(.vertical, 6)
          }
          .buttonStyle(.borderedProminent)
          .tint(Color(red: 0.18, green: 0.62, blue: 0.44))
          .listRowBackground(Color.clear)
        }
      }
      .navigationTitle("New Game")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Cancel") { dismiss() }
        }
      }
    }
  }
}

// MARK: - Game Over Summary Sheet

public struct GameOverSheet: View {
  public let summary: GameEndSummary
  public let onNewGame: () -> Void
  @Environment(\.dismiss) private var dismiss

  public var body: some View {
    NavigationStack {
      VStack(spacing: 22) {
        if let winner = summary.standings.first {
          VStack(spacing: 8) {
            Image(systemName: "trophy.fill")
              .font(.system(size: 48))
              .foregroundStyle(Color(red: 0.94, green: 0.72, blue: 0.20))

            Text(
              winner.name.caseInsensitiveCompare("You") == .orderedSame
                ? "You Win!"
                : "\(winner.name) Wins!"
            )
              .font(.system(size: 32, weight: .bold))

            Text(summary.reason)
              .font(.subheadline)
              .foregroundStyle(.secondary)
          }
        }

        VStack(spacing: 10) {
          ForEach(Array(summary.standings.enumerated()), id: \.element.id) { idx, item in
            HStack {
              Text("#\(idx + 1)")
                .font(.headline)
                .foregroundStyle(.secondary)
                .frame(width: 30, alignment: .leading)

              Circle()
                .fill(item.accent.color)
                .frame(width: 12, height: 12)

              VStack(alignment: .leading, spacing: 2) {
                Text(item.name)
                  .font(.headline)
                Text(
                  "Base \(item.scoreBeforeEnd)"
                    + (item.rackDeduction > 0 ? " − \(item.rackDeduction) rack" : "")
                    + (item.wentOutBonus > 0 ? " + \(item.wentOutBonus) bonus" : "")
                )
                .font(.caption)
                .foregroundStyle(.secondary)
              }

              Spacer()

              Text("\(item.finalScore)")
                .font(.system(size: 24, weight: .bold))
            }
            .padding(12)
            .background(Color.secondary.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
          }
        }
        .padding(.horizontal)

        if let best = summary.bestWord {
          HStack {
            Image(systemName: "sparkles")
              .foregroundStyle(.orange)
            Text("Best Word: **\(best.word)** by \(best.player) (+\(best.score) pts)")
              .font(.subheadline)
          }
          .padding(.horizontal, 16)
          .padding(.vertical, 10)
          .background(Color.orange.opacity(0.12), in: Capsule())
        }

        Button {
          dismiss()
          onNewGame()
        } label: {
          Text("Play Again")
            .font(.headline)
            .frame(maxWidth: 240)
            .padding(.vertical, 12)
        }
        .buttonStyle(.borderedProminent)
        .tint(Color(red: 0.18, green: 0.62, blue: 0.44))

        Spacer()
      }
      .padding(.top, 24)
      .navigationTitle("Game Over")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .confirmationAction) {
          Button("Done") { dismiss() }
        }
      }
    }
  }
}

// MARK: - Quick Rules Sheet

public struct RulesSheet: View {
  @Environment(\.dismiss) private var dismiss

  public var body: some View {
    NavigationStack {
      List {
        Section("How to Play on iPad") {
          Label("Tap a tile on your rack, then tap any empty square — or drag and drop tiles directly onto the board.", systemImage: "hand.tap")
          Label("Tap a newly placed tile on the board to return it to your rack.", systemImage: "arrow.uturn.backward")
          Label("First word must cover the center star (★) and be at least 2 letters.", systemImage: "star.fill")
          Label("Use all 7 tiles in a single turn for a +50 point BINGO bonus!", systemImage: "sparkles")
        }

        Section("Board Multipliers") {
          multiplierRow(label: "DL", title: "Double Letter Score", color: BonusType.doubleLetter.backgroundColor)
          multiplierRow(label: "TL", title: "Triple Letter Score", color: BonusType.tripleLetter.backgroundColor)
          multiplierRow(label: "DW", title: "Double Word Score (including ★)", color: BonusType.doubleWord.backgroundColor)
          multiplierRow(label: "TW", title: "Triple Word Score", color: BonusType.tripleWord.backgroundColor)
        }

        Section("Dictionary") {
          Text("Bundled with \(WordDictionary.shared.wordCount.formatted()) English words using everyday 2-letter words (no abbreviations). You can switch to House Rules in New Game settings.")
            .font(.subheadline)
            .foregroundStyle(.secondary)
        }
      }
      .navigationTitle("Rules")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .confirmationAction) {
          Button("Done") { dismiss() }
        }
      }
    }
  }

  private func multiplierRow(label: String, title: String, color: Color) -> some View {
    HStack(spacing: 12) {
      Text(label)
        .font(.system(size: 12, weight: .heavy))
        .foregroundStyle(.white)
        .frame(width: 34, height: 28)
        .background(color, in: RoundedRectangle(cornerRadius: 6))
      Text(title)
    }
  }
}
