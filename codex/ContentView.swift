import SwiftUI
import SwiftData
internal import Combine
import CoreMotion

// MARK: - CoreMotion Manager
class MotionManager: ObservableObject {
    private var motionManager = CMMotionManager()
    @Published var pitch: Double = 0.0
    @Published var roll: Double = 0.0
    
    init() {
        if motionManager.isDeviceMotionAvailable {
            motionManager.deviceMotionUpdateInterval = 1.0 / 60.0
            motionManager.startDeviceMotionUpdates(to: .main) { [weak self] (data, error) in
                guard let data = data, error == nil else { return }
                DispatchQueue.main.async {
                    self?.pitch = data.attitude.pitch
                    self?.roll = data.attitude.roll
                }
            }
        }
    }
}

// MARK: - Models

enum StreakMode: String, Codable {
    case forgiving = "forgiving"
    case hardcore = "hardcore"
}

@Model
final class UserSettings {
    var streakModeRaw: String = StreakMode.forgiving.rawValue
    var totalXP: Int = 0
    
    var streakMode: StreakMode {
        get { StreakMode(rawValue: streakModeRaw) ?? .forgiving }
        set { streakModeRaw = newValue.rawValue }
    }
    
    init(streakMode: StreakMode = .forgiving, totalXP: Int = 0) {
        self.streakModeRaw = streakMode.rawValue
        self.totalXP = totalXP
    }
}

@Model
final class Quest {
    var title: String
    var rank: String
    var category: String
    var xpReward: Int
    @Relationship(deleteRule: .cascade, inverse: \TaskItem.parentQuest)
    var tasks: [TaskItem] = []
    var streakCount: Int = 0
    var isHabit: Bool = false
    var createdAt: Date = Date()
    var lastCompletedDate: Date? = nil
    var isCompleted: Bool = false
    
    init(title: String, rank: String, category: String, xpReward: Int, streakCount: Int = 0, isHabit: Bool = false) {
        self.title = title
        self.rank = rank
        self.category = category
        self.xpReward = xpReward
        self.streakCount = streakCount
        self.isHabit = isHabit
        self.createdAt = Date()
        self.isCompleted = false
    }
}

@Model
final class TaskItem {
    var title: String
    var isCompleted: Bool = false
    var parentQuest: Quest?
    var createdAt: Date = Date()
    var completedAt: Date? = nil
    
    init(title: String, isCompleted: Bool = false) {
        self.title = title
        self.isCompleted = isCompleted
        self.createdAt = Date()
    }
}

// MARK: - Particle System & Visuals
struct Particle {
    var x: Double
    var y: Double
    var vx: Double
    var vy: Double
    var life: Double
    var maxLife: Double
    var color: Color
    var size: Double
}

class ParticleSystem: ObservableObject {
    @Published var particles: [Particle] = []
    @Published var xpPopups: [XPPopup] = []
    
    struct XPPopup: Identifiable {
        let id = UUID()
        let xp: Int
        var x: Double
        var y: Double
        var life: Double
        var maxLife: Double = 1.5
    }
    
    func emit(at point: CGPoint, xp: Int) {
        let colors: [Color] = [.cyan, .pink, .purple, Color(white: 0.9)]
        for _ in 0..<40 {
            let angle = Double.random(in: 0...(2 * .pi))
            let speed = Double.random(in: 3...12)
            let maxLife = Double.random(in: 0.5...1.2)
            let particle = Particle(
                x: point.x,
                y: point.y,
                vx: cos(angle) * speed,
                vy: sin(angle) * speed,
                life: maxLife,
                maxLife: maxLife,
                color: colors.randomElement()!,
                size: Double.random(in: 4...10)
            )
            particles.append(particle)
        }
        
        let popup = XPPopup(xp: xp, x: point.x, y: point.y, life: 1.5)
        xpPopups.append(popup)
    }

