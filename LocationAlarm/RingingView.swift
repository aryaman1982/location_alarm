import SwiftUI

struct RingingView: View {
    let alarm: LocationAlarm
    @EnvironmentObject var location: LocationService
    @State private var pulse = false

    var body: some View {
        ZStack {
            Color.red.ignoresSafeArea()
            VStack(spacing: 20) {
                Spacer()
                Image(systemName: "alarm.waves.left.and.right.fill")
                    .font(.system(size: 88))
                    .scaleEffect(pulse ? 1.08 : 1)
                    .accessibilityHidden(true)
                Text(alarm.name)
                    .font(.largeTitle.bold()).multilineTextAlignment(.center)
                Text(alarm.name == "Test alarm" ? "This is a test" :
                        (alarm.triggerOnArrival ? "You've arrived" : "You've left"))
                    .font(.title2)
                Spacer()
                Button {
                    location.stopRinging()
                } label: {
                    Text("Stop alarm").font(.title.bold())
                        .frame(maxWidth: .infinity, minHeight: 64)
                        .background(.white).foregroundStyle(.red)
                        .clipShape(RoundedRectangle(cornerRadius: 18))
                }
                .accessibilityHint("Silences the alarm")
            }
            .foregroundStyle(.white)
            .padding(32)
            .frame(maxWidth: 560)
        }
        .onAppear { withAnimation(.easeInOut(duration: 0.6).repeatForever()) { pulse = true } }
    }
}
