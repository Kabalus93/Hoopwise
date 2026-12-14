import SwiftUI

// The Quick Peep's coach insights (moved here from the iPhone's
// StudentQuickPeepView.swift on 14 Dec 2026 so the Mac reads the same ones).

// MARK: - Student Insight Model

struct StudentInsight: Identifiable {
    let id = UUID()
    let title: String
    let titleChinese: String
    let description: String
    let descriptionChinese: String
    let icon: String
    let color: Color
    let priority: Int  // Higher = more important
}

// MARK: - Student Insight Engine

struct StudentInsightEngine {
    
    /// Generate insights about a student based on their stats, attendance, and other data
    static func generateInsights(
        student: Student,
        trainingStats: TrainingSessionStats,
        skills: SkillsEvaluation,
        attendanceRate: Double,
        recentAttendance: [AttendanceRecord],
        contract: Contract?,
        scoringRank: (rank: Int, of: Int)? = nil
    ) -> [StudentInsight] {
        var insights: [StudentInsight] = []
        
        // MARK: - Scoring Insights — against the GROUP (26 Nov 2026). They
        // were fixed numbers of points ("10 a game = one of the top
        // scorers", after a single game), which a 3-point game reached for
        // everyone and a 1-point game for nobody. Now: where the athlete
        // ranks among program-mates on baskets a game (SkillEvidence: three
        // games or more), and only in a group of four or more.
        if let scoring = scoringRank, scoring.of >= 4 {
            let ppg = String(format: "%.1f", trainingStats.ppg)
            if scoring.rank == 1 {
                insights.append(StudentInsight(
                    title: "Top Scorer",
                    titleChinese: "头号得分手",
                    description: "Leads the group's scoring (\(ppg) a game, 1st of \(scoring.of)). Consider giving them more ball-handling responsibility.",
                    descriptionChinese: "全组得分第一（场均 \(ppg) 分，\(scoring.of) 人中第 1）。可以考虑给予更多持球责任。",
                    icon: "flame.fill", color: .orange, priority: 10
                ))
            } else if scoring.rank == scoring.of {
                insights.append(StudentInsight(
                    title: "Needs Scoring Focus",
                    titleChinese: "需加强得分",
                    description: "Scores the least in the group (\(ppg) a game, \(scoring.of) of \(scoring.of)). Consider drills for shooting confidence.",
                    descriptionChinese: "全组得分最少（场均 \(ppg) 分，\(scoring.of) 人中第 \(scoring.of)）。建议增加投篮信心训练。",
                    icon: "target", color: .blue, priority: 6
                ))
            }
        }
        
        // MARK: - Playmaking Insights
        if trainingStats.hasStats && trainingStats.apg >= 3 {
            insights.append(StudentInsight(
                title: "Court Vision",
                titleChinese: "球场视野",
                description: "Strong playmaker with \(String(format: "%.1f", trainingStats.apg)) APG. Great at finding open teammates.",
                descriptionChinese: "出色的组织者，场均 \(String(format: "%.1f", trainingStats.apg)) 次助攻。善于发现空位队友。",
                icon: "eye.fill",
                color: .purple,
                priority: 8
            ))
        }
        
        // MARK: - Rebounding Insights
        if trainingStats.hasStats && trainingStats.rpg >= 5 {
            insights.append(StudentInsight(
                title: "Board Monster",
                titleChinese: "篮板怪兽",
                description: "Dominates the glass with \(String(format: "%.1f", trainingStats.rpg)) RPG. Great hustle and positioning.",
                descriptionChinese: "篮板统治者，场均 \(String(format: "%.1f", trainingStats.rpg)) 个篮板。拼抢积极，卡位出色。",
                icon: "arrow.up.arrow.down",
                color: .blue,
                priority: 8
            ))
        }
        
        // MARK: - Defense Insights
        if trainingStats.hasStats {
            let defensiveImpact = trainingStats.spg + trainingStats.bpg
            if defensiveImpact >= 3 {
                insights.append(StudentInsight(
                    title: "Defensive Anchor",
                    titleChinese: "防守核心",
                    description: "Elite defender with \(String(format: "%.1f", trainingStats.spg)) SPG and \(String(format: "%.1f", trainingStats.bpg)) BPG. Disrupts opponent's offense.",
                    descriptionChinese: "顶级防守者，场均 \(String(format: "%.1f", trainingStats.spg)) 抢断 + \(String(format: "%.1f", trainingStats.bpg)) 盖帽。干扰对手进攻。",
                    icon: "shield.fill",
                    color: .green,
                    priority: 9
                ))
            } else if trainingStats.spg >= 1.5 {
                insights.append(StudentInsight(
                    title: "Active Hands",
                    titleChinese: "积极拼抢",
                    description: "Quick hands with \(String(format: "%.1f", trainingStats.spg)) SPG. Good at reading passing lanes.",
                    descriptionChinese: "手快，场均 \(String(format: "%.1f", trainingStats.spg)) 抢断。善于判断传球路线。",
                    icon: "hand.raised.fill",
                    color: .teal,
                    priority: 6
                ))
            }
        }
        
        // MARK: - Attendance Insights
        if attendanceRate < 0.6 && recentAttendance.count >= 3 {
            insights.append(StudentInsight(
                title: "Attendance Concern",
                titleChinese: "出勤问题",
                description: "Only \(Int(attendanceRate * 100))% attendance rate. May be falling behind peers in skill development.",
                descriptionChinese: "出勤率仅 \(Int(attendanceRate * 100))%。可能在技能发展上落后于同龄人。",
                icon: "exclamationmark.triangle.fill",
                color: .red,
                priority: 10
            ))
        } else if attendanceRate >= 0.95 && recentAttendance.count >= 5 {
            insights.append(StudentInsight(
                title: "Perfect Attendance",
                titleChinese: "全勤模范",
                description: "Excellent commitment with \(Int(attendanceRate * 100))% attendance. Dedicated and reliable.",
                descriptionChinese: "出勤率 \(Int(attendanceRate * 100))%，表现出色。态度认真，值得信赖。",
                icon: "checkmark.seal.fill",
                color: .green,
                priority: 5
            ))
        }
        
        // Check for recent absences
        let recentAbsences = recentAttendance.prefix(3).filter { $0.status != .present }.count
        if recentAbsences >= 2 {
            insights.append(StudentInsight(
                title: "Recent Absences",
                titleChinese: "近期缺勤",
                description: "Missed \(recentAbsences) of last 3 sessions. Check in about any issues.",
                descriptionChinese: "最近3次课缺席\(recentAbsences)次。建议了解是否有问题。",
                icon: "person.fill.questionmark",
                color: .orange,
                priority: 8
            ))
        }
        
        // MARK: - Skills Insights — the eight octagon skills (26 Nov 2026).
        // They read the retired six-skill evaluation: an athlete rated today
        // was a flat 5 here, and an old evaluation spoke of "Rebounding" and
        // "Intangibles", which can no longer be seen or edited.
        let rated = DrillAttribute.allCases.compactMap { axis in skills.rating(axis).map { (axis, $0) } }
        if let avgSkill = skills.ratedAverage {
            if avgSkill >= 8 {
                insights.append(StudentInsight(
                    title: "All-Around Talent", titleChinese: "全能型选手",
                    description: "Rated \(String(format: "%.1f", avgSkill)) across \(rated.count) skills. Ready for harder challenges.",
                    descriptionChinese: "\(rated.count) 项技能平均 \(String(format: "%.1f", avgSkill))。可以尝试更高难度的训练。",
                    icon: "trophy.fill", color: .yellow, priority: 7
                ))
            } else if avgSkill >= 6 {
                insights.append(StudentInsight(
                    title: "Solid Foundation", titleChinese: "基础扎实",
                    description: "Good overall skills (\(String(format: "%.1f", avgSkill))/10). Focus on specific areas to level up.",
                    descriptionChinese: "整体技术良好 (\(String(format: "%.1f", avgSkill))/10)。专注特定领域可以更上一层楼。",
                    icon: "chart.line.uptrend.xyaxis", color: .blue, priority: 5
                ))
            }
            // The lowest and the highest rated skill (octagon order on a tie).
            if let weakest = rated.min(by: { $0.1 < $1.1 }), weakest.1 <= 4 {
                insights.append(StudentInsight(
                    title: "Focus Area: \(weakest.0.title(chinese: false))",
                    titleChinese: "重点提升: \(weakest.0.title(chinese: true))",
                    description: "Rated \(weakest.1)/10. Include targeted drills for improvement.",
                    descriptionChinese: "当前评分 \(weakest.1)/10。建议针对性训练。",
                    icon: "arrow.up.circle.fill", color: .blue, priority: 6
                ))
            }
            if let strongest = rated.max(by: { $0.1 < $1.1 }), strongest.1 >= 8 {
                insights.append(StudentInsight(
                    title: "Strength: \(strongest.0.title(chinese: false))",
                    titleChinese: "优势: \(strongest.0.title(chinese: true))",
                    description: "Rated \(strongest.1)/10. Can help teach teammates in this area.",
                    descriptionChinese: "评分 \(strongest.1)/10。可以帮助队友提升这方面能力。",
                    icon: "star.circle.fill", color: .green, priority: 5
                ))
            }
        }
        
        // MARK: - Contract Insights
        if let contract = contract {
            // The low line every contract screen uses (ContractStanding).
            let remaining = contract.remainingSessions ?? 0
            if remaining <= ContractStanding.lowRemaining && remaining > 0 {
                insights.append(StudentInsight(
                    title: "Balance Running Low",
                    titleChinese: "课时即将用完",
                    description: "Only \(remaining) \(remaining == 1 ? "session" : "sessions") left. Good time to discuss renewal.",
                    descriptionChinese: "仅剩 \(remaining) 节课。适合讨论续约。",
                    icon: "doc.text.fill",
                    color: .orange,
                    priority: 9
                ))
            }
        }
        
        // MARK: - Game Performance Insights
        if trainingStats.hasStats && trainingStats.gamesPlayed >= 5 {
            // Efficiency insight
            let totalStats = trainingStats.ppg + trainingStats.rpg + trainingStats.apg
            if totalStats >= 15 {
                insights.append(StudentInsight(
                    title: "High Impact Player", titleChinese: "高影响力球员",
                    description: "Contributing \(String(format: "%.1f", totalStats)) combined stats per game. Key player in any lineup.",
                    descriptionChinese: "场均贡献 \(String(format: "%.1f", totalStats)) 综合数据。任何阵容的核心球员。",
                    icon: "bolt.fill", color: .purple, priority: 7
                ))
            }
            
            // Double-double potential
            if (trainingStats.ppg >= 8 && trainingStats.rpg >= 8) || 
               (trainingStats.ppg >= 8 && trainingStats.apg >= 5) ||
               (trainingStats.rpg >= 8 && trainingStats.apg >= 5) {
                insights.append(StudentInsight(
                    title: "Double-Double Threat", titleChinese: "两双威胁",
                    description: "Consistently fills multiple stat categories. Versatile contributor.",
                    descriptionChinese: "稳定贡献多项数据。多面手球员。",
                    icon: "2.circle.fill", color: .indigo, priority: 6
                ))
            }
        }
        
        // MARK: - Improvement Trajectory
        if skills.isEvaluated, let lastEval = skills.lastEvaluatedDate {
            let daysSinceEval = Calendar.current.dateComponents([.day], from: lastEval, to: Date()).day ?? 0
            if daysSinceEval > 30 {
                insights.append(StudentInsight(
                    title: "Evaluation Due", titleChinese: "需要重新评估",
                    description: "Last evaluated \(daysSinceEval) days ago. Time for a skill reassessment.",
                    descriptionChinese: "\(daysSinceEval) 天前评估。是时候重新评估技能了。",
                    icon: "calendar.badge.exclamationmark", color: .orange, priority: 5
                ))
            }
        } else {
            insights.append(StudentInsight(
                title: "Initial Evaluation Needed", titleChinese: "需要初次评估",
                description: "No skill evaluation on record. Tap Evaluate to rate the eight skills.",
                descriptionChinese: "暂无技能评估记录。点击「评估」给八项技能打分。",
                icon: "plus.circle.fill", color: .blue, priority: 8
            ))
        }
        
        // Sort by priority and limit to top 4
        return insights.sorted { $0.priority > $1.priority }.prefix(4).map { $0 }
    }
}


