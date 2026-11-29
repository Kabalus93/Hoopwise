# App Privacy ("nutrition label") — answers, derived from the code

App Store Connect → App Privacy → "Do you or your third-party partners collect
data from this app?" → **No, we do not collect data from this app.**

Result on the product page: **Data Not Collected**.

中文说明：在 App Store Connect 的“App 隐私”里选择“否，我们不从此 App 收集数据”，商店页面会显示“未收集数据”。依据见下表。

## Why that is the true answer (iOS and iPadOS build)

Apple's definition: data is "collected" when it is sent off the device in a
way that lets you or a partner access it beyond servicing the request. Checked
on 29 November 2026 against every network call in the app (`URLSession`,
`CKContainer`, `NWListener`, `UIApplication.open`):

| What leaves the device | Where it goes | Who can read it | Collected? |
|---|---|---|---|
| The coach's whole database (athletes, sessions, contracts…) | Apple's CloudKit **private** database of the user's own iCloud account (`iCloud.com.hoopwise.Hoopwise`, SwiftData's built-in sync) | Only the user. The developer has no access to a private database. | No |
| A request for an image at a URL stored on a drill's link (a video thumbnail) or on an old profile-image URL | The host of that link | That host sees an ordinary image request; no user data is attached | No |
| Opening Help / Privacy / Terms | Safari | — | No |
| Nothing else | — | — | — |

- No analytics, crash-reporting, advertising or any third-party SDK. The
  project has no package dependencies.
- No account, so no email, name or identifier ever reaches the developer.
- Photos: read from the user's library and kept there; the app stores only an
  index. Background removal and face detection run on the device (Apple
  Vision).
- Tracking: none. `NSPrivacyTracking` is false and there are no tracking
  domains (`Hoopwise/PrivacyInfo.xcprivacy`).
- The Claude features (describe a drill, write a drill's steps, the Claude
  Desktop connector) exist **only in the Mac build**: on iPhone and iPad the
  settings that would hold a key are not compiled in
  (`#if targetEnvironment(macCatalyst)`), so no request to Anthropic can be
  made from the iOS app.

## If you later add the Mac platform to this listing

The label applies to every platform under the same app record. On the Mac the
coach can paste their own Anthropic API key, after which the text of drills
(not athletes) is sent to Anthropic when they ask for it, and the Claude
Desktop connector lets Claude Desktop on the same Mac read athletes' names,
sessions and attendance when the coach switches it on. Both are the user's
own action with the user's own key or app, and the developer still receives
nothing — but read Apple's "optional disclosure" conditions again before
adding the platform, and say so in the privacy policy (the text in
`privacy-policy.md` already does).

## Other privacy answers in App Store Connect

- Privacy Policy URL: the page where you publish `privacy-policy.md`
  (the app's own Privacy link opens https://hoopwise.base44.app/Privacy, so
  publish it there — today that page is an empty stub).
- Age rating: no objectionable content, no user-generated content shared
  between users, no web browsing, no purchases → 4+.
- "Made for Kids": **No**. The app is used by adult coaches; it holds
  information about children but children do not use it.
- Export compliance: `ITSAppUsesNonExemptEncryption = NO` is in Info.plist
  (only Apple's HTTPS and SHA-256), so the question is not asked.