    func emitFireworks(at point: CGPoint, xp: Int) {
        let colors: [Color] = [.cyan, .pink, .purple, .yellow, Color(white: 0.9)]
        for _ in 0..<150 { // Massive payload
            let angle = Double.random(in: 0...(2 * .pi))
            let speed = Double.random(in: 5...25)
            let maxLife = Double.random(in: 1.0...3.0)
            let particle = Particle(
                x: point.x,
                y: point.y,
                vx: cos(angle) * speed,
                vy: sin(angle) * speed,
                life: maxLife,
                maxLife: maxLife,
                color: colors.randomElement()!,
                size: Double.random(in: 4...12)
            )
            particles.append(particle)
        }
        
        let popup = XPPopup(xp: xp, x: point.x, y: point.y, life: 3.0)
        xpPopups.append(popup)
    }
    
    func update(dt: Double) {
        for i in particles.indices.reversed() {
            particles[i].x += particles[i].vx
            particles[i].y += particles[i].vy
            particles[i].vy += 0.3 // Gravity
            particles[i].life -= dt
            
            if particles[i].life <= 0 {
                particles.remove(at: i)
            }
        }
        
        for i in xpPopups.indices.reversed() {
            xpPopups[i].y -= 40 * dt // Float upward
            xpPopups[i].life -= dt
            
            if xpPopups[i].life <= 0 {
                xpPopups.remove(at: i)
            }
        }
    }
}

// Global visual effect overlay
struct FXOverlayView: View {
    @ObservedObject var system: ParticleSystem
    
    var body: some View {
        Canvas { context, size in
            for p in system.particles {
                let rect = CGRect(x: p.x - p.size/2, y: p.y - p.size/2, width: p.size, height: p.size)
                var path = Path()
                path.addRect(rect)
                let opacity = p.life / p.maxLife
                context.fill(path, with: .color(p.color.opacity(opacity)))
                
                // Add a subtle glow
                context.addFilter(.blur(radius: 2))
                context.fill(path, with: .color(p.color.opacity(opacity * 0.5)))
            }
        }
        .allowsHitTesting(false)
        .overlay {
            ForEach(system.xpPopups) { popup in
                Text("+\(popup.xp) XP")
                    .font(.system(size: 32, weight: .black, design: .rounded))
                    .foregroundColor(.cyan)
                    .shadow(color: .pink, radius: 6, x: 0, y: 0)
                    .position(x: popup.x, y: popup.y)
                    .opacity(popup.life / popup.maxLife)
                    .allowsHitTesting(false)
            }
        }
    }
}

// MARK: - Advanced Vaporwave Aesthetics Views

struct RetroGridView: View {
    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { ctx, size in
                let width = size.width
                let height = size.height
                let vanishY = height * 0.35
                
                // Static vertical diverging lines
                let lineCount = 14
                for i in 0...lineCount {
                    let pct = CGFloat(i) / CGFloat(lineCount)
                    let startX = width * 2.5 * pct - width * 0.75
                    var path = Path()
                    path.move(to: CGPoint(x: width / 2, y: vanishY))
                    path.addLine(to: CGPoint(x: startX, y: height))
                    ctx.stroke(path, with: .color(.cyan.opacity(0.3)), lineWidth: 2)
                    ctx.addFilter(.blur(radius: 1))
                    ctx.stroke(path, with: .color(.cyan.opacity(0.5)), lineWidth: 1)
                }
                
                // Animated horizontal lines moving downward
                let now = timeline.date.timeIntervalSince1970
                let speed: Double = 1.5
                let t = now * speed
                let f = t.truncatingRemainder(dividingBy: 1.0)
                
                let hLines = 12
                for i in 0...hLines {
                    let rawY = CGFloat(i) + CGFloat(f)
                    let pct = pow(rawY / CGFloat(hLines), 3)
                    
                    if pct > 0 && pct <= 1.0 {
                        let yPos = vanishY + (height - vanishY) * pct
                        var path = Path()
                        path.move(to: CGPoint(x: 0, y: yPos))
                        path.addLine(to: CGPoint(x: width, y: yPos))
                        
                        let alpha = Double(pct) * 0.5
                        ctx.stroke(path, with: .color(.pink.opacity(alpha)), lineWidth: 2)
                        ctx.addFilter(.blur(radius: 2))
                        ctx.stroke(path, with: .color(.pink.opacity(alpha + 0.3)), lineWidth: 1)
                    }
                }
            }
        }
    }
}

struct FloatingShapesView: View {
    @State private var rotation: Double = 0
    @State private var offset: CGFloat = 0
    
