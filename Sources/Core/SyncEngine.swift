import Foundation
import WidgetKit

enum SyncEngine {
    private static let freshMs: Int64 = 7 * 24 * 3600 * 1000
    private static let llmMaxPerSync = 15

    static func run(
        prefs: inout AppPreferences,
        onProgress: @escaping @Sendable (String, Int) async -> Void
    ) async -> SyncResult {
        var res = SyncResult()
        let t0 = Parse.nowMs()

        guard prefs.isLoggedIn else {
            res.needsLogin = true
            res.message = "未登录学习通"
            return res
        }

        var client = ChaoxingClient(cookie: prefs.cookie)
        client.gentle = prefs.gentleMode
        var raw = await client.fetchAll(prefs: &prefs, onProgress: onProgress)
        if raw.isEmpty && client.riskBlocked {
            LogStore.shared.w("risk on first pass, retry once with clean cookie")
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            client = ChaoxingClient(cookie: prefs.cookie)
            client.gentle = prefs.gentleMode
            raw = await client.fetchAll(prefs: &prefs, onProgress: onProgress)
        }

        LogStore.shared.i("raw assignments: \(raw.count)")
        if raw.isEmpty {
            res.riskBlocked = client.riskBlocked
            res.message = client.riskBlocked
                ? "学习通拦了请求（风控验证码），已停手。请点右上角「🛡 去验证」过一次验证后再回来同步。"
                : "没抓到作业（可能登录态过期，或学习通接口波动）"
            finish(prefs: &prefs, result: res, t0: t0)
            return res
        }

        ChaoxingClient.dedupeAssignments(&raw)
        let now = Parse.nowMs()
        var submitted: [Assignment] = []
        var expired: [Assignment] = []
        var candidates: [Assignment] = []
        var done = 0
        var autoCleared = 0
        var old = 0
        var noDl = 0
        var detCount = 0
        var sumCount = 0

        for idx in raw.indices {
            var a = raw[idx]
            fillFromCache(&a, cache: prefs.itemCache)
            if a.isSubmittedOnChaoxing {
                submitted.append(a)
                done += 1
                if await CalendarSyncer.completeSynced(prefs: &prefs, assignment: a) {
                    autoCleared += 1
                }
            } else if a.isExpiredOnChaoxing {
                expired.append(a)
                old += 1
                await CalendarSyncer.removeExpiredOrStale(prefs: &prefs, assignment: a)
            } else {
                candidates.append(a)
            }
        }

        var keep: [Assignment] = []
        for idx in candidates.indices {
            if client.riskBlocked { break }
            var a = candidates[idx]
            if a.status == "通知" {
                if matchesAny(a, in: submitted) {
                    done += 1
                    if await CalendarSyncer.completeSynced(prefs: &prefs, assignment: a) {
                        autoCleared += 1
                    }
                    continue
                }
                if matchesAny(a, in: expired) {
                    old += 1
                    await CalendarSyncer.removeExpiredOrStale(prefs: &prefs, assignment: a)
                    continue
                }
            }

            let key = CalendarSyncer.keyOf(a)
            if StatsManager.hasKey(prefs, key: key) {
                done += 1
                await CalendarSyncer.markDone(prefs: &prefs, key: key)
                continue
            }

            if a.deadlineMs <= 0 || a.detail.isEmpty {
                let fresh = isFresh(prefs.itemCache[key], now: now)
                if prefs.fetchDetail && !fresh && !a.url.isEmpty {
                    await onProgress("打开作业详情 \(idx + 1)/\(candidates.count)：\(a.titlePart)", 30 + (idx + 1) * 30 / max(1, candidates.count))
                    _ = await client.detail(&a)
                    detCount += 1
                    cachePut(&prefs.itemCache, assignment: a, now: now)
                    try? await Task.sleep(nanoseconds: 300_000_000)
                }
            }

            guard a.deadlineMs > 0 else {
                noDl += 1
                continue
            }
            if a.deadlineMs < now - 24 * 3600 * 1000 {
                old += 1
                await CalendarSyncer.removeExpiredOrStale(prefs: &prefs, assignment: a)
                continue
            }

            fillFromCache(&a, cache: prefs.itemCache)
            if prefs.llmEnabled && sumCount < llmMaxPerSync && a.summary.isEmpty && a.detail.count > 60 {
                await onProgress("总结作业 \(sumCount + 1)：\(a.titlePart)", 62)
                let summary = await Summarizer.summarize(prefs, assignment: a)
                if !summary.isEmpty {
                    a.summary = summary
                    sumCount += 1
                    cachePut(&prefs.itemCache, assignment: a, now: now)
                }
            }
            keep.append(a)
        }

        ChaoxingClient.dedupeAssignments(&keep)
        await onProgress("\(prefs.writeCalendar ? "写入系统日历" : "刷新待办") \(keep.count) 条…", 68)
        let calRes = await CalendarSyncer.sync(
            assignments: keep,
            prefs: &prefs,
            writeToSystemCalendar: prefs.writeCalendar,
            cleanFullSync: !client.riskBlocked,
            source: client.source,
            fetchedCourseIds: client.fetchedCourseIds
        ) { msg in
            await onProgress(msg, 82)
        }

        res.foundCount = keep.count
        res.createdCount = calRes.createdCount
        res.updatedCount = calRes.updatedCount
        res.failedCount = calRes.failedCount
        res.autoCompletedCount = autoCleared
        res.riskBlocked = client.riskBlocked

        var parts = ["作业 \(keep.count) 条"]
        if prefs.writeCalendar {
            parts.append("日历新建 \(calRes.createdCount) / 更新 \(calRes.updatedCount)")
        }
        if autoCleared > 0 {
            parts.append("自动划掉已交 \(autoCleared) 条（已提升评分）")
        }
        if done > 0 || old > 0 {
            parts.append("跳过 已交\(done)/过期\(old)")
        }
        if noDl > 0 { parts.append("\(noDl) 条未写截止") }
        if detCount > 0 { parts.append("详情 \(detCount) 条") }
        if sumCount > 0 { parts.append("AI摘要 \(sumCount) 条") }
        parts.append(client.source == "app" ? "App接口" : "网页接口")
        parts.append("\((Parse.nowMs() - t0) / 1000)s")
        var msg = parts.joined(separator: " · ")
        if client.riskBlocked { msg += "\n⚠ \(client.riskNote)" }
        res.message = msg

        trimCache(&prefs.itemCache, now: now)

        // Refresh widget cheer line if possible
        if let nearest = upcomingItems(from: prefs.syncMap).first {
            let cheer = await Summarizer.cheerForWidget(
                prefs,
                course: nearest.course,
                name: nearest.effectiveDisplayName,
                deadlineMs: nearest.deadlineMs
            )
            if !cheer.isEmpty { prefs.widgetCheer = cheer }
        }
        finish(prefs: &prefs, result: res, t0: t0)
        return res
    }

