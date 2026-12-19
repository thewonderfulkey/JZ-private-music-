import XCTest
@testable import JZCore

final class CarAudioRulesTests: XCTestCase {
    private let carRoutes: [AudioRoute] = [.carAudio, .bluetooth]
    private let nonCarRoutes: [AudioRoute] = [
        .builtInSpeaker, .headphones, .usbAudio, .airplay, .unknown,
    ]

    private func track(_ index: Int) -> DisplayedTrack {
        DisplayedTrack(id: TrackID(platform: "qq", raw: "car-\(index)"),
                       title: "测试歌曲\(index)", artists: ["测试歌手"], album: "测试专辑",
                       duration: 200, coverURL: nil, platform: .qq)
    }

    private func tracks(_ count: Int) -> [DisplayedTrack] {
        (0..<count).map(track)
    }

    /// 固定时间的测试快照（不调用 Date()；savedAt 只用于构造）。
    private func snapshot(tracks: [DisplayedTrack]? = nil,
                          index: Int = 0,
                          position: TimeInterval = 30,
                          duration: TimeInterval = 200,
                          completedNaturally: Bool = false) -> PlaybackSnapshot {
        PlaybackSnapshot(items: tracks ?? self.tracks(2),
                         origin: .chart,
                         index: index,
                         position: position,
                         duration: duration,
                         mode: .repeatAll,
                         savedAt: Date(timeIntervalSince1970: 0),
                         completedNaturally: completedNaturally)
    }

    // MARK: - 路由矩阵（K6：只车机/蓝牙触发）

    func testOnlyCarAndBluetoothAreCarLike() {
        for route in carRoutes {
            XCTAssertTrue(route.isCarLike, "\(route) 应算车里")
        }
        for route in nonCarRoutes {
            XCTAssertFalse(route.isCarLike, "\(route) 不应算车里")
        }
    }

    func testCarAndBluetoothTriggerHotFallbackWhenNothingToResume() {
        for route in carRoutes {
            let action = CarAudioRules.action(enabled: true, phase: .idle, hasCurrentTrack: false,
                                              route: route, snapshot: nil)
            XCTAssertEqual(action, .playHot, "\(route) 接入且无当前曲/快照应走热门兜底")
        }
    }

    func testUSBAndOtherRoutesNeverTrigger() {
        let validSnapshot = snapshot()
        for route in nonCarRoutes {
            let states: [(PlaybackPhase, Bool, PlaybackSnapshot?)] = [
                (.idle, false, nil),
                (.idle, false, validSnapshot),
                (.paused, true, nil),
                (.paused, true, validSnapshot),
                (.failed(.noSource), false, validSnapshot),
                (.playing, true, validSnapshot),
            ]
            for (phase, hasCurrentTrack, snap) in states {
                let action = CarAudioRules.action(enabled: true, phase: phase,
                                                  hasCurrentTrack: hasCurrentTrack,
                                                  route: route, snapshot: snap)
                XCTAssertEqual(action, .none, "\(route) 不应触发车机自动播放（phase=\(phase)）")
            }
        }
    }

    // MARK: - 开关

    func testDisabledSwitchNeverTriggersEvenWhenCarReady() {
        let validSnapshot = snapshot()
        for route in carRoutes {
            let states: [(PlaybackPhase, Bool, PlaybackSnapshot?)] = [
                (.idle, false, nil),
                (.idle, false, validSnapshot),
                (.paused, true, nil),
                (.failed(.httpStatus(503)), true, validSnapshot),
                (.playing, true, validSnapshot),
            ]
            for (phase, hasCurrentTrack, snap) in states {
                let action = CarAudioRules.action(enabled: false, phase: phase,
                                                  hasCurrentTrack: hasCurrentTrack,
                                                  route: route, snapshot: snap)
                XCTAssertEqual(action, .none, "开关关闭时任何状态都不能触发（route=\(route)）")
            }
        }
    }

    // MARK: - 活跃阶段不打断