    var body: some View {
        ZStack {
            // Floating Wireframe Sphere
            Circle()
                .stroke(Color.cyan, lineWidth: 2)
                .frame(width: 100, height: 100)
                .rotation3DEffect(.degrees(70), axis: (x: 1, y: 0, z: 0))
                .rotationEffect(.degrees(rotation))
                .offset(x: -80, y: -220 + offset)
                .shadow(color: .cyan, radius: 10)
            
            // Floating Wireframe Pyramid
            Path { path in
                let w: CGFloat = 80
                let h: CGFloat = 80
                path.move(to: CGPoint(x: w / 2, y: 0))
                path.addLine(to: CGPoint(x: w, y: h))
                path.addLine(to: CGPoint(x: 0, y: h))
                path.closeSubpath()
            }
            .stroke(Color.pink, lineWidth: 2)
            .frame(width: 80, height: 80)
            .rotation3DEffect(.degrees(rotation * 1.5), axis: (x: 0, y: 1, z: 0))
            .offset(x: 120, y: -120 - offset)
            .shadow(color: .pink, radius: 10)
        }
        .onAppear {
            withAnimation(.linear(duration: 12).repeatForever(autoreverses: false)) {
                rotation = 360
            }
            withAnimation(.easeInOut(duration: 4).repeatForever(autoreverses: true)) {
                offset = 40
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - App Entry Point
@main
struct VaporwaveQuestLogApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .modelContainer(for: [Quest.self, TaskItem.self, UserSettings.self])
    }
}

// MARK: - View Modifiers
struct GlassmorphicStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(.ultraThinMaterial)
            .cornerRadius(16)
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .stroke(LinearGradient(colors: [.cyan.opacity(0.6), .pink.opacity(0.3)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
            )
            .shadow(color: .cyan.opacity(0.2), radius: 8, x: 0, y: 0)
    }
}

extension View {
    func glassmorphic() -> some View {
        self.modifier(GlassmorphicStyle())
    }
    
    func parallax(pitch: Double, roll: Double) -> some View {
        self.rotation3DEffect(
            .degrees(pitch * 30),
            axis: (x: 1, y: 0, z: 0)
        )
        .rotation3DEffect(
            .degrees(roll * 30),
            axis: (x: 0, y: 1, z: 0)
        )
    }
}

// MARK: - Main ContentView
struct ContentView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var tasks: [TaskItem]
    @Query private var quests: [Quest]
    @Query private var settingsArray: [UserSettings]
    
    @StateObject private var fxSystem = ParticleSystem()
    @StateObject private var motionManager = MotionManager()
    
    @State private var inputString: String = ""
    @State private var currentTab: Tab = .tasks
    @State private var sortMode: SortMode = .date
    
    enum Tab { case tasks, quests }
    enum SortMode { case date, rank, category }
    
    var settings: UserSettings {
        if let first = settingsArray.first {
            return first
        } else {
            let newSettings = UserSettings()
            modelContext.insert(newSettings)
            return newSettings
        }
    }
    
    var sortedTasks: [TaskItem] {
        let uncompleted = tasks.filter { !$0.isCompleted }
        switch sortMode {
        case .date: return uncompleted.sorted(by: { $0.createdAt > $1.createdAt })
        case .rank: return uncompleted.sorted(by: { ($0.parentQuest?.rank ?? "D") < ($1.parentQuest?.rank ?? "D") })
        case .category: return uncompleted.sorted(by: { ($0.parentQuest?.category ?? "") < ($1.parentQuest?.category ?? "") })
        }
    }
    
    var body: some View {
        NavigationStack {
            ZStack {
                // Main Vaporwave Background
                LinearGradient(colors: [Color(red: 0.1, green: 0.0, blue: 0.2), Color(red: 0.2, green: 0.05, blue: 0.15)], startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea()
                
                RetroGridView()
                    .ignoresSafeArea()
                
                FloatingShapesView()
                    .ignoresSafeArea()
                
                VStack(spacing: 0) {
                    // Header
                    HStack {
                        Text("theCodex")
                            .font(.system(size: 20, weight: .bold, design: .monospaced))
                            .foregroundColor(.cyan)
                            .shadow(color: .pink, radius: 4)
                        Spacer()
                        VStack(alignment: .trailing) {
                            Text("TOTAL XP")
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundColor(.pink)
                            Text("\(settings.totalXP)")
                                .font(.system(size: 24, weight: .black, design: .rounded))
                                .foregroundColor(.white)
                                .shadow(color: .cyan, radius: 4)
                        }
                    }
                    .padding()
                    
                    // Toggle Tab
                    HStack {
                        TabButton(title: "Tasks", isSelected: currentTab == .tasks) { currentTab = .tasks }
                        TabButton(title: "Quests", isSelected: currentTab == .quests) { currentTab = .quests }
                    }
                    .padding(.horizontal)
                    .padding(.bottom, 10)
                    
                    // Content
                    if currentTab == .tasks {
                        TasksView(tasks: sortedTasks, sortMode: $sortMode, settings: settings, fxSystem: fxSystem, motionManager: motionManager)
                    } else {
                        QuestsView(quests: quests, settings: settings, fxSystem: fxSystem, motionManager: motionManager)
                    }
                    
                    Spacer()
                    
                    // Input Bottom
                    InputView(text: $inputString, onSubmit: parseAndAdd)
                }
                
                // FX Overlay
                FXOverlayView(system: fxSystem)
                    .ignoresSafeArea()
            }
            .onReceive(Timer.publish(every: 1/60, on: .main, in: .common).autoconnect()) { _ in
                fxSystem.update(dt: 1/60)
            }
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("TurnInQuest"))) { notification in
                if let xp = notification.userInfo?["xp"] as? Int {
                    let midX = UIScreen.main.bounds.midX
                    let midY = UIScreen.main.bounds.midY
                    
                    fxSystem.emitFireworks(at: CGPoint(x: midX, y: midY), xp: xp)
                    settings.totalXP += xp
                }
            }
            .preferredColorScheme(.dark)
        }
    }
    
