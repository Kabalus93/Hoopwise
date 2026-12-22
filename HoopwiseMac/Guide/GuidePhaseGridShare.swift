import SwiftUI

/// Mac share of the phase grid opens the same planning window.
struct GuidePhaseGridShare: View {
    let target: GuidePhaseGridTarget
    var body: some View {
        GuidePhaseGridMac(target: target)
    }
}
