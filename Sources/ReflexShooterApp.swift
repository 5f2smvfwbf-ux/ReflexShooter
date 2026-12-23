import SwiftUI

@main
struct ReflexShooterApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}

struct Target: Identifiable {
    let id = UUID()
    var x: CGFloat
    var y: CGFloat
    var points: Int
    var icon: String
    var color: Color
}

struct ContentView: View {
    @State private var score = 0
    @State private var timeLeft = 30
    @AppStorage("bestScore") private var bestScore = 0
    @State private var targets: [Target] = []
    @State private var isPlaying = false
    @State private var gameOver = false
    @State private var timer: Timer?
    @State private var spawnTimer: Timer?

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.08, green: 0.13, blue: 0.2), .black], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                HStack {
                    Text("النقاط: \(score)")
                    Spacer()
                    Text("الوقت: \(timeLeft)ث")
                    Spacer()
                    Text("الأعلى: \(bestScore)")
                }
                .font(.headline.bold())
                .foregroundColor(.cyan)
                .padding()
                .background(Color.black.opacity(0.4))

                GeometryReader { geo in
                    ZStack {
                        ForEach(targets) { target in
                            Button {
                                hitTarget(target)
                            } label: {
                                Text(target.icon)
                                    .font(.title)
                                    .frame(width: 64, height: 64)
                                    .background(target.color)
                                    .clipShape(Circle())
                                    .overlay(Circle().stroke(Color.white, lineWidth: 2))
                                    .shadow(radius: 6)
                            }
                            .position(x: target.x, y: target.y)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .onChange(of: isPlaying) { playing in
                        if playing {
                            startTimers(in: geo.size)
                        }
                    }
                }
            }

            if !isPlaying {
                VStack(spacing: 16) {
                    Text(gameOver ? "انتهى الوقت!" : "🎯 قنص سريع")
                        .font(.largeTitle.bold())
                        .foregroundColor(.cyan)

                    if gameOver {
                        Text("نقاطك: \(score)")
                            .font(.title2.bold())
                            .foregroundColor(.white)
                        Text("أعلى نتيجة: \(bestScore)")
                            .foregroundColor(.gray)
                    } else {
                        Text("🔴 عادي (+10)  |  🟡 ذهبي (+25)  |  💣 فخ (-15)")
                            .font(.subheadline)
                            .foregroundColor(.white.opacity(0.85))
                            .multilineTextAlignment(.center)
                    }

                    Button {
                        startGame()
                    } label: {
                        Text(gameOver ? "العب مرة ثانية" : "ابدأ اللعب")
                            .font(.title3.bold())
                            .foregroundColor(.black)
                            .padding(.horizontal, 40)
                            .padding(.vertical, 14)
                            .background(Color.cyan)
                            .cornerRadius(14)
                    }
                }
                .padding(32)
                .background(Color.black.opacity(0.9))
                .cornerRadius(24)
                .padding()
            }
        }
    }

    private func startGame() {
        score = 0
        timeLeft = 30
        targets.removeAll()
        gameOver = false
        isPlaying = true
    }

    private func startTimers(in size: CGSize) {
        timer?.invalidate()
        spawnTimer?.invalidate()

        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { _ in
            timeLeft -= 1
            if timeLeft <= 0 {
                endGame()
            }
        }

        spawnTimer = Timer.scheduledTimer(withTimeInterval: 0.65, repeats: true) { _ in
            spawnTarget(in: size)
        }
    }

    private func spawnTarget(in size: CGSize) {
        let margin: CGFloat = 45
        let x = CGFloat.random(in: margin...max(margin + 1, size.width - margin))
        let y = CGFloat.random(in: margin...max(margin + 1, size.height - margin))

        let r = Double.random(in: 0...1)
        let target: Target
        if r < 0.2 {
            target = Target(x: x, y: y, points: 25, icon: "★", color: .yellow)
        } else if r < 0.35 {
            target = Target(x: x, y: y, points: -15, icon: "💣", color: .gray)
        } else {
            target = Target(x: x, y: y, points: 10, icon: "🎯", color: .red)
        }

        targets.append(target)
        let id = target.id
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) {
            targets.removeAll { $0.id == id }
        }
    }

    private func hitTarget(_ target: Target) {
        score = max(0, score + target.points)
        targets.removeAll { $0.id == target.id }
    }

    private func endGame() {
        timer?.invalidate()
        spawnTimer?.invalidate()
        targets.removeAll()
        isPlaying = false
        gameOver = true
        if score > bestScore {
            bestScore = score
        }
    }
}