    func testActivePhasesNeverInterruptPlayingOrResolving() {
        let activePhases: [PlaybackPhase] = [.resolving, .loading, .playing]
        for phase in activePhases {
            XCTAssertTrue(phase.isActive, "\(phase) 应属于 isActive（复用既有属性）")
            let validSnapshot = snapshot()
            let snapshots: [PlaybackSnapshot?] = [nil, validSnapshot]
            for route in carRoutes {
                for hasCurrentTrack in [false, true] {
                    for snap in snapshots {
                        let action = CarAudioRules.action(enabled: true, phase: phase,
                                                          hasCurrentTrack: hasCurrentTrack,
                                                          route: route, snapshot: snap)
                        XCTAssertEqual(action, .none,
                                       "活跃阶段不能动作（phase=\(phase), current=\(hasCurrentTrack), route=\(route)）")
                    }
                }
            }
        }
        for phase in [PlaybackPhase.idle, .paused, .failed(.noSource)] {
            XCTAssertFalse(phase.isActive, "\(phase) 不应属于 isActive")
        }
    }

    // MARK: - 当前曲优先

    func testPausedOrFailedCurrentTrackPlaysCurrent() {
        let validSnapshot = snapshot()
        let snapshots: [PlaybackSnapshot?] = [nil, validSnapshot]
        let phases: [PlaybackPhase] = [.paused, .failed(.noSource), .failed(.httpStatus(503)),
                                       .failed(.timeout)]
        for phase in phases {
            for route in carRoutes {
                for snap in snapshots {
                    let action = CarAudioRules.action(enabled: true, phase: phase,
                                                      hasCurrentTrack: true,
                                                      route: route, snapshot: snap)
                    XCTAssertEqual(action, .playCurrent,
                                   "已有当前曲应续播/重试当前曲（phase=\(phase), route=\(route)）")
                }
            }
        }
        // 当前曲优先于快照：即使快照可续，也不走 restore。
        let action = CarAudioRules.action(enabled: true, phase: .paused, hasCurrentTrack: true,
                                          route: .carAudio, snapshot: validSnapshot)
        XCTAssertEqual(action, .playCurrent)
    }

    func testIdleWithCurrentTrackStillPlaysCurrent() {
        for route in carRoutes {
            let action = CarAudioRules.action(enabled: true, phase: .idle, hasCurrentTrack: true,
                                              route: route, snapshot: nil)
            XCTAssertEqual(action, .playCurrent)
        }
    }

    // MARK: - 快照恢复

    func testValidSnapshotRestoresWhenNoCurrentTrackAndNotActive() {
        let validSnapshot = snapshot(tracks: tracks(3), index: 1, position: 30, duration: 200)
        for phase in [PlaybackPhase.idle, .paused, .failed(.timeout)] {
            for route in carRoutes {
                let action = CarAudioRules.action(enabled: true, phase: phase,
                                                  hasCurrentTrack: false,
                                                  route: route, snapshot: validSnapshot)
                XCTAssertEqual(action, .restore(validSnapshot),
                               "无当前曲且快照可续应恢复快照（phase=\(phase), route=\(route)）")
            }
        }
    }

    func testNoSnapshotOrInvalidSnapshotFallsBackToHot() {
        let invalidSnapshots: [PlaybackSnapshot?] = [
            nil,
            snapshot(tracks: [], index: 0),                          // 空 items
            snapshot(tracks: tracks(2), index: -1),                  // index < 0
            snapshot(tracks: tracks(2), index: 2),                   // index == count
            snapshot(tracks: tracks(2), index: 9),                   // index > count
            snapshot(position: 2.99, duration: 11.0),                // 播过不足 3s
            snapshot(position: 3.0, duration: 10.99),                // 离结尾不足 8s
            snapshot(position: 30, duration: 200, completedNaturally: true), // 上轮自然播完
            snapshot(position: 0, duration: 0),                      // 时长为 0
        ]
        for (offset, snap) in invalidSnapshots.enumerated() {
            for route in carRoutes {
                let action = CarAudioRules.action(enabled: true, phase: .idle,
                                                  hasCurrentTrack: false,
                                                  route: route, snapshot: snap)
                XCTAssertEqual(action, .playHot, "无效快照 #\(offset) 应回落热门兜底")
            }
        }
    }

    // MARK: - canResume 三条件与边界（复用 3s / 8s 现有阈值）

