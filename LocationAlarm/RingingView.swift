import SwiftUI

struct RingingView: View {
    let alarm: LocationAlarm
    @EnvironmentObject var location: LocationService

    var body: some View {
        ZStack {
            Color.red.ignoresSafeArea()
            VStack(spacing: 24) {
                Image(systemName: "alarm.waves.left.and.right.fill").font(.system(size: 80))
                Text(alarm.name).font(.largeTitle.bold()).multilineTextAlignment(.center)
                Text(alarm.triggerOnArrival ? "You've arrived" : "You've left")
                    .font(.title3)
                Button {
                    location.stopRinging()
                } label: {
                    Text("Stop").font(.title.bold())
                        .frame(maxWidth: .infinity).padding()
                        .background(.white).foregroundStyle(.red)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                }.padding(.top, 40)
            }
            .foregroundStyle(.white).padding(32)
        }
    }
}
