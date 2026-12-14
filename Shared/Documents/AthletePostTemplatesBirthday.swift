import SwiftUI

// BIRTHDAY POSTERS (4 Dec 2026, Luther: "create a couple of nice happy
// birthday posters for when we want to post about a kid's birthday"). Three
// templates beside the stat ones, picked in the composer under "Birthday":
// CONFETTI (the photo, confetti falling, HAPPY BIRTHDAY across the foot),
// BALLOONS (cream stock, the age as a giant foil number — or three balloons —
// behind the athlete lifted out of the photo) and PARTY CARD (the class
// colour, bunting, a taped polaroid). No game numbers on any of them.
//
// THE AGE IS THE COACH'S: a stored birthdate is usually the 1 September
// estimate a school grade writes, so nothing here reads it. The composer
// has "Turning" (none by default); with none, no number is printed.

extension AthletePostFacts {
    /// The name a birthday wish is said with: the given name, else the whole.
    var givenName: String { firstName.isEmpty ? lastName : firstName }
}

private enum Party {
    static let gold = Color(red: 1.0, green: 0.78, blue: 0.24)
    static let pink = Color(red: 1.0, green: 0.36, blue: 0.56)
    static let teal = Color(red: 0.18, green: 0.77, blue: 0.71)
    static let cream = Color(red: 0.97, green: 0.95, blue: 0.90)
    static let ink = Color(red: 0.12, green: 0.12, blue: 0.16)

    static func happy(_ zh: Bool) -> String { zh ? "生日" : "HAPPY" }
    static func birthday(_ zh: Bool) -> String { zh ? "快乐" : "BIRTHDAY" }
    static func script(_ zh: Bool) -> String { zh ? "生日快乐" : "Happy Birthday" }
    static func from(_ academy: String, _ zh: Bool) -> String {
        academy.isEmpty ? (zh ? "全体教练和队友祝你生日快乐" : "FROM YOUR COACHES AND TEAMMATES")
                        : (zh ? "\(academy) 全体祝你生日快乐" : "FROM ALL OF US AT \(academy.uppercased())")
    }
}

/// Confetti, the same on every draw (seeded): thicker at the top.
private struct Confetti: View {
    var colors: [Color]
    var count = 150
    /// How far down the pieces reach, as a share of the height.
    var reach: CGFloat = 0.8
    var seed: UInt64 = 11
    /// Leave the upper middle — where a face usually is — free of pieces.
    var clearsFace = false

    var body: some View {
        Canvas { context, size in
            var n = seed
            func next() -> CGFloat {
                n = n &* 6364136223846793005 &+ 1442695040888963407
                return CGFloat((n >> 33) % 10_000) / 10_000
            }
            for i in 0..<count {
                let x = next() * size.width
                let y = pow(next(), 1.7) * size.height * reach
                let w = 14 + next() * 22, h = 8 + next() * 12
                let angle = Angle.degrees(Double(next()) * 180)
                let color = colors[i % colors.count].opacity(0.75 + Double(next()) * 0.25)
                if clearsFace {
                    let dx = (x / size.width - 0.5) / 0.26, dy = (y / size.height - 0.32) / 0.24
                    if dx * dx + dy * dy < 1 { continue }
                }
                var piece = context
                piece.translateBy(x: x, y: y)
                piece.rotate(by: angle)
                if i % 4 == 0 {
                    piece.fill(Path(ellipseIn: CGRect(x: -h / 2, y: -h / 2, width: h, height: h)), with: .color(color))
                } else {
                    piece.fill(Path(roundedRect: CGRect(x: -w / 2, y: -h / 2, width: w, height: h), cornerRadius: 2),
                               with: .color(color))
                }
            }
        }
        .allowsHitTesting(false)
    }
}

