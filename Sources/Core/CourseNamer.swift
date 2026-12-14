import Foundation

enum CourseNamer {
    static func refine(prefs: inout AppPreferences, courses: [Course], assignments: inout [Assignment]) async {
        guard prefs.llmEnabled else { return }
        var cache = prefs.courseMap

        var cands: [String] = []
        var seen = Set<String>()
        for c in courses {
            let n = c.name.trimmingCharacters(in: .whitespacesAndNewlines)
            if !n.isEmpty && seen.insert(n).inserted {
                cands.append(n)
            }
        }
        for a in assignments {
            let n = a.courseName.trimmingCharacters(in: .whitespacesAndNewlines)
            if !n.isEmpty && seen.insert(n).inserted {
                cands.append(n)
            }
        }
        guard !cands.isEmpty else { return }

        var hints: [String] = []
        for n in cands {
            var group: [String] = []
            for a in assignments where a.courseName.trimmingCharacters(in: .whitespacesAndNewlines) == n {
                let nm = a.name.trimmingCharacters(in: .whitespacesAndNewlines)
                if !nm.isEmpty {
                    group.append(nm)
                    if group.count >= 6 { break }
                }
            }
            hints.append(group.joined(separator: "、"))
        }

        var ask: [String] = []
        var askHints: [String] = []
        for i in 0..<cands.count {
            let c = cands[i]
            if cache[c] != nil { continue }
            let h = hints[i].trimmingCharacters(in: .whitespacesAndNewlines)
            if h.isEmpty || ChaoxingClient.looksLikeCourse(c) { continue }
            ask.append(c)
            askHints.append(h)
        }

        if !ask.isEmpty {
            let got = await Summarizer.identifyCourses(prefs, candidates: ask, hints: askHints)
            if !got.isEmpty {
                for (k, v) in got { cache[k] = v }
                prefs.courseMap = cache
                LogStore.shared.i("course llm: asked \(ask.count) got \(got.count)")
            } else {
                LogStore.shared.w("course llm: no answer, keep page names")
            }
        }

        for i in assignments.indices {
            let k = assignments[i].courseName.trimmingCharacters(in: .whitespacesAndNewlines)
            if let hit = cache[k], !hit.isEmpty {
                assignments[i].courseName = hit
            }
        }
    }
}