    func testResumeBoundariesReusePlaybackPolicies() {
        XCTAssertEqual(PlaybackPolicies.resumeMinPositionSeconds, 3, "既有阈值：至少播过 3s")
        XCTAssertEqual(PlaybackPolicies.resumeMinRemainingSeconds, 8, "既有阈值：离结尾至少 8s")
        let minPosition = PlaybackPolicies.resumeMinPositionSeconds
        let minRemaining = PlaybackPolicies.resumeMinRemainingSeconds

        // 2.99s → 不可续；3.0s → 可续（剩余 8.0s 刚好达标）。
        XCTAssertFalse(CarAudioRules.canResume(snapshot(position: minPosition - 0.01,
                                                        duration: minPosition + minRemaining)))
        XCTAssertTrue(CarAudioRules.canResume(snapshot(position: minPosition,
                                                       duration: minPosition + minRemaining)))

        // 剩余 7.99s → 不可续；8.0s → 可续。
        XCTAssertFalse(CarAudioRules.canResume(snapshot(position: minPosition,
                                                        duration: minPosition + minRemaining - 0.01)))
        XCTAssertTrue(CarAudioRules.canResume(snapshot(position: minPosition,
                                                       duration: minPosition + minRemaining)))
        XCTAssertTrue(CarAudioRules.canResume(snapshot(position: minPosition + 5,
                                                       duration: minPosition + minRemaining + 5)))
        // 常规值。
        XCTAssertTrue(CarAudioRules.canResume(snapshot(position: 30, duration: 200)))
        // 时长恰等于位置（剩余 0）或时长为 0 → 不可续。
        XCTAssertFalse(CarAudioRules.canResume(snapshot(position: minPosition, duration: minPosition)))
        XCTAssertFalse(CarAudioRules.canResume(snapshot(position: 0, duration: 0)))
    }

    func testActionHonorsPositionAndRemainingBoundaries() {
        let minPosition = PlaybackPolicies.resumeMinPositionSeconds
        let minRemaining = PlaybackPolicies.resumeMinRemainingSeconds

        let tooShort = snapshot(position: minPosition - 0.01, duration: 200)
        let barelyPlayed = snapshot(position: minPosition, duration: 200)
        let almostDone = snapshot(position: minPosition,
                                  duration: minPosition + minRemaining - 0.01)
        let enoughLeft = snapshot(position: minPosition,
                                  duration: minPosition + minRemaining)

        XCTAssertEqual(CarAudioRules.action(enabled: true, phase: .idle, hasCurrentTrack: false,
                                            route: .carAudio, snapshot: tooShort), .playHot)
        XCTAssertEqual(CarAudioRules.action(enabled: true, phase: .idle, hasCurrentTrack: false,
                                            route: .carAudio, snapshot: barelyPlayed),
                       .restore(barelyPlayed))
        XCTAssertEqual(CarAudioRules.action(enabled: true, phase: .idle, hasCurrentTrack: false,
                                            route: .carAudio, snapshot: almostDone), .playHot)
        XCTAssertEqual(CarAudioRules.action(enabled: true, phase: .idle, hasCurrentTrack: false,
                                            route: .bluetooth, snapshot: enoughLeft),
                       .restore(enoughLeft))
    }

    func testCompletedNaturallyBlocksResume() {
        let completed = snapshot(position: 30, duration: 200, completedNaturally: true)
        XCTAssertFalse(CarAudioRules.canResume(completed), "上轮自然播完不应恢复")
        XCTAssertEqual(CarAudioRules.action(enabled: true, phase: .idle, hasCurrentTrack: false,
                                            route: .carAudio, snapshot: completed),
                       .playHot, "自然播完应走热门兜底")
        // 即使位置/剩余都满足，自然播完仍然不可续。
        let completedAtEdge = snapshot(position: 3.0, duration: 11.0, completedNaturally: true)
        XCTAssertFalse(CarAudioRules.canResume(completedAtEdge))
        XCTAssertEqual(CarAudioRules.action(enabled: true, phase: .paused, hasCurrentTrack: false,
                                            route: .bluetooth, snapshot: completedAtEdge),
                       .playHot)
    }

