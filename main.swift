import Cocoa
import IOKit

func run(_ path: String, _ args: [String]) -> (ok: Bool, out: String) {
    let p = Process()
    let pipe = Pipe()
    p.executableURL = URL(fileURLWithPath: path)
    p.arguments = args
    p.standardOutput = pipe
    p.standardError = pipe
    do { try p.run() } catch { return (false, "\(error)") }
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    p.waitUntilExit()
    return (p.terminationStatus == 0, String(decoding: data, as: UTF8.self))
}

// 절전모드 방지 여부. 정책서 §2: 앱 변수가 아니라 시스템 값이 진실의 원천
// pmset이 보여주는 것과 같은 커널 값(IOPMrootDomain의 SleepDisabled)을 프로그램 실행 없이 직접 읽음
enum Power {
    static let root = IOServiceGetMatchingService(0, IOServiceMatching("IOPMrootDomain"))
}
func sleepDisabled() -> Bool {
    let v = IORegistryEntryCreateCFProperty(Power.root, "SleepDisabled" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
    return v as? Bool ?? pmsetSleepDisabled()  // 이 값을 공개하지 않는 macOS 버전이면 pmset 출력으로 확인
}
func pmsetSleepDisabled() -> Bool {
    run("/usr/bin/pmset", ["-g"]).out
        .split(separator: "\n")
        .contains { $0.contains("SleepDisabled") && $0.split(whereSeparator: \.isWhitespace).last == "1" }
}

@discardableResult
func setSleepDisabled(_ on: Bool) -> (ok: Bool, out: String) {
    run("/usr/bin/sudo", ["-n", "/usr/bin/pmset", "-a", "disablesleep", on ? "1" : "0"])
}

// 정책서 §1: 최초 1회 관리자 인증으로 pmset disablesleep 0/1 두 명령만 NOPASSWD 허용
func installSudoersRule() -> (ok: Bool, out: String) {
    let rule = "\(NSUserName()) ALL=(root) NOPASSWD: /usr/bin/pmset -a disablesleep 0, /usr/bin/pmset -a disablesleep 1\n"
    let tmp = NSTemporaryDirectory() + "lidawake.sudoers"
    do { try rule.write(toFile: tmp, atomically: true, encoding: .utf8) } catch { return (false, "\(error)") }
    defer { try? FileManager.default.removeItem(atPath: tmp) }
    let sh = "/usr/sbin/visudo -cf '\(tmp)' && /usr/bin/install -m 0440 -o root -g wheel '\(tmp)' /etc/sudoers.d/lidawake"
    return run("/usr/bin/osascript", ["-e", "do shell script \"\(sh)\" with administrator privileges"])
}

@MainActor
func alert(_ text: String) {
    NSApp.activate(ignoringOtherApps: true)
    let a = NSAlert()
    a.messageText = "LidAwake"
    a.informativeText = text
    a.runModal()
}

// 메뉴 막대 아이콘: 살짝 열린 덮개 = 작동 중, 닫힌 덮개 = 꺼짐 (icon/make_icon.mjs)
// 리소스가 없으면 실행 즉시 종료 → CI 메모리 측정 단계가 실패해서 잡힘
func menuIcon(_ name: String, _ label: String) -> NSImage {
    let i = NSImage(named: name)!
    i.isTemplate = true
    i.accessibilityDescription = label
    return i
}

// 우클릭 메뉴에서 고르는 기능 (UserDefaults 키)
let sleepKey = "preventSleep", displayKey = "preventDisplaySleep"
let resumeArg = "resume-display"  // 다시 실행할 때 화면 잠금 방지를 이어서 켜라는 표시

@MainActor
final class App: NSObject, NSApplicationDelegate {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    let awake = menuIcon("LidOpenTemplate", "작동 중")
    let asleep = menuIcon("LidClosedTemplate", "꺼짐")
    let prefs = UserDefaults.standard
    var displayHold: NSObjectProtocol?  // nil이 아니면 화면 꺼짐·화면 보호기를 막는 중 (앱이 끝나면 macOS가 자동 해제)

    func applicationDidFinishLaunching(_ n: Notification) {
        prefs.register(defaults: [sleepKey: true, displayKey: true])
        item.button?.target = self
        item.button?.action = #selector(clicked)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        if CommandLine.arguments.contains(resumeArg) { displayHold = holdDisplay() }
        show()
    }

    // 정책서 §3: 종료 시 잠자기 방지 해제 (이미 0이어도 무해하므로 상태 조회 없이 바로 실행)
    func applicationWillTerminate(_ n: Notification) {
        _ = setSleepDisabled(false)
    }

    @objc func clicked() {
        let e = NSApp.currentEvent
        let right = e?.type == .rightMouseUp || e?.modifierFlags.contains(.control) == true
        if right || !toggle() { openMenu() }  // 고른 기능이 없으면 켤 것이 없으므로 메뉴를 보여줌
    }

    // 하나라도 작동 중이면 모두 끄고, 아니면 고른 기능을 켬. 고른 기능이 없으면 false
    func toggle() -> Bool {
        if sleepDisabled() || displayHold != nil {
            apply(sleep: false, display: false)
            return true
        }
        let sleep = prefs.bool(forKey: sleepKey), display = prefs.bool(forKey: displayKey)
        if sleep || display { apply(sleep: sleep, display: display) }
        return sleep || display
    }

    // 켜는 중 비밀번호 창을 취소하면 아무것도 켜지 않음. 끄는 것은 항상 시도
    func apply(sleep: Bool, display: Bool) {
        let ok = sleep == sleepDisabled() || changeSleep(sleep)
        if !display, let hold = displayHold {
            ProcessInfo.processInfo.endActivity(hold)
            displayHold = nil
        } else if display, ok, displayHold == nil {
            displayHold = holdDisplay()
        }
        show()
    }

    func holdDisplay() -> NSObjectProtocol {
        ProcessInfo.processInfo.beginActivity(options: .idleDisplaySleepDisabled, reason: "LidAwake")
    }

    func changeSleep(_ on: Bool) -> Bool {
        if setSleepDisabled(on).ok { return true }
        let setup = installSudoersRule()
        if !setup.ok {
            if !setup.out.contains("-128") { alert("권한 설정 실패:\n\(setup.out)") }  // -128 = 사용자가 취소
            return false
        }
        let r = setSleepDisabled(on)
        if !r.ok { alert("pmset 실행 실패:\n\(r.out)") }
        return r.ok
    }

    // 메뉴에서 기능을 고르거나 뺌. 작동 중이면 바로 반영, 꺼져 있으면 다음 클릭부터 적용
    @objc func choose(_ sender: NSMenuItem) {
        guard let key = sender.representedObject as? String else { return }
        let active = sleepDisabled() || displayHold != nil
        prefs.set(!prefs.bool(forKey: key), forKey: key)
        if active { apply(sleep: prefs.bool(forKey: sleepKey), display: prefs.bool(forKey: displayKey)) }
    }

    func openMenu() {
        show()
        item.menu = makeMenu()
        item.button?.performClick(nil)
        item.menu = nil
        // 메뉴를 한 번 열면 macOS가 메뉴 표시용 메모리 약 6MB를 잡고 돌려주지 않음(실측 9.5MB → 15.4MB)
        // → 메뉴가 닫히면 새 프로세스로 다시 띄우고 종료해 대기 수준으로 복귀. 절전 방지는 시스템 값이라 그대로 유지됨
        // (execv로 같은 프로세스를 갈아 끼우면 메뉴 막대 아이콘이 사라지는 것을 화면 캡처로 확인 → 쓰지 않음)
        // perform(afterDelay:)는 기본 런루프 모드에서만 실행되므로 메뉴·경고창이 떠 있는 동안에는 미뤄짐
        NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(relaunch), object: nil)
        perform(#selector(relaunch), with: nil, afterDelay: 0.5)
    }

    // exit는 applicationWillTerminate를 거치지 않으므로 절전 방지는 풀리지 않음
    @objc func relaunch() {
        guard let path = Bundle.main.executablePath else { return }
        let p = Process()
        #if OPENRELAUNCH
        p.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        p.arguments = ["-n", Bundle.main.bundlePath] + (displayHold != nil ? ["--args", resumeArg] : [])
        #else
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = displayHold != nil ? [resumeArg] : []
        #endif
        guard (try? p.run()) != nil else { return }
        exit(0)
    }

    func makeMenu() -> NSMenu {
        let sleep = sleepDisabled(), display = displayHold != nil
        let menu = NSMenu()
        // 누를 수 없는 안내 줄 (macOS 표준대로 회색으로 표시됨. 글자색 지정은 무시되는 것을 화면 캡처로 확인)
        func info(_ text: String) {
            menu.addItem(withTitle: text, action: nil, keyEquivalent: "")
        }
        func option(_ text: String, _ key: String) {
            let i = NSMenuItem(title: text, action: #selector(choose), keyEquivalent: "")
            i.target = self
            i.representedObject = key
            i.state = prefs.bool(forKey: key) ? .on : .off
            menu.addItem(i)
        }
        info(sleep || display ? "● 작동 중" : "○ 꺼짐")
        info("절전모드 방지: \(sleep ? "적용 중" : "적용 안 됨")")
        info("화면 잠금 방지: \(display ? "적용 중" : "적용 안 됨")")
        menu.addItem(.separator())
        info("아이콘을 클릭하면 켜고 끌 기능")
        option("절전모드 방지 (덮개를 닫아도 유지)", sleepKey)
        option("화면 잠금 방지 (덮개를 연 동안)", displayKey)
        menu.addItem(.separator())
        menu.addItem(withTitle: "종료", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        return menu
    }

    func show() {
        let on = sleepDisabled() || displayHold != nil
        item.button?.image = on ? awake : asleep
        #if !NOTOOLTIP
        item.button?.toolTip = on ? "LidAwake 작동 중 (클릭: 끄기, 우클릭: 설정)" : "LidAwake 꺼짐 (클릭: 켜기, 우클릭: 설정)"
        #endif
    }
}

#if SELFTEST
// CI 전용(배포본에는 포함 안 됨): 실제 pmset 값과 화면 꺼짐 방지 등록 여부로 기능 조합을 검사
func footprintKB() -> UInt64 {
    var r = rusage_info_v2()
    withUnsafeMutablePointer(to: &r) {
        $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { _ = proc_pid_rusage(getpid(), RUSAGE_INFO_V2, $0) }
    }
    return r.ri_phys_footprint / 1024
}

@MainActor
func selfTest(_ a: App) {
    func check(_ name: String, sleep: Bool, display: Bool) {
        let held = run("/usr/bin/pmset", ["-g", "assertions"]).out.split(separator: "\n")
            .contains { $0.contains("pid \(getpid())(") && $0.contains("DisplaySleep") }
        print("[\(name)]\n" + a.makeMenu().items.map { "  \($0.state == .on ? "✓ " : "")\($0.title)" }.joined(separator: "\n"))
        precondition(sleepDisabled() == sleep, "\(name): sleep")
        precondition(pmsetSleepDisabled() == sleep, "\(name): pmset 출력과 다름")
        precondition(held == display, "\(name): display")
    }
    func choose(_ key: String) { a.choose(a.makeMenu().items.first { $0.representedObject as? String == key }!) }
    a.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
    // 사용 후 메모리가 어디서 얼마나 늘고, 반복해도 계속 느는지(누수) 확인
    print("footprint 시작 \(footprintKB()) KB")
    _ = setSleepDisabled(false); print("footprint 프로그램 실행 1회 후 \(footprintKB()) KB")
    _ = a.makeMenu(); print("footprint 메뉴 생성 1회 후 \(footprintKB()) KB")
    for round in 1...8 { autoreleasepool {  // 런루프 없이 도는 검사라 직접 비워야 누수 여부를 볼 수 있음
        a.prefs.set(true, forKey: sleepKey); a.prefs.set(true, forKey: displayKey)
        check("처음", sleep: false, display: false)
        precondition(a.toggle()); check("둘 다 켬", sleep: true, display: true)
        choose(displayKey); check("작동 중 화면 해제", sleep: true, display: false)
        choose(displayKey); check("작동 중 화면 추가", sleep: true, display: true)
        precondition(a.toggle()); check("끔", sleep: false, display: false)
        choose(sleepKey); check("꺼진 채 설정만 변경", sleep: false, display: false)
        precondition(a.toggle()); check("화면만 켬", sleep: false, display: true)
        choose(displayKey); check("모두 해제", sleep: false, display: false)
        precondition(!a.toggle()); check("고른 기능 없음", sleep: false, display: false)
        }
        print("footprint 9개 상황 \(round)회차 후 \(footprintKB()) KB")
    }
    malloc_zone_pressure_relief(nil, 0)
    print("footprint 힙 반환 후 \(footprintKB()) KB")
    print("SELFTEST OK")
}
#endif

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = App()
    #if SELFTEST
    selfTest(delegate)
    exit(0)
    #else
    app.delegate = delegate
    app.run()
    #endif
}
