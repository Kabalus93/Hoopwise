import Foundation

/// English or Chinese, by the app's own language switch (Q15). Moved from the
/// Mac's MacPlace.swift on 18 Dec 2026 so the film desk's shared views can use
/// it on the iPad too.
@MainActor
func tr(_ english: String, _ chinese: String) -> String {
    LocalizationManager.shared.currentLanguage == .chinese ? chinese : english
}