    func testQueueValidationForResume() {
        let two = tracks(2)
        let three = tracks(3)
        let one = tracks(1)

        XCTAssertFalse(CarAudioRules.canResume(snapshot(tracks: [], index: 0)),
                       "空 items 不可续")
        XCTAssertFalse(CarAudioRules.canResume(snapshot(tracks: two, index: -1)),
                       "负 index 不可续")
        XCTAssertFalse(CarAudioRules.canResume(snapshot(tracks: two, index: 2)),
                       "index == count 不可续")
        XCTAssertFalse(CarAudioRules.canResume(snapshot(tracks: two, index: 99)),
                       "越界 index 不可续")
        XCTAssertTrue(CarAudioRules.canResume(snapshot(tracks: two, index: 0)))
        XCTAssertTrue(CarAudioRules.canResume(snapshot(tracks: two, index: 1)),
                      "最后一个合法下标可续")
        XCTAssertTrue(CarAudioRules.canResume(snapshot(tracks: three, index: 2)))
        XCTAssertTrue(CarAudioRules.canResume(snapshot(tracks: one, index: 0)),
                      "单曲队列 index 0 可续")

        for bad in [snapshot(tracks: [], index: 0),
                    snapshot(tracks: two, index: -1),
                    snapshot(tracks: two, index: 2)] {
            let action = CarAudioRules.action(enabled: true, phase: .idle,
                                              hasCurrentTrack: false,
                                              route: .carAudio, snapshot: bad)
            XCTAssertEqual(action, .playHot, "坏队列快照应回落热门兜底")
        }
    }

    func testCanResumeMatchesPlaybackRestoreRulesExactly() {
        let positions: [TimeInterval] = [0, 2.99, 3.0, 10, 30]
        let durations: [TimeInterval] = [0, 2.99, 3.0, 10.99, 11.0, 200]
        let completedValues = [false, true]
        for position in positions {
            for duration in durations {
                for completed in completedValues {
                    let snap = snapshot(tracks: tracks(2), index: 0,
                                        position: position, duration: duration,
                                        completedNaturally: completed)
                    let expected = PlaybackRestoreRules.shouldResume(
                        position: position, duration: duration,
                        completedNaturally: completed)
                    XCTAssertEqual(CarAudioRules.canResume(snap), expected,
                                   "canResume 必须复用 PlaybackRestoreRules（pos=\(position), dur=\(duration), done=\(completed)）")
                }
            }
        }
    }

    // MARK: - 决策顺序

    func testActionOrderingSwitchThenActiveThenCurrentThenRestoreThenHot() {
        let valid = snapshot(tracks: tracks(3), index: 1, position: 30, duration: 200)

        // 1 开关关 → none（优先级最高）
        XCTAssertEqual(CarAudioRules.action(enabled: false, phase: .idle, hasCurrentTrack: false,
                                            route: .carAudio, snapshot: valid), .none)
        // 2 活跃阶段 → none（即使有当前曲/快照）
        XCTAssertEqual(CarAudioRules.action(enabled: true, phase: .loading, hasCurrentTrack: true,
                                            route: .carAudio, snapshot: valid), .none)
        // 3 当前曲 → playCurrent（优先于快照恢复）
        XCTAssertEqual(CarAudioRules.action(enabled: true, phase: .paused, hasCurrentTrack: true,
                                            route: .carAudio, snapshot: valid), .playCurrent)
        // 4 快照可续 → restore
        XCTAssertEqual(CarAudioRules.action(enabled: true, phase: .paused, hasCurrentTrack: false,
                                            route: .carAudio, snapshot: valid), .restore(valid))
        // 5 其余 → playHot
        XCTAssertEqual(CarAudioRules.action(enabled: true, phase: .failed(.noSource),
                                            hasCurrentTrack: false,
                                            route: .bluetooth, snapshot: nil), .playHot)
        // 非车里永远 none；开关关永远 none，与状态无关。
        XCTAssertEqual(CarAudioRules.action(enabled: true, phase: .idle, hasCurrentTrack: false,
                                            route: .headphones, snapshot: valid), .none)
        XCTAssertEqual(CarAudioRules.action(enabled: false, phase: .idle, hasCurrentTrack: false,
                                            route: .bluetooth, snapshot: valid), .none)
    }
}
