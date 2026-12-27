import SwiftUI

struct ParkingSpotControls: View {
    @EnvironmentObject var env: AppEnvironment
    @State private var showingUnavailable = false

    var body: some View {
        Menu {
            Button {
                showingUnavailable = !env.saveParkingSpot()
            } label: {
                Label(env.translated("احفظ موقعي الآن", "Save current spot"), systemImage: "mappin")
            }
            if let spot = env.parkingSpot {
                Button {
                    env.linkServer.send(.destination(spot))
                } label: {
                    Label(env.translated("أرسل الركنة للآيفون", "Send parking to iPhone"), systemImage: "iphone")
                }
                .disabled(env.linkServer.connectedPeerName == nil)
                Button(role: .destructive) {
                    env.clearParkingSpot()
                } label: {
                    Label(env.translated("حذف الركنة", "Remove saved spot"), systemImage: "trash")
                }
            }
        } label: {
            Label(env.parkingSpot == nil ? env.translated("احفظ الركنة", "Save parking")
                  : env.translated("الركنة محفوظة", "Parking saved"), systemImage: "parkingsign.circle")
        }
        .buttonStyle(CockpitButtonStyle(palette: env.palette))
        .alert(env.translated("الموقع غير جاهز", "Location unavailable"), isPresented: $showingUnavailable) {
            Button(env.translated("حسناً", "OK"), role: .cancel) {}
        } message: {
            Text(env.translated("قف بأمان وانتظر تحديث موقع دقيق من الآيفون، ثم احفظ الركنة.",
                                "Park safely and wait for a recent, accurate iPhone location before saving."))
        }
    }
}
