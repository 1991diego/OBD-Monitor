import SwiftUI

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

struct AppBackground: View {
    @Environment(\.colorScheme) private var scheme
    @EnvironmentObject private var ctrl: Ctrl
    var body: some View {
        let dark = scheme == .dark
        ZStack {
            if dark {
                // Oscuro = negro puro. Tenue = azul oscuro suave.
                (ctrl.darkStyle == 1 ? Color(hex: 0x151C27) : Color.black)
            } else {
                LinearGradient(colors: [Color(hex: 0xE6EEFB), Color(hex: 0xF2F2F7)],
                               startPoint: .top, endPoint: .bottom)
                GeometryReader { g in
                    Circle().fill(Color.blue.opacity(0.16))
                        .frame(width: 280, height: 280).blur(radius: 70)
                        .position(x: g.size.width * 0.8, y: g.size.height * 0.18)
                    Circle().fill(Color.purple.opacity(0.10))
                        .frame(width: 260, height: 260).blur(radius: 70)
                        .position(x: g.size.width * 0.1, y: g.size.height * 0.62)
                }
            }
        }
        .ignoresSafeArea()
    }
}

/// Fondo de las filas de las listas en modo oscuro (segun Tenue / Oscuro).
struct RowBG: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    @EnvironmentObject private var ctrl: Ctrl
    func body(content: Content) -> some View {
        content.listRowBackground(scheme == .dark ? ctrl.rowColor : nil)
    }
}

extension View {
    func rowBG() -> some View { modifier(RowBG()) }
}

extension View {
    /// Fondo de cristal. En iOS 26+ usa Liquid Glass real; antes, material con tinte.
    /// `amount` (0 muy claro .. 1 tintado) viene del ajuste de transparencia.
    @ViewBuilder
    func glassBackground(_ amount: Double, radius: CGFloat = 26) -> some View {
        #if USE_LIQUID_GLASS && compiler(>=6.2)
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular.tint(Color(uiColor: .systemBackground).opacity(amount * 0.6)),
                             in: RoundedRectangle(cornerRadius: radius, style: .continuous))
        } else {
            self.materialBackground(amount, radius: radius)
        }
        #else
        self.materialBackground(amount, radius: radius)
        #endif
    }

    func materialBackground(_ amount: Double, radius: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return self
            .background {
                ZStack {
                    shape.fill(.ultraThinMaterial)
                    shape.fill(Color(uiColor: .systemBackground).opacity(amount * 0.55))
                }
            }
            .overlay(shape.strokeBorder(Color.white.opacity(0.28), lineWidth: 0.5))
            .shadow(color: .black.opacity(0.06), radius: 12, y: 4)
    }
}

struct GlassCard<Content: View>: View {
    @EnvironmentObject private var ctrl: Ctrl
    private let content: Content
    init(@ViewBuilder _ content: () -> Content) { self.content = content() }
    var body: some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassBackground(ctrl.glass)
    }
}

/// Titulo de pestaña en cabecera propia (misma posicion que "Datos").
struct PageTitle: View {
    let text: String
    init(_ t: String) { text = t }
    var body: some View {
        HStack {
            Text(text).font(.largeTitle.bold())
            Spacer()
        }
        .padding(.top, 2)
    }
}

struct Page<Content: View>: View {
    private let content: Content
    init(@ViewBuilder _ content: () -> Content) { self.content = content() }
    var body: some View {
        ScrollView {
            LazyVStack(spacing: 12) { content }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 24)
        }
        .background(AppBackground())
    }
}

struct SectionLabel: View {
    let text: String
    init(_ t: String) { text = t }
    var body: some View {
        Text(text).font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 8)
    }
}
