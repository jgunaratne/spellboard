import SwiftUI

public struct TileView: View {
  public let tile: Tile
  public let size: CGFloat
  public var isSelected: Bool = false
  public var isPending: Bool = false
  public var isLastTurn: Bool = false
  public var isFaceDown: Bool = false

  public init(
    tile: Tile,
    size: CGFloat,
    isSelected: Bool = false,
    isPending: Bool = false,
    isLastTurn: Bool = false,
    isFaceDown: Bool = false
  ) {
    self.tile = tile
    self.size = size
    self.isSelected = isSelected
    self.isPending = isPending
    self.isLastTurn = isLastTurn
    self.isFaceDown = isFaceDown
  }

  private var cornerRadius: CGFloat {
    max(4, size * 0.14)
  }

  public var body: some View {
    ZStack {
      // Base bevel / wood thickness
      RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        .fill(
          isFaceDown
            ? Color(red: 0.42, green: 0.30, blue: 0.18)
            : Color(red: 0.74, green: 0.61, blue: 0.36)
        )
        .offset(y: max(1.5, size * 0.055))

      // Tile face
      RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        .fill(
          LinearGradient(
            colors: isFaceDown
              ? [Color(red: 0.56, green: 0.41, blue: 0.25), Color(red: 0.45, green: 0.32, blue: 0.19)]
              : [Color(red: 0.99, green: 0.96, blue: 0.87), Color(red: 0.93, green: 0.86, blue: 0.67)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
          )
        )
        .overlay(
          RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .strokeBorder(borderColor, lineWidth: borderWidth)
        )

      if !isFaceDown {
        if tile.isBlank && tile.assignedLetter == nil {
          // Unassigned blank tile on rack
          VStack(spacing: 0) {
            Image(systemName: "sparkle")
              .font(.system(size: max(10, size * 0.36), weight: .semibold))
              .foregroundStyle(Color(red: 0.45, green: 0.36, blue: 0.22).opacity(0.65))
          }
        } else {
          // Letter
          Text(tile.displayLetter)
            .font(.system(size: max(11, size * 0.52), weight: .bold, design: .rounded))
            .foregroundStyle(
              tile.isBlank
                ? Color(red: 0.16, green: 0.36, blue: 0.68)
                : Color(red: 0.15, green: 0.12, blue: 0.08)
            )
            .offset(x: -size * 0.04, y: -size * 0.03)

          // Point value subscript
          VStack {
            Spacer(minLength: 0)
            HStack {
              Spacer(minLength: 0)
              Text("\(tile.points)")
                .font(.system(size: max(7, size * 0.24), weight: .heavy, design: .rounded))
                .foregroundStyle(
                  tile.isBlank
                    ? Color(red: 0.16, green: 0.36, blue: 0.68).opacity(0.85)
                    : Color(red: 0.24, green: 0.19, blue: 0.12).opacity(0.85)
                )
                .padding(.trailing, max(2, size * 0.08))
                .padding(.bottom, max(1, size * 0.05))
            }
          }
        }
      } else {
        RoundedRectangle(cornerRadius: max(2, cornerRadius - 2), style: .continuous)
          .strokeBorder(Color.white.opacity(0.16), lineWidth: 1)
          .padding(max(3, size * 0.1))
      }
    }
    .frame(width: size, height: size)
    .shadow(
      color: isSelected ? Color(red: 0.98, green: 0.80, blue: 0.25).opacity(0.65) : .black.opacity(0.28),
      radius: isSelected ? 8 : 2,
      y: isSelected ? 4 : 1.5
    )
    .offset(y: isSelected ? -8 : 0)
    .animation(.spring(response: 0.24, dampingFraction: 0.72), value: isSelected)
  }

  private var borderColor: Color {
    if isSelected {
      return Color(red: 0.98, green: 0.78, blue: 0.20)
    }
    if isPending {
      return Color(red: 0.16, green: 0.72, blue: 0.48)
    }
    if isLastTurn {
      return Color(red: 0.88, green: 0.58, blue: 0.18).opacity(0.85)
    }
    return Color.white.opacity(0.45)
  }

  private var borderWidth: CGFloat {
    if isSelected { return 2.5 }
    if isPending { return 2.0 }
    if isLastTurn { return 1.5 }
    return 0.75
  }
}