    struct TabButton: View {
        let title: String
        let isSelected: Bool
        let action: () -> Void
        
        var body: some View {
            Button(action: action) {
                Text(title)
                    .font(.system(size: 16, weight: .bold, design: .monospaced))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(isSelected ? Color.pink.opacity(0.7) : Color.white.opacity(0.1))
                    .foregroundColor(isSelected ? .white : .gray)
                    .cornerRadius(20)
                    .overlay(
                        RoundedRectangle(cornerRadius: 20)
                            .stroke(isSelected ? Color.cyan : Color.clear, lineWidth: 2)
                    )
            }
        }
    }
    
    // MARK: NLP Parsing
    private func parseAndAdd() {
        let input = inputString.trimmingCharacters(in: .whitespaces)
        guard !input.isEmpty else { return }
        
        // Regex format: [Task Name] @[Quest Name] ![Rank] #[Category]
        var taskTitle = input
        var questName: String = "Side"
        var rankStr: String = "D"
        var categoryStr: String = "Side"
        
        let pattern = #"^(.*?)(?:\s+@(\S+))?(?:\s+!([SABCD]))?(?:\s+#(\S+))?$"#
        if let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) {
            let nsString = input as NSString
            if let match = regex.firstMatch(in: input, options: [], range: NSRange(location: 0, length: nsString.length)) {
                
                let tRange = match.range(at: 1)
                if tRange.location != NSNotFound {
                    taskTitle = nsString.substring(with: tRange).trimmingCharacters(in: .whitespaces)
                }
                
                let qRange = match.range(at: 2)
                if qRange.location != NSNotFound {
                    questName = nsString.substring(with: qRange)
                }
                
                let rRange = match.range(at: 3)
                if rRange.location != NSNotFound {
                    rankStr = nsString.substring(with: rRange).uppercased()
                }
                
                let cRange = match.range(at: 4)
                if cRange.location != NSNotFound {
                    categoryStr = nsString.substring(with: cRange)
                }
            }
        }
        
        let xp: Int
        switch rankStr {
        case "S": xp = 100
        case "A": xp = 50
        case "B": xp = 30
        case "C": xp = 20
        default: xp = 10
        }
        
        let quest = quests.first(where: { $0.title.lowercased() == questName.lowercased() }) ?? {
            let q = Quest(title: questName, rank: rankStr, category: categoryStr, xpReward: xp, isHabit: categoryStr.lowercased() == "daily")
            modelContext.insert(q)
            return q
        }()
        