    static func pushWidgetSnapshot(prefs: AppPreferences) {
        let stats = StatsManager.summary(from: prefs.history)
        let upcoming = upcomingItems(from: prefs.syncMap)
        let top2 = upcoming.prefix(2).map { item in
            WidgetAssignmentItem(
                key: item.key,
                course: item.course,
                title: item.effectiveDisplayName,
                deadlineMs: item.deadlineMs,
                plannedMs: item.plannedMs,
                status: item.status
            )
        }
        let nearestDl = upcoming.first?.deadlineMs ?? 0
        let cheer = prefs.widgetCheer.isEmpty
            ? StatsManager.localCheer(prefs: prefs, nearestDeadlineMs: nearestDl)
            : prefs.widgetCheer
        let snap = WidgetSnapshot(
            items: top2,
            totalCount: upcoming.count,
            streakDays: stats.streakDays,
            grade: stats.grade,
            cheer: cheer,
            updatedMs: Parse.nowMs()
        )
        SharedStorage.saveSnapshot(snap)
        WidgetCenter.shared.reloadAllTimelines()
    }

    private static func upcomingItems(from map: [String: SyncEntry]) -> [SyncEntry] {
        let now = Parse.nowMs()
        return map.values
            .filter { $0.deadlineMs == 0 || $0.deadlineMs >= now - 3_600_000 }
            .sorted { a, b in
                let da = a.deadlineMs > 0 ? a.deadlineMs : Int64.max
                let db = b.deadlineMs > 0 ? b.deadlineMs : Int64.max
                return da < db
            }
    }

    private static func finish(prefs: inout AppPreferences, result: SyncResult, t0: Int64) {
        prefs.lastSyncAtMs = Parse.nowMs()
        prefs.lastStatus = result.message
        pushWidgetSnapshot(prefs: prefs)
        LogStore.shared.i("sync finished in \(Parse.nowMs() - t0)ms: \(result.message)")
    }

    private static func isFresh(_ cached: CachedDetail?, now: Int64) -> Bool {
        guard let cached, cached.updatedMs > 0 else { return false }
        return now - cached.updatedMs < freshMs && !cached.detail.isEmpty
    }

    private static func fillFromCache(_ a: inout Assignment, cache: [String: CachedDetail]) {
        guard let c = cache[CalendarSyncer.keyOf(a)] else { return }
        if a.deadlineMs <= 0 && c.deadlineMs > 0 { a.deadlineMs = c.deadlineMs }
        if a.startMs <= 0 && c.startMs > 0 { a.startMs = c.startMs }
        if a.detail.isEmpty && !c.detail.isEmpty { a.detail = c.detail }
        if a.summary.isEmpty && !c.summary.isEmpty && !Parse.looksLikeNoise(c.summary) {
            a.summary = c.summary
        }
    }

    private static func cachePut(_ cache: inout [String: CachedDetail], assignment: Assignment, now: Int64) {
        let k = CalendarSyncer.keyOf(assignment)
        let det = assignment.detail.count > 4000 ? String(assignment.detail.prefix(4000)) : assignment.detail
        let sum = assignment.summary.count > 1500 ? String(assignment.summary.prefix(1500)) : assignment.summary
        cache[k] = CachedDetail(
            startMs: assignment.startMs,
            deadlineMs: assignment.deadlineMs,
            updatedMs: now,
            detail: det,
            summary: sum
        )
    }

    private static func matchesAny(_ target: Assignment, in list: [Assignment]) -> Bool {
        for other in list {
            if ChaoxingClient.sameAssignment(target, other) {
                return true
            }
            if target.deadlineMs > 0 && other.deadlineMs > 0 && abs(target.deadlineMs - other.deadlineMs) <= 120_000 {
                let ca = Parse.oneLine(target.courseName)
                let cb = Parse.oneLine(other.courseName)
                if ca.isEmpty || cb.isEmpty || ca == cb
                    || ChaoxingClient.courseNameScore(ca, seg: nil) < 0
                    || ChaoxingClient.courseNameScore(cb, seg: nil) < 0 {
                    return true
                }
            }
        }
        return false
    }

    private static func trimCache(_ cache: inout [String: CachedDetail], now: Int64) {
        let maxAge: Int64 = 90 * 24 * 3600 * 1000
        cache = cache.filter { _, v in now - v.updatedMs < maxAge }
    }
}
