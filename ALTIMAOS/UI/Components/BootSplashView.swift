import SwiftUI

public struct BootSplashView: View {
    let accent: Color

    public var body: some View {
        ZStack {
            Color(red: 11 / 255, green: 14 / 255, blue: 18 / 255).ignoresSafeArea()
            VStack(spacing: 24) {
                Image("Altima2013")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 360, height: 200)
                    .accessibilityHidden(true)
                Capsule().fill(accent).frame(width: 32, height: 3)
                Text("ALTIMA")
                    .font(.system(size: 43, weight: .semibold)).tracking(8)
                    .foregroundStyle(.white)
                    .accessibilityLabel("ALTIMA OS")
            }
        }
    }
}
