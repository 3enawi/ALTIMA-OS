import SwiftUI

public struct BootSplashView: View {
    let accent: Color

    public var body: some View {
        ZStack {
            Color(red: 11 / 255, green: 13 / 255, blue: 16 / 255).ignoresSafeArea()
            VStack(spacing: 18) {
                ZStack {
                    Circle()
                        .strokeBorder(Color(white: 0.35), lineWidth: 2)
                        .frame(width: 96, height: 96)
                    Image(systemName: "a.square.fill")
                        .font(.system(size: 46, weight: .bold))
                        .foregroundStyle(accent)
                }
                Text("ALTIMA OS")
                    .font(.system(size: 32, weight: .black, design: .rounded))
                    .tracking(6)
                    .foregroundStyle(.white)
                Text("AUTOMOTIVE INFOTAINMENT & CINEMA")
                    .font(.system(size: 11, weight: .semibold))
                    .tracking(3)
                    .foregroundStyle(Color(white: 0.55))
            }
        }
    }
}