/// A balloon with its knot and string.
private struct Balloon: View {
    var color: Color
    var size: CGFloat
    var string: CGFloat
    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Ellipse().fill(color)
                Ellipse().fill(LinearGradient(colors: [.white.opacity(0.55), .clear], startPoint: .topLeading, endPoint: .center))
                    .frame(width: size * 0.34, height: size * 0.5)
                    .offset(x: -size * 0.18, y: -size * 0.22)
                Ellipse().fill(.black.opacity(0.12)).mask(
                    LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom))
            }
            .frame(width: size, height: size * 1.2)
            Triangle().fill(color).frame(width: size * 0.12, height: size * 0.08)
            Path { p in
                p.move(to: CGPoint(x: 6, y: 0))
                p.addCurve(to: CGPoint(x: 6, y: string),
                           control1: CGPoint(x: 26, y: string * 0.35), control2: CGPoint(x: -14, y: string * 0.65))
            }
            .stroke(Party.ink.opacity(0.45), lineWidth: 2.5)
            .frame(width: 12, height: string)
        }
    }
    private struct Triangle: Shape {
        func path(in r: CGRect) -> Path {
            Path { p in
                p.move(to: CGPoint(x: r.midX, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
                p.addLine(to: CGPoint(x: r.minX, y: r.maxY)); p.closeSubpath()
            }
        }
    }
}

private struct Starburst: Shape {
    var points = 14
    func path(in r: CGRect) -> Path {
        let c = CGPoint(x: r.midX, y: r.midY), outer = min(r.width, r.height) / 2, inner = outer * 0.8
        var p = Path()
        for i in 0..<(points * 2) {
            let a = CGFloat(i) * .pi / CGFloat(points) - .pi / 2
            let rad = i % 2 == 0 ? outer : inner
            let pt = CGPoint(x: c.x + cos(a) * rad, y: c.y + sin(a) * rad)
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        p.closeSubpath()
        return p
    }
}

/// A line of flags hanging across the top.
private struct Bunting: View {
    var colors: [Color]
    var body: some View {
        Canvas { context, size in
            let sag = size.height * 0.42
            func point(_ t: CGFloat) -> CGPoint {
                // The quadratic the string follows.
                let a = CGPoint(x: -20, y: 8), c = CGPoint(x: size.width / 2, y: sag * 2), b = CGPoint(x: size.width + 20, y: 8)
                let u = 1 - t
                return CGPoint(x: u * u * a.x + 2 * u * t * c.x + t * t * b.x, y: u * u * a.y + 2 * u * t * c.y + t * t * b.y)
            }
            let flags = 9
            for i in 0..<flags {
                let t0 = (CGFloat(i) + 0.12) / CGFloat(flags), t1 = (CGFloat(i) + 0.88) / CGFloat(flags)
                let p0 = point(t0), p1 = point(t1)
                let mid = CGPoint(x: (p0.x + p1.x) / 2, y: (p0.y + p1.y) / 2 + size.height * 0.56)
                var flag = Path()
                flag.move(to: p0); flag.addLine(to: p1); flag.addLine(to: mid); flag.closeSubpath()
                context.fill(flag, with: .color(colors[i % colors.count]))
            }
            var string = Path()
            string.move(to: point(0))
            for i in 1...40 { string.addLine(to: point(CGFloat(i) / 40)) }
            context.stroke(string, with: .color(.white.opacity(0.9)), lineWidth: 4)
        }
        .allowsHitTesting(false)
    }
}

private struct PartyFooter: View {
    let facts: AthletePostFacts
    var color: Color = .white
    var body: some View {
        Text(Party.from(facts.academy, facts.chinese))
            .withAcademyLogo(34)
            .font(.system(size: 24, weight: .bold)).tracking(facts.chinese ? 1 : 3)
            .foregroundStyle(color)
            .lineLimit(1).minimumScaleFactor(0.5)
    }
}

// MARK: - 1. Confetti — the photo, confetti, HAPPY BIRTHDAY across the foot

struct BirthdayConfettiPost: View {
    let facts: AthletePostFacts
    let photo: PlatformImage
    let size: CGSize

    var body: some View {
        let zh = facts.chinese
        let square = size.height < size.width * 1.1
        ZStack(alignment: .bottom) {
            PostPhotoFill(photo: photo)
            LinearGradient(stops: [.init(color: .black.opacity(0.35), location: 0),
                                   .init(color: .clear, location: 0.25),
                                   .init(color: .clear, location: 0.42),
                                   .init(color: .black.opacity(0.6), location: 0.66),
                                   .init(color: .black.opacity(0.95), location: 1)],
                           startPoint: .top, endPoint: .bottom)
            Confetti(colors: [facts.color, .white, Party.gold, Party.pink, Party.teal], count: square ? 150 : 200, clearsFace: true)
            VStack(alignment: .leading, spacing: 0) {
                Text(Party.happy(zh)).font(postLight(square ? 120 : 150)).foregroundStyle(.white.opacity(0.9))
                    .padding(.bottom, square ? -26 : -34)
                Text(Party.birthday(zh)).font(postHeavy(square ? 190 : 236)).foregroundStyle(.white)
                    .lineLimit(1).minimumScaleFactor(0.5)
                HStack(spacing: 18) {
                    Text(facts.givenName.uppercased())
                        .font(postHeavy(square ? 62 : 74)).foregroundStyle(.black)
                        .lineLimit(1).minimumScaleFactor(0.5)
                        .padding(.horizontal, 26).padding(.vertical, 8)
                        .background(Party.gold)
                    Rectangle().fill(facts.color).frame(height: 8)
                }
                .padding(.top, 6)
                PartyFooter(facts: facts, color: .white.opacity(0.8)).padding(.top, 26)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 56).padding(.bottom, 52)
        }
        .overlay(alignment: .topTrailing) {
            if let age = facts.age {
                VStack(spacing: -14) {
                    if !zh { Text("TURNS").font(.system(size: 26, weight: .heavy)).tracking(3) }
                    Text("\(age)").font(postHeavy(150))
                    if zh { Text("岁").font(.system(size: 30, weight: .heavy)).padding(.top, 8) }
                }
                .foregroundStyle(.white)
                .frame(width: 236, height: 236)
                .background(Circle().fill(facts.color))
                .overlay(Circle().strokeBorder(.white, lineWidth: 8))
                .rotationEffect(.degrees(8))
                .shadow(color: .black.opacity(0.35), radius: 14, y: 6)
                .padding(44)
            }
        }
    }
}

// MARK: - 2. Balloons — cream stock, the age as a foil number behind the athlete

struct BirthdayBalloonPost: View {
    let facts: AthletePostFacts
    let photo: PlatformImage
    let cutout: PlatformImage?
    let size: CGSize

    var body: some View {
        let zh = facts.chinese
        let w = size.width, h = size.height
        let square = h < w * 1.1
        let band: CGFloat = 96
        ZStack {
            Party.cream
            Confetti(colors: [facts.color, Party.gold, Party.pink, Party.teal], count: 90, reach: 1, seed: 29)
                .opacity(0.55)
            // Behind the athlete: the number, or three balloons.
            if let age = facts.age {
                Text("\(age)")
                    .font(.system(size: h * (age > 9 ? 0.5 : 0.62), weight: .black, design: .rounded))
                    .foregroundStyle(LinearGradient(colors: [facts.color.opacity(0.95), facts.color],
                                                    startPoint: .top, endPoint: .bottom))
                    .overlay {
                        Text("\(age)")
                            .font(.system(size: h * (age > 9 ? 0.5 : 0.62), weight: .black, design: .rounded))
                            .foregroundStyle(LinearGradient(colors: [.white.opacity(0.5), .clear],
                                                            startPoint: .topLeading, endPoint: .center))
                    }
                    .shadow(color: .black.opacity(0.18), radius: 18, y: 10)
                    .rotationEffect(.degrees(-5))
                    .position(x: w * (square ? 0.3 : 0.5), y: h * (square ? 0.52 : 0.47))
            } else {
                HStack(alignment: .top, spacing: -h * 0.04) {
                    Balloon(color: Party.pink, size: h * 0.2, string: h * 0.2).rotationEffect(.degrees(-10)).padding(.top, h * 0.05)
                    Balloon(color: facts.color, size: h * 0.25, string: h * 0.26)
                    Balloon(color: Party.gold, size: h * 0.2, string: h * 0.2).rotationEffect(.degrees(10)).padding(.top, h * 0.06)
                }
                // Below the wish: the middle balloon wears the name's colour.
                .position(x: w * (square ? 0.3 : 0.5), y: h * (square ? 0.6 : 0.58))
            }
            // The athlete.
            SwiftUI.Group {
                if let cutout {
                    Image(platformImage: cutout).resizable().scaledToFit()
                        .frame(width: w * (square ? 0.56 : 0.86), height: h * (square ? 0.78 : 0.62), alignment: .bottom)
                        .shadow(color: .black.opacity(0.25), radius: 16, y: 8)
                } else {
                    let d = square ? h * 0.52 : w * 0.6
                    PostPhotoFill(photo: photo)
                        .frame(width: d, height: d)
                        .clipShape(Circle())
                        .overlay(Circle().strokeBorder(.white, lineWidth: 14))
                        .shadow(color: .black.opacity(0.25), radius: 18, y: 8)
                        .padding(.bottom, square ? h * 0.1 : h * 0.07)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: square ? .bottomTrailing : .bottom)
            .padding(.bottom, band)
            .padding(.trailing, square ? 40 : 0)
            // The wish.
            VStack(spacing: zh ? 6 : -18) {
                Text(Party.script(zh))
                    .font(zh ? .system(size: square ? 96 : 124, weight: .black, design: .rounded)
                             : .custom("SnellRoundhand-Black", size: square ? 112 : 144))
                    .foregroundStyle(Party.ink)
                    .lineLimit(1).minimumScaleFactor(0.5)
                Text(facts.givenName.uppercased() + (zh ? "" : "!"))
                    .font(postHeavy(square ? 96 : 124)).foregroundStyle(facts.color)
                    .lineLimit(1).minimumScaleFactor(0.4)
            }
            .rotationEffect(.degrees(-3))
            .padding(.horizontal, 60)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .padding(.top, square ? 34 : 60)
            // The band at the foot.
            PartyFooter(facts: facts)
                .padding(.horizontal, 40)
                .frame(maxWidth: .infinity, minHeight: band)
                .background(facts.color)
                .frame(maxHeight: .infinity, alignment: .bottom)
        }
    }
}

// MARK: - 3. Party card — the class colour, bunting, a taped polaroid

struct BirthdayCardPost: View {
    let facts: AthletePostFacts
    let photo: PlatformImage
    let size: CGSize

    var body: some View {
        let zh = facts.chinese
        let w = size.width, h = size.height
        let square = h < w * 1.1
        let pw = square ? h * 0.52 : w * 0.64
        ZStack {
            facts.color
            LinearGradient(colors: [.white.opacity(0.14), .clear, .black.opacity(0.28)], startPoint: .top, endPoint: .bottom)
            PostHalftone(color: .black.opacity(0.1))
            Confetti(colors: [.white, Party.gold, Party.pink, Party.teal], count: 110, reach: 1, seed: 5).opacity(0.8)
            Bunting(colors: [.white, Party.gold, Party.pink, Party.teal])
                .frame(height: h * 0.15)
                .frame(maxHeight: .infinity, alignment: .top)
            VStack(spacing: square ? 16 : 28) {
                // The polaroid.
                VStack(spacing: 0) {
                    PostPhotoFill(photo: photo).frame(width: pw - 56, height: pw - 56)
                    Text(Party.script(zh) + (zh ? "！" : "!"))
                        .font(zh ? .system(size: 54, weight: .heavy, design: .rounded)
                                 : .custom("SnellRoundhand-Black", size: 72))
                        .foregroundStyle(Party.ink)
                        .lineLimit(1).minimumScaleFactor(0.5)
                        .frame(height: square ? 100 : 124)
                }
                .padding(.top, 28).padding(.horizontal, 28)
                .background(.white)
                .overlay(alignment: .top) {
                    Rectangle().fill(Party.cream.opacity(0.85))
                        .frame(width: 190, height: 52).rotationEffect(.degrees(-4)).offset(y: -24)
                }
                .overlay(alignment: .topTrailing) {
                    if let age = facts.age {
                        VStack(spacing: -10) {
                            if !zh { Text("TURNS").font(.system(size: 22, weight: .heavy)).tracking(3) }
                            Text("\(age)").font(postHeavy(118))
                            if zh { Text("岁啦").font(.system(size: 24, weight: .heavy)) }
                        }
                        .foregroundStyle(Party.ink)
                        .frame(width: 220, height: 220)
                        .background(Starburst().fill(Party.gold))
                        .rotationEffect(.degrees(12))
                        .shadow(color: .black.opacity(0.3), radius: 10, y: 5)
                        .offset(x: 86, y: -64)
                    }
                }
                .rotationEffect(.degrees(-4))
                .shadow(color: .black.opacity(0.35), radius: 22, y: 12)
                Text(facts.givenName.uppercased())
                    .font(postHeavy(square ? 120 : 170)).foregroundStyle(.white)
                    .lineLimit(1).minimumScaleFactor(0.4)
                    .padding(.horizontal, 60)
                PartyFooter(facts: facts, color: .white.opacity(0.85)).padding(.horizontal, 50)
            }
            .padding(.top, h * (square ? 0.1 : 0.12))
            .padding(.bottom, square ? 26 : 44)
        }
    }
}