        let newTask = TaskItem(title: taskTitle)
        newTask.parentQuest = quest
        modelContext.insert(newTask)
        
        inputString = ""
        let generator = UIImpactFeedbackGenerator(style: .medium)
        generator.impactOccurred()
    }
}

// MARK: - Tasks View
struct TasksView: View {
    let tasks: [TaskItem]
    @Binding var sortMode: ContentView.SortMode
    var settings: UserSettings
    var fxSystem: ParticleSystem
    var motionManager: MotionManager
    
    var body: some View {
        VStack {
            HStack {
                Text("ACTIVE DIRECTIVES")
                    .font(.system(size: 14, weight: .semibold, design: .monospaced))
                    .foregroundColor(.gray)
                Spacer()
                Menu {
                    Button("Sort by Date") { sortMode = .date }
                    Button("Sort by Rank") { sortMode = .rank }
                    Button("Sort by Category") { sortMode = .category }
                } label: {
                    Image(systemName: "line.3.horizontal.decrease.circle")
                        .font(.title2)
                        .foregroundColor(.cyan)
                }
            }
            .padding(.horizontal)
            .padding(.top, 5)
            
            ScrollView {
                LazyVStack(spacing: 16) {
                    ForEach(tasks) { task in
                        TaskRow(task: task, settings: settings, fxSystem: fxSystem, motionManager: motionManager)
                    }
                }
                .padding()
            }
        }
    }
}

struct TaskRow: View {
    @Environment(\.modelContext) private var modelContext
    let task: TaskItem
    let settings: UserSettings
    let fxSystem: ParticleSystem
    let motionManager: MotionManager
    
    @State private var isStriking = false
    @State private var holdProgress: CGFloat = 0.0
    @State private var showEditSheet = false
    
    var body: some View {
        GeometryReader { geo in
            HStack {
                // Visual Circle Indicator for Hold to Complete
                ZStack {
                    Circle()
                        .stroke(task.isCompleted ? Color.pink : Color.cyan, lineWidth: 2)
                        .frame(width: 24, height: 24)
                        .shadow(color: task.isCompleted ? .clear : .cyan, radius: 4)
                    
                    Circle()
                        .fill(Color.pink)
                        .frame(width: 24, height: 24)
                        .scaleEffect(task.isCompleted ? 1.0 : holdProgress)
                        .opacity(task.isCompleted ? 1.0 : holdProgress)
                    
                    if task.isCompleted {
                        Image(systemName: "checkmark")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(.white)
                    }
                }
                .padding(.trailing, 8)
                
                VStack(alignment: .leading, spacing: 4) {
                    Text(task.title)
                        .font(.system(size: 16, weight: .medium, design: .monospaced))
                        .foregroundColor(task.isCompleted ? .gray : .white)
                        .strikethrough(isStriking || task.isCompleted, color: .pink)
                        .overlay(
                            GeometryReader { tGeo in
                                if isStriking {
                                    Rectangle()
                                        .fill(Color.cyan)
                                        .frame(height: 2)
                                        .shadow(color: .cyan, radius: 4)
                                        .transition(.scale(scale: 0, anchor: .leading))
                                }
                            }
                        )
                    
                    if let quest = task.parentQuest {
                        HStack(spacing: 8) {
                            Text("@\(quest.title)")
                                .foregroundColor(.pink)
                            Text("\(quest.rank)-Rank")
                                .foregroundColor(Color.yellow) // simpler for now
                            Text("\(quest.category) quest")
                                .foregroundColor(.cyan)
                        }
                        .font(.system(size: 10, design: .rounded))
                    }
                }
                Spacer()
            }
            .padding()
            .glassmorphic()
            // Tap to Edit Quick Action
            .onTapGesture {
                if !task.isCompleted {
                    showEditSheet = true
                }
            }
            // Long Press to Complete
            .onLongPressGesture(minimumDuration: 1.0, maximumDistance: 50) {
                // Ended successfully
                if !task.isCompleted {
                    completeTask(at: CGPoint(x: geo.frame(in: .global).midX, y: geo.frame(in: .global).midY))
                    withAnimation(.linear(duration: 0.1)) {
                        holdProgress = 0.0
                    }
                }
            } onPressingChanged: { inProgress in
                if !task.isCompleted {
                    withAnimation(.linear(duration: inProgress ? 1.0 : 0.2)) {
                        holdProgress = inProgress ? 1.0 : 0.0
                    }
                }
            }
        }
        .frame(height: 70)
//        .parallax(pitch: motionManager.pitch, roll: motionManager.roll)
        .sheet(isPresented: $showEditSheet) {
            TaskEditSheet(task: task)
        }
    }
    