extension StudentInsightEngine {
    /// Player of the session (25 Nov 2026: the pick was made on each
    /// session's Notes tab and read nowhere): how often, and when last.
    static func sessionPicks(for studentId: UUID, sessions: [SessionEvent]) -> [StudentInsight] {
        let picks = sessions
            .filter { $0.manOfTheMatchId == studentId && !SessionLifecycle.didNotHappen($0) }
            .sorted { $0.startTime > $1.startTime }
        guard let last = picks.first else { return [] }
        let day = last.startTime.formatted(date: .abbreviated, time: .omitted)
        return [StudentInsight(
            title: "Player of the Session ×\(picks.count)", titleChinese: "当堂最佳 ×\(picks.count)",
            description: picks.count == 1 ? "Picked once, on \(day). Worth telling the family."
                                          : "Picked \(picks.count) times, last on \(day). Worth telling the family.",
            descriptionChinese: "被选为当堂最佳 \(picks.count) 次，最近一次是 \(day)。值得告诉家长。",
            icon: "star.circle.fill", color: .yellow, priority: 6)]
    }

    /// How this player scores and who they play best with, from the games'
    /// basket logs (GameChemistry, 14 Nov 2026).
    static func chemistry(for studentId: UUID, sessions: [SessionEvent], excluding: Set<UUID>,
                          name: (UUID) -> String) -> [StudentInsight] {
        let me = GameChemistry.player(studentId, sessions: sessions, excluding: excluding)
        return GameChemistry.readings(for: me).map { reading in
            switch reading {
            case .finisher(let a, let of):
                return StudentInsight(title: "Finisher", titleChinese: "终结者",
                    description: "\(a) of \(of) baskets came off a teammate's pass — scores best when found. Work on getting open and finishing off the catch.",
                    descriptionChinese: "\(of) 个进球里有 \(a) 个来自队友传球——被队友找到时最能得分。多练摆脱接球和接球后终结。",
                    icon: "arrow.down.right.circle.fill", color: .teal, priority: 7)
            case .creator(let own, let of):
                return StudentInsight(title: "Creates Own Shot", titleChinese: "自己创造投篮",
                    description: "\(own) of \(of) baskets were self-created. A shot creator — next, teach finding the open teammate when help comes.",
                    descriptionChinese: "\(of) 个进球里有 \(own) 个是自己创造的。能自己得分——下一步练习在对方协防时找到空位队友。",
                    icon: "bolt.circle.fill", color: .orange, priority: 7)
            case .feeds(let player, let count, let of):
                return StudentInsight(title: "Looks for \(name(player))", titleChinese: "最常找 \(name(player))",
                    description: "\(count) of \(of) assists went to \(name(player)). A real connection — or a habit: check the whole floor is being read.",
                    descriptionChinese: "\(of) 次助攻里有 \(count) 次传给 \(name(player))。配合默契——也可能是习惯：留意是否看到了全场。",
                    icon: "arrow.triangle.branch", color: .blue, priority: 6)
            case .fedBy(let player, let count, let of):
                return StudentInsight(title: "Fed by \(name(player))", titleChinese: "\(name(player)) 最常喂球",
                    description: "\(count) of \(of) assisted baskets came from \(name(player)). Keep them on the floor together.",
                    descriptionChinese: "\(of) 个助攻得分里有 \(count) 个来自 \(name(player))。让他们多一起上场。",
                    icon: "person.2.fill", color: .indigo, priority: 6)
            }
        }
    }
}
