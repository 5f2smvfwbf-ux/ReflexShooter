import SwiftUI
import RealityKit
import ARKit

@main
struct ARTacticalShooterApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}

enum EntityType: String, CaseIterable, Identifiable {
    case swat = "سوات"
    case criminal = "مجرم"
    case cover = "كفر/ساتر"
    case car = "سيارة"
    case apc = "مدرعة"
    case tank = "دبابة"

    var id: String { rawValue }

    var maxHP: Int {
        switch self {
        case .swat: return 120
        case .criminal: return 100
        case .cover: return 999
        case .car: return 400
        case .apc: return 800
        case .tank: return 1500
        }
    }

    var isEnemy: Bool {
        self == .criminal
    }
}

enum GameMode: String {
    case combat = "قتال مباشر"
    case editor = "محرر السيناريو"
}

struct SpawnedUnit {
    let id: UUID
    let type: EntityType
    var hp: Int
    let entity: ModelEntity
}

class ARGameCoordinator: NSObject, ObservableObject {
    weak var arView: ARView?
    @Published var units: [SpawnedUnit] = []
    @Published var playerHP: Int = 150
    @Published var ammo: Int = 30
    @Published var score: Int = 0
    @Published var selectedType: EntityType = .swat
    @Published var mode: GameMode = .combat
    @Published var statusText: String = "وجّه الكاميرا للأرضية ثم اختر سيناريو أو أضف وحدات"

    private var rootAnchor: AnchorEntity?
    private var aiTimer: Timer?

    func setupARView(_ view: ARView) {
        self.arView = view
        let config = ARWorldTrackingConfiguration()
        config.planeDetection = [.horizontal]
        view.session.run(config)

        let anchor = AnchorEntity(plane: .horizontal)
        view.scene.addAnchor(anchor)
        self.rootAnchor = anchor

        let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap(_:)))
        view.addGestureRecognizer(tap)

        startAI()
    }

    @objc private func handleTap(_ gesture: UITapGestureRecognizer) {
        guard mode == .editor, let arView = arView, let anchor = rootAnchor else { return }
        let loc = gesture.location(in: arView)
        let results = arView.raycast(from: loc, allowing: .estimatedPlane, alignment: .horizontal)
        if let first = results.first {
            let worldPos = first.worldTransform.columns.3
            let localPos = anchor.convert(position: SIMD3<Float>(worldPos.x, worldPos.y, worldPos.z), from: nil)
            spawnUnit(type: selectedType, at: localPos)
        }
    }

    func spawnUnit(type: EntityType, at position: SIMD3<Float>) {
        guard let anchor = rootAnchor else { return }
        let mesh: MeshResource
        let color: UIColor

        switch type {
        case .swat:
            mesh = MeshResource.generateCapsule(height: 0.45, radius: 0.1)
            color = .systemBlue
        case .criminal:
            mesh = MeshResource.generateCapsule(height: 0.45, radius: 0.1)
            color = .systemRed
        case .cover:
            mesh = MeshResource.generateBox(size: [0.6, 0.35, 0.15])
            color = .darkGray
        case .car:
            mesh = MeshResource.generateBox(size: [0.5, 0.25, 0.9])
            color = .systemGreen
        case .apc:
            mesh = MeshResource.generateBox(size: [0.65, 0.4, 1.1])
            color = .brown
        case .tank:
            mesh = MeshResource.generateBox(size: [0.85, 0.45, 1.35])
            color = .systemTeal
        }

        let mat = SimpleMaterial(color: color, roughness: 0.4, isMetallic: type == .tank || type == .apc)
        let model = ModelEntity(mesh: mesh, materials: [mat])
        model.position = position + SIMD3<Float>(0, 0.22, 0)
        model.generateCollisionShapes(recursive: true)

        let id = UUID()
        model.name = id.uuidString
        anchor.addChild(model)

        units.append(SpawnedUnit(id: id, type: type, hp: type.maxHP, entity: model))
        statusText = "تم إضافة \(type.rawValue)"
    }

    func loadScenario(_ index: Int) {
        clearAll()
        playerHP = 150
        ammo = 30
        if index == 1 {
            // اقتحام الغرفة
            spawnUnit(type: .swat, at: [-0.5, 0, -0.8])
            spawnUnit(type: .swat, at: [0.5, 0, -0.8])
            spawnUnit(type: .cover, at: [0.0, 0, -1.6])
            spawnUnit(type: .criminal, at: [-0.6, 0, -2.3])
            spawnUnit(type: .criminal, at: [0.6, 0, -2.3])
            statusText = "سيناريو 1: اقتحام الغرفة"
        } else if index == 2 {
            // كمين الشارع والمدرعة
            spawnUnit(type: .apc, at: [-0.8, 0, -1.4])
            spawnUnit(type: .car, at: [0.8, 0, -1.5])
            spawnUnit(type: .swat, at: [0.0, 0, -1.0])
            spawnUnit(type: .cover, at: [0.0, 0, -2.2])
            spawnUnit(type: .criminal, at: [-0.9, 0, -2.8])
            spawnUnit(type: .criminal, at: [0.9, 0, -2.8])
            statusText = "سيناريو 2: كمين الشارع والمدرعة"
        } else {
            // حصار الدبابة
            spawnUnit(type: .tank, at: [0.0, 0, -1.5])
            spawnUnit(type: .swat, at: [-0.9, 0, -1.1])
            spawnUnit(type: .swat, at: [0.9, 0, -1.1])
            spawnUnit(type: .criminal, at: [-0.7, 0, -2.8])
            spawnUnit(type: .criminal, at: [0.0, 0, -3.0])
            spawnUnit(type: .criminal, at: [0.7, 0, -2.8])
            statusText = "سيناريو 3: حصار الدبابة"
        }
    }

    func clearAll() {
        for u in units { u.entity.removeFromParent() }
        units.removeAll()
        statusText = "تم مسح الميدان"
    }

    func firePlayerWeapon() {
        guard ammo > 0, playerHP > 0, let arView = arView else { return }
        ammo -= 1
        let center = CGPoint(x: arView.bounds.midX, y: arView.bounds.midY)
        let hits = arView.hitTest(center)
        if let first = hits.first, let id = UUID(uuidString: first.entity.name),
           let idx = units.firstIndex(where: { $0.id == id }) {
            if units[idx].type == .cover {
                statusText = "أصبت الساتر!"
                return
            }
            units[idx].hp -= 45
            if units[idx].hp <= 0 {
                units[idx].entity.removeFromParent()
                let killed = units.remove(at: idx)
                score += killed.type.isEnemy ? 25 : 0
                statusText = "تم إسقاط \(killed.type.rawValue)!"
            } else {
                statusText = "إصابة \(units[idx].type.rawValue) (\(units[idx].hp) HP)"
            }
        }
    }

    func reload() {
        ammo = 30
        statusText = "تم إعادة التلقيم"
    }

    private func startAI() {
        aiTimer?.invalidate()
        aiTimer = Timer.scheduledTimer(withTimeInterval: 1.4, repeats: true) { [weak self] _ in
            guard let self = self, self.mode == .combat, self.playerHP > 0 else { return }
            let enemies = self.units.filter { $0.type.isEnemy }
            if !enemies.isEmpty {
                // حركة بسيطة نحو الميدان + اشتباك
                for e in enemies {
                    e.entity.position.z += Float.random(in: -0.05...0.08)
                }
                self.playerHP = max(0, self.playerHP - 4)
            }
        }
    }
}

