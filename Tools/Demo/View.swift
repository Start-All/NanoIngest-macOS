import SwiftUI

struct SampleContent: View {
    let scene: String
    let sampleLabel: String
    var body: some View {
        switch scene {
        case "access": AccessView()
        default: ImportWindow(sampleLabel: sampleLabel)
        }
    }
}