    private func completeTask(at point: CGPoint) {
        guard !task.isCompleted else { return }
        
        let generator = UIImpactFeedbackGenerator(style: .heavy)
        generator.impactOccurred()
        
        withAnimation(.easeInOut(duration: 0.3)) {
            isStriking = true
        }
        
        let xpGained = Int(Double(task.parentQuest?.xpReward ?? 10) * 0.1)
        fxSystem.emit(at: point, xp: xpGained)
        settings.totalXP += xpGained
        
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            task.isCompleted = true
            task.completedAt = Date()
            try? modelContext.save()
        }
    }
}

// MARK: - Edit Task Sheet
struct TaskEditSheet: View {
    @Bindable var task: TaskItem
    @Environment(\.dismiss) var dismiss
    @Environment(\.modelContext) var modelContext
    @Query var quests: [Quest]
    
    var body: some View {
        NavigationStack {
            Form {
                Section("Task Edit") {
                    TextField("Title", text: $task.title)
                    Picker("Quest", selection: $task.parentQuest) {
                        Text("Unassigned").tag(nil as Quest?)
                        ForEach(quests) { quest in
                            Text(quest.title).tag(quest as Quest?)
                        }
                    }
                }
                
                Section {
                    Button(role: .destructive) {
                        modelContext.delete(task)
                        dismiss()
                    } label: {
                        Text("Delete Task")
                            .frame(maxWidth: .infinity, alignment: .center)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.clear)
            .navigationTitle("Edit Task")
            .navigationBarItems(trailing: Button("Done") {
                try? modelContext.save()
                dismiss()
            })
            .presentationBackground(.ultraThinMaterial)
        }
    }
}

// MARK: - Quests View
struct QuestsView: View {
    let quests: [Quest]
    let settings: UserSettings
    var fxSystem: ParticleSystem
    var motionManager: MotionManager
    
    var sortedQuests: [Quest] {
        quests.sorted {
            if $0.isCompleted == $1.isCompleted {
                return $0.createdAt > $1.createdAt
            }
            return !$0.isCompleted && $1.isCompleted
        }
    }
    
    var body: some View {
        VStack {
            HStack {
                Text("QUEST DASHBOARD")
                    .font(.system(size: 14, weight: .semibold, design: .monospaced))
                    .foregroundColor(.gray)
                Spacer()
                NavigationLink(destination: SettingsView(settings: settings)) {
                    Image(systemName: "gearshape.fill")
                        .foregroundColor(.pink)
                }
            }
            .padding(.horizontal)
            .padding(.top, 5)
            
            ScrollView {
                LazyVStack(spacing: 16) {
                    ForEach(sortedQuests) { quest in
                        QuestCard(quest: quest, motionManager: motionManager)
                    }
                }
                .padding()
            }
        }
    }
}

// MARK: - Quest Card
struct QuestCard: View {
    let quest: Quest
    let motionManager: MotionManager
    @State private var showDetailSheet = false
    
    var progress: Double {
        let total = quest.tasks.count
        if total == 0 { return 0 }
        let completed = quest.tasks.filter { $0.isCompleted }.count
        return Double(completed) / Double(total)
    }
    
    var progressText: String {
        let total = quest.tasks.count
        let completed = quest.tasks.filter { $0.isCompleted }.count
        return "\(completed)/\(total) Tasks"
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(quest.title)
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
                    .strikethrough(quest.isCompleted, color: .gray)
                Spacer()
                Text("\(quest.rank)-Rank")
                    .font(.system(size: 14, weight: .black, design: .monospaced))
                    .foregroundColor(rankColor(quest.rank))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(rankColor(quest.rank).opacity(0.2))
                    .cornerRadius(8)
            }
            
            HStack {
                Text("\(quest.category) quest")
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundColor(.cyan)
                Spacer()
                if quest.isHabit {
                    HStack(spacing: 4) {
                        Image(systemName: "flame.fill")
                            .foregroundColor(quest.streakCount >= 21 ? .cyan : .orange)
                            .shadow(color: quest.streakCount >= 21 ? .cyan : .orange, radius: 4)
                        Text("\(quest.streakCount)")
                            .font(.system(size: 14, weight: .bold, design: .monospaced))
                            .foregroundColor(.white)
                    }
                }
            }
            
            VStack(alignment: .trailing, spacing: 4) {
                Text(progressText)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundColor(.gray)
                
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.white.opacity(0.1))
                            .frame(height: 8)
                        Capsule()
                            .fill(LinearGradient(colors: [.cyan, .pink], startPoint: .leading, endPoint: .trailing))
                            .frame(width: max(0, geo.size.width * CGFloat(progress)), height: 8)
                            .shadow(color: .pink, radius: 4)
                    }
                }
                .frame(height: 8)
            }
        }
        .padding()
        .glassmorphic()
        .grayscale(quest.isCompleted ? 0.8 : 0.0)
        .opacity(quest.isCompleted ? 0.6 : 1.0)
