import SwiftUI

struct LogoView: View {
    var size: CGFloat = 34

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(hex: "FFF7C9"), Color(hex: "FBE791")],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: size, height: size)

            RoundedRectangle(cornerRadius: size * 0.14, style: .continuous)
                .fill(Color(hex: "2D2A25"))
                .frame(width: size * 0.72, height: size * 0.54)

            VStack(spacing: size * 0.085) {
                Capsule()
                    .fill(Color(hex: "FCEB9E"))
                    .frame(width: size * 0.17, height: size * 0.045)

                HStack(spacing: size * 0.05) {
                    Circle()
                        .fill(Color(hex: "FFFDF6"))
                        .frame(width: size * 0.13, height: size * 0.13)

                    Capsule()
                        .fill(Color(hex: "FCEB9E"))
                        .frame(width: size * 0.042, height: size * 0.16)
                        .rotationEffect(.degrees(18))

                    Capsule()
                        .fill(Color(hex: "FFFDF6"))
                        .frame(width: size * 0.22, height: size * 0.072)
                }
            }
        }
        .frame(width: size, height: size)
    }
}

#Preview {
    LogoView(size: 64)
        .padding()
}
