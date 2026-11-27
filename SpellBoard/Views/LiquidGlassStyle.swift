import SwiftUI

// MARK: - Liquid Glass Design System (iOS 26+ native with graceful frosted fallback)

public struct LiquidGlassContainer<Content: View>: View {
  private let spacing: CGFloat
  private let content: () -> Content

  public init(spacing: CGFloat = 12, @ViewBuilder content: @escaping () -> Content) {
    self.spacing = spacing
    self.content = content
  }

  public var body: some View {
    if #available(iOS 26.0, *) {
      GlassEffectContainer(spacing: spacing) {
        content()
      }
    } else {
      content()
    }
  }
}

public extension View {
  @ViewBuilder
  func liquidGlassCard(
    cornerRadius: CGFloat = 22,
    tint: Color? = nil,
    interactive: Bool = false
  ) -> some View {
    let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
    if #available(iOS 26.0, *) {
      if let tint {
        if interactive {
          self.glassEffect(.regular.tint(tint).interactive(), in: shape)
        } else {
          self.glassEffect(.regular.tint(tint), in: shape)
        }
      } else {
        if interactive {
          self.glassEffect(.regular.interactive(), in: shape)
        } else {
          self.glassEffect(.regular, in: shape)
        }
      }
    } else {
      self
        .background(
          shape
            .fill(.ultraThinMaterial)
            .overlay(shape.fill((tint ?? .white).opacity(tint != nil ? 0.16 : 0.06)))
            .overlay(
              shape.strokeBorder(
                LinearGradient(
                  colors: [.white.opacity(0.38), .white.opacity(0.08)],
                  startPoint: .topLeading,
                  endPoint: .bottomTrailing
                ),
                lineWidth: 1
              )
            )
        )
        .shadow(color: .black.opacity(0.28), radius: 14, y: 6)
    }
  }

  @ViewBuilder
  func liquidGlassCapsule(
    tint: Color? = nil,
    interactive: Bool = true
  ) -> some View {
    if #available(iOS 26.0, *) {
      if let tint {
        if interactive {
          self.glassEffect(.regular.tint(tint).interactive(), in: .capsule)
        } else {
          self.glassEffect(.regular.tint(tint), in: .capsule)
        }
      } else {
        if interactive {
          self.glassEffect(.regular.interactive(), in: .capsule)
        } else {
          self.glassEffect(.regular, in: .capsule)
        }
      }
    } else {
      self
        .background(
          Capsule()
            .fill(.ultraThinMaterial)
            .overlay(Capsule().fill((tint ?? .white).opacity(tint != nil ? 0.24 : 0.08)))
            .overlay(Capsule().strokeBorder(.white.opacity(0.28), lineWidth: 1))
        )
    }
  }

  @ViewBuilder
  func liquidGlassCircle(
    tint: Color? = nil,
    interactive: Bool = true
  ) -> some View {
    if #available(iOS 26.0, *) {
      if let tint {
        if interactive {
          self.glassEffect(.regular.tint(tint).interactive(), in: .circle)
        } else {
          self.glassEffect(.regular.tint(tint), in: .circle)
        }
      } else {
        if interactive {
          self.glassEffect(.regular.interactive(), in: .circle)
        } else {
          self.glassEffect(.regular, in: .circle)
        }
      }
    } else {
      self
        .background(
          Circle()
            .fill(.ultraThinMaterial)
            .overlay(Circle().fill((tint ?? .white).opacity(tint != nil ? 0.22 : 0.08)))
            .overlay(Circle().strokeBorder(.white.opacity(0.28), lineWidth: 1))
        )
    }
  }
}

/// Luminous ambient aurora backdrop that gives Liquid Glass surfaces rich color refraction.
public struct LiquidGlassBackdrop: View {
  public init() {}

  public var body: some View {
    ZStack {
      LinearGradient(
        colors: [
          Color(red: 0.06, green: 0.11, blue: 0.16),
          Color(red: 0.05, green: 0.14, blue: 0.14),
          Color(red: 0.08, green: 0.10, blue: 0.16),
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
      )

      // Ambient specular orbs for Liquid Glass depth
      RadialGradient(
        colors: [Color(red: 0.14, green: 0.52, blue: 0.58).opacity(0.38), .clear],
        center: .topLeading,
        startRadius: 20,
        endRadius: 520
      )

      RadialGradient(
        colors: [Color(red: 0.22, green: 0.45, blue: 0.78).opacity(0.30), .clear],
        center: .topTrailing,
        startRadius: 20,
        endRadius: 480
      )

      RadialGradient(
        colors: [Color(red: 0.15, green: 0.56, blue: 0.42).opacity(0.34), .clear],
        center: .bottomLeading,
        startRadius: 20,
        endRadius: 520
      )

      RadialGradient(
        colors: [Color(red: 0.76, green: 0.54, blue: 0.24).opacity(0.20), .clear],
        center: .bottomTrailing,
        startRadius: 20,
        endRadius: 460
      )
    }
    .ignoresSafeArea()
  }
}