//        .parallax(pitch: motionManager.pitch, roll: motionManager.roll)
        .onTapGesture {
            showDetailSheet = true
        }
        .sheet(isPresented: $showDetailSheet) {
            QuestDetailSheet(quest: quest)
        }
    }
    
    private func rankColor(_ rank: String) -> Color {
        switch rank.uppercased() {
        case "S": return .yellow
        case "A": return .orange
        case "B": return .green
        case "C": return .cyan
        case "D": return .gray
        default: return .white
        }
    }
}

// MARK: - Quest Detail Sheet
struct QuestDetailSheet: View {
    @Bindable var quest: Quest
    @Environment(\.dismiss) var dismiss
    @Environment(\.modelContext) var modelContext
    
    var activeTasks: [TaskItem] {
        quest.tasks.filter { !$0.isCompleted }
    }
    
    var completedTasks: [TaskItem] {
        quest.tasks.filter { $0.isCompleted }
    }
    
    var canTurnIn: Bool {
        !quest.isCompleted && !quest.tasks.isEmpty && activeTasks.isEmpty
    }
    
    var body: some View {
        NavigationStack {
            ZStack {
                LinearGradient(colors: [Color.purple.opacity(0.1), Color.cyan.opacity(0.05)], startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea()
                
                VStack {
                    List {
                        Section("Active Tasks") {
                            if activeTasks.isEmpty {
                                Text("No active tasks.")
                                    .foregroundColor(.gray)
                            } else {
                                ForEach(activeTasks) { task in
                                    Text(task.title)
                                        .swipeActions {
                                            Button(role: .destructive) {
                                                modelContext.delete(task)
                                            } label: {
                                                Label("Delete", systemImage: "trash")
                                            }
                                        }
                                }
                            }
                        }
                        .listRowBackground(Color.white.opacity(0.05))
                        
                        Section("Completed Tasks History") {
                            if completedTasks.isEmpty {
                                Text("No completed tasks yet.")
                                    .foregroundColor(.gray)
                            } else {
                                ForEach(completedTasks) { task in
                                    HStack {
                                        Text(task.title)
                                            .strikethrough()
                                            .foregroundColor(.gray)
                                        Spacer()
                                        Button {
                                            withAnimation {
                                                task.isCompleted = false
                                                task.completedAt = nil
                                            }
                                        } label: {
                                            Image(systemName: "arrow.uturn.backward.circle.fill")
                                                .foregroundColor(.cyan)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                    .swipeActions {
                                        Button(role: .destructive) {
                                            modelContext.delete(task)
                                        } label: {
                                            Label("Delete", systemImage: "trash")
                                        }
                                    }
                                }
                            }
                        }
                        .listRowBackground(Color.white.opacity(0.05))
                    }
                    .scrollContentBackground(.hidden)
                    .background(Color.clear)
                    
                    if canTurnIn {
                        Button(action: turnInQuest) {
                            Text("TURN IN QUEST")
                                .font(.system(size: 20, weight: .black, design: .monospaced))
                                .padding()
                                .frame(maxWidth: .infinity)
                                .background(LinearGradient(colors: [.pink, .purple], startPoint: .leading, endPoint: .trailing))
                                .foregroundColor(.white)
                                .cornerRadius(12)
                                .shadow(color: .pink, radius: 10)
                                .padding()
                        }
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
            }
            .navigationTitle(quest.title)
            .navigationBarItems(trailing: Button("Close") { dismiss() })
            .presentationBackground(.ultraThinMaterial)
        }
    }
    
    private func turnInQuest() {
        let generator = UIImpactFeedbackGenerator(style: .heavy)
        generator.impactOccurred()
        
        if quest.isHabit {
            quest.streakCount += 1
            quest.lastCompletedDate = Date()
            for t in quest.tasks {
                t.isCompleted = false
                t.completedAt = nil
            }
        } else {
            quest.isCompleted = true
        }
        
        let remainingXP = quest.xpReward - Int(Double(quest.xpReward) * 0.1 * Double(quest.tasks.count))
        let xpToAward = max(0, remainingXP)
        
        NotificationCenter.default.post(name: NSNotification.Name("TurnInQuest"), object: nil, userInfo: ["xp": xpToAward])
        
        try? modelContext.save()
        dismiss()
    }
}

// MARK: - Input View (Liquid Glass)
struct InputView: View {
    @Binding var text: String
    let onSubmit: () -> Void
    
    var body: some View {
        HStack {
            TextField("Add task...", text: $text)
                .font(.system(size: 16, design: .monospaced))
                .foregroundColor(.white)
                .accentColor(.pink)
                .onSubmit(onSubmit)
            
            Button(action: onSubmit) {
                Image(systemName: "arrow.up.circle.fill")
                    .font(.title2)
                    .foregroundColor(text.isEmpty ? .gray : .cyan)
                    .shadow(color: text.isEmpty ? .clear : .cyan, radius: 4)
            }
            .disabled(text.isEmpty)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(.ultraThinMaterial)
        .cornerRadius(25)
        .overlay(
            RoundedRectangle(cornerRadius: 25)
                .stroke(Color.cyan.opacity(0.8), lineWidth: 1.5)
                .shadow(color: .cyan, radius: 6)
        )
        .padding(.horizontal)
        .padding(.bottom, 16)
    }
}

// MARK: - Settings View
struct SettingsView: View {
    @Bindable var settings: UserSettings
    @Environment(\.presentationMode) var presentationMode
    
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.1, green: 0.0, blue: 0.2), Color(red: 0.2, green: 0.05, blue: 0.15)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
            
            VStack(alignment: .leading, spacing: 20) {
                Text("SYSTEM_SETTINGS")
                    .font(.system(size: 24, weight: .bold, design: .monospaced))
                    .foregroundColor(.cyan)
                    .shadow(color: .cyan, radius: 4)
                
                VStack(alignment: .leading, spacing: 10) {
                    Text("STREAK MODE")
                        .font(.headline)
                        .foregroundColor(.pink)
                    
                    Picker("Streak Mode", selection: $settings.streakModeRaw) {
                        Text("Forgiving").tag(StreakMode.forgiving.rawValue)
                        Text("Hardcore").tag(StreakMode.hardcore.rawValue)
                    }
                    .pickerStyle(.segmented)
                    .colorMultiply(.cyan)
                    
                    if settings.streakMode == .hardcore {
                        Text("⚠️ HARDCORE MODE ENGAGED. Recommended for true habit formation. Missing a day resets streak to 0.")
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundColor(.red)
                            .padding(.top, 4)
                    } else {
                        Text("Forgiving mode pauses streaks if a day is missed.")
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundColor(.gray)
                            .padding(.top, 4)
                    }
                }
                .padding()
                .glassmorphic()
                
                Spacer()
            }
            .padding()
        }
        .navigationBarHidden(true)
        .overlay(alignment: .topTrailing) {
            Button(action: { presentationMode.wrappedValue.dismiss() }) {
                Image(systemName: "xmark.circle.fill")
                    .font(.title)
                    .foregroundColor(.gray)
                    .padding()
            }
        }
    }
}