struct ARViewContainer: UIViewRepresentable {
    @ObservedObject var coordinator: ARGameCoordinator

    func makeUIView(context: Context) -> ARView {
        let arView = ARView(frame: .zero)
        coordinator.setupARView(arView)
        return arView
    }

    func updateUIView(_ uiView: ARView, context: Context) {}
}

struct ContentView: View {
    @StateObject private var game = ARGameCoordinator()
    @State private var showMenu = true

    var body: some View {
        ZStack {
            ARViewContainer(coordinator: game)
                .ignoresSafeArea()

            // علامة التصويب في وسط الشاشة
            if game.mode == .combat && !showMenu {
                Image(systemName: "plus")
                    .font(.title2.bold())
                    .foregroundColor(.green)
            }

            VStack {
                // الشريط العلوي
                HStack {
                    Button { showMenu.toggle() } label: {
                        Image(systemName: "line.3.horizontal")
                            .padding(10)
                            .background(Color.black.opacity(0.65))
                            .clipShape(Circle())
                    }
                    Text(game.statusText)
                        .font(.caption.bold())
                        .lineLimit(1)
                    Spacer()
                    Text("❤️ \(game.playerHP)")
                    Text("🎯 \(game.score)")
                }
                .foregroundColor(.white)
                .padding(.horizontal)
                .padding(.top, 10)

                Spacer()

                // شريط المحرر أو أزرار القتال
                if game.mode == .editor {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(EntityType.allCases) { type in
                                Button(type.rawValue) {
                                    game.selectedType = type
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(game.selectedType == type ? Color.cyan : Color.black.opacity(0.7))
                                .foregroundColor(game.selectedType == type ? .black : .white)
                                .cornerRadius(10)
                            }
                            Button("مسح") { game.clearAll() }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(Color.red.opacity(0.8))
                                .foregroundColor(.white)
                                .cornerRadius(10)
                        }
                        .padding(.horizontal)
                    }
                    .padding(.bottom, 12)
                } else {
                    HStack(spacing: 20) {
                        Button("تلقيم (\(game.ammo))") { game.reload() }
                            .padding()
                            .background(Color.black.opacity(0.7))
                            .foregroundColor(.white)
                            .cornerRadius(12)

                        Button {
                            game.firePlayerWeapon()
                        } label: {
                            Text("إطلاق نار")
                                .font(.headline.bold())
                                .padding(.horizontal, 28)
                                .padding(.vertical, 16)
                                .background(Color.red)
                                .foregroundColor(.white)
                                .cornerRadius(16)
                        }
                    }
                    .padding(.bottom, 20)
                }
            }

            // القائمة الرئيسية
            if showMenu {
                VStack(spacing: 14) {
                    Text("AR Tactical Shooter")
                        .font(.title.bold())
                        .foregroundColor(.cyan)

                    Picker("الوضع", selection: $game.mode) {
                        Text("قتال مباشر").tag(GameMode.combat)
                        Text("محرر السيناريو").tag(GameMode.editor)
                    }
                    .pickerStyle(.segmented)

                    Button("سيناريو 1: اقتحام الغرفة") { game.loadScenario(1); showMenu = false }
                        .buttonStyle(.borderedProminent)
                    Button("سيناريو 2: كمين الشارع والمدرعة") { game.loadScenario(2); showMenu = false }
                        .buttonStyle(.borderedProminent)
                    Button("سيناريو 3: حصار الدبابة") { game.loadScenario(3); showMenu = false }
                        .buttonStyle(.borderedProminent)
                    Button("دخول للمحرر الحر") { game.mode = .editor; showMenu = false }
                        .buttonStyle(.bordered)
                }
                .padding(24)
                .background(Color.black.opacity(0.88))
                .cornerRadius(20)
                .padding()
            }
        }
    }
}
