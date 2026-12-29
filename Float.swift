import SwiftUI
import Translation
import AppKit

let minimum = NSSize(width:212,height:62)
final class FloatingWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
    private var dragStart: (point:NSPoint,size:NSSize)?
    private var handlingCorner = false
    func resizeFromTop(_ requested:NSSize) {
        let size = NSSize(width:max(minimum.width,requested.width.rounded()),
                          height:max(minimum.height,requested.height.rounded()))
        setFrame(NSRect(x:frame.minX,y:frame.maxY-size.height,width:size.width,height:size.height),display:true)
    }
    override func sendEvent(_ event:NSEvent) {
        switch event.type {
        case .leftMouseDown:
            let p = event.locationInWindow
            handlingCorner = p.x >= frame.width-19 && p.y <= 20
            dragStart = nil
            if handlingCorner {
                if event.clickCount == 2 { resizeFromTop(minimum) }
                else { dragStart = (convertPoint(toScreen:event.locationInWindow),frame.size) }
                return
            }
        case .leftMouseDragged where handlingCorner:
            if let start = dragStart {
                let p = convertPoint(toScreen:event.locationInWindow)
                resizeFromTop(NSSize(width:start.size.width+p.x-start.point.x,
                                     height:start.size.height+start.point.y-p.y))
            }
            return
        case .leftMouseUp where handlingCorner:
            handlingCorner = false
            dragStart = nil
            return
        default: break
        }
        super.sendEvent(event)
    }
}

@main struct FloatApp: App {
    @NSApplicationDelegateAdaptor(Launcher.self) var launcher
    var body: some Scene { Settings { EmptyView() } }
}
final class Launcher: NSObject, NSApplicationDelegate {
    var window: FloatingWindow!
    func applicationDidFinishLaunching(_ notification: Notification) {
        let w = FloatingWindow(contentRect:NSRect(origin:.zero,size:minimum),styleMask:[.borderless],backing:.buffered,defer:false)
        window = w
        w.title = "QingYi"
        w.isOpaque = false
        w.backgroundColor = .clear
        w.isReleasedWhenClosed = false
        w.isMovableByWindowBackground = false
        let host = NSHostingView(rootView:Panel())
        host.sizingOptions = []
        w.contentView = host
        w.contentMinSize = minimum
        w.minSize = minimum
        w.setContentSize(minimum)
        w.center()
        w.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps:true)
    }
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool)->Bool {
        window.makeKeyAndOrderFront(nil)
        return true
    }
}
final class GripView:NSView {
    override func draw(_ dirtyRect:NSRect) {
        NSColor.secondaryLabelColor.setStroke()
        for d in [5.0,9.0] {
            let line = NSBezierPath()
            line.move(to:NSPoint(x:bounds.width-5-d,y:5))
            line.line(to:NSPoint(x:bounds.width-5,y:5+d))
            line.lineWidth=1.4
            line.stroke()
        }
    }
}
struct Grip:NSViewRepresentable {
    func makeNSView(context:Context)->GripView { GripView() }
    func updateNSView(_ view:GripView,context:Context) {}
}
struct WindowSettings: NSViewRepresentable {
    var pinned: Bool
    var opacity: Double
    func makeNSView(context: Context) -> NSView { NSView() }
    func updateNSView(_ view: NSView, context: Context) {
        DispatchQueue.main.async {
            guard let window = view.window else { return }
            window.level = pinned ? .floating : .normal
            window.collectionBehavior = pinned ? [.canJoinAllSpaces, .fullScreenAuxiliary] : [.managed]
            window.alphaValue = opacity
            window.isRestorable = false
            window.hasShadow = true
        }
    }
}

struct Job: Identifiable {
    let id = UUID()
    let text: String
    let source: String
}

struct Worker: View {
    let job: Job
    let finish: (String, String) -> Void
    var body: some View {
        Color.clear.frame(width: 1,height: 1)
            .translationTask(source: Locale.Language(identifier: job.source), target: Locale.Language(identifier:"zh-Hans")) { session in
                do {
                    let result = try await session.translate(job.text)
                    if !Task.isCancelled { finish(result.targetText, "") }
                } catch {
                    if !Task.isCancelled { finish("", "翻译未完成，请确认已下载对应语言包。\n" + error.localizedDescription) }
                }
            }
    }
}

import AVFoundation

@MainActor final class Pronunciation: NSObject, ObservableObject, AVSpeechSynthesizerDelegate {
    private let engine = AVSpeechSynthesizer()
    @Published var playing = false
    @Published var missing = false
    private var current: AVSpeechUtterance?
    override init() {
        super.init()
        engine.delegate = self
    }
    func stop() {
        current = nil
        playing = false
        engine.stopSpeaking(at: .immediate)
    }
    func toggle(_ input: String, _ source: String) {
        if playing { stop(); return }
        let text = input.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        let region = ["en":"en-GB","de":"de-DE","es":"es-ES","fr":"fr-FR","it":"it-IT","ko":"ko-KR","ja":"ja-JP"][source] ?? "en-GB"
        let daniel = source == "en" ? AVSpeechSynthesisVoice.speechVoices().filter {
            $0.language == "en-GB" && $0.name.hasPrefix("Daniel")
        }.max { $0.quality.rawValue < $1.quality.rawValue } : nil
        guard let voice = daniel ?? AVSpeechSynthesisVoice(language:region) else { missing = true; return }
        let phrase = AVSpeechUtterance(string:text)
        phrase.voice = voice
        phrase.rate = AVSpeechUtteranceDefaultSpeechRate * 0.9
        current = phrase
        playing = true
        engine.speak(phrase)
    }
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let token = ObjectIdentifier(utterance)
        DispatchQueue.main.async { [weak self] in
            guard let self, self.current.map(ObjectIdentifier.init) == token else { return }
            self.current = nil
            self.playing = false
        }
    }
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        speechSynthesizer(synthesizer,didFinish:utterance)
    }
}

struct Panel: View {
    @StateObject private var speech = Pronunciation()
    private var speechLabel: String {
        speech.playing ? "停止朗读" : (source == "en" ? "英式发音" : "朗读原文")
    }
    @AppStorage("pin") var pin = true
    @AppStorage("miniAlpha") var opacity = 0.88
    @AppStorage("source") var source = "en"
    @State private var input = ""
    @State private var result = ""
    @State private var error = ""
    @State private var job: Job?
    @State private var copied = false
    @FocusState private var focused: Bool
    let languages = ["en":"英语","ja":"日语","ko":"韩语","fr":"法语","de":"德语","es":"西班牙语","it":"意大利语"]
    let accent = Color(red:0.03, green:0.59, blue:0.54)
    func reset() {
        job = nil
        result = ""
        error = ""
        copied = false
    }
    func start() {
        reset()
        let clean = input.trimmingCharacters(in:.whitespacesAndNewlines)
        if !clean.isEmpty { job = Job(text:clean,source:source) }
    }
    var body: some View {
        HStack(spacing:6) {
            Image(systemName:"circle.grid.2x2.fill").font(.system(size:10))
                .foregroundStyle(pin ? accent : Color.secondary)
                .frame(width:13).frame(maxHeight:.infinity)
                .contentShape(Rectangle()).gesture(WindowDragGesture()).help("拖动浮窗")
            VStack(alignment:.leading,spacing:3) {
                HStack(alignment:.top,spacing:3) {
                ZStack(alignment:.topLeading) {
                    if input.isEmpty {
                        Text("输入或粘贴\(languages[source] ?? "英语")").foregroundStyle(.secondary)
                            .allowsHitTesting(false)
                    }
                    TextEditor(text:$input).padding(.leading,-5).scrollContentBackground(.hidden).focused($focused)
                }.frame(maxWidth:.infinity,maxHeight:.infinity)

                Button { speech.toggle(input,source) } label: {
                    Image(systemName:speech.playing ? "stop.fill" : "speaker.wave.2.fill")
                        .font(.system(size:12)).frame(width:20,height:20).contentShape(Rectangle())
                }.buttonStyle(.plain).foregroundStyle(input.isEmpty ? Color.secondary : accent)
                    .disabled(input.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
                    .keyboardShortcut("r",modifiers:.command)
                    .accessibilityLabel(speechLabel).help(speechLabel + "  ⌘R")
                }
                Divider()
                ScrollView {
                    Text(error.isEmpty ? (result.isEmpty ? (job == nil ? "简体中文" : "翻译中…") : result) : "翻译失败，点击重试")
                        .foregroundStyle(result.isEmpty ? Color.secondary : Color.primary)
                        .fontWeight(.medium).textSelection(.enabled)
                        .frame(maxWidth:.infinity,alignment:.leading)
                }.frame(maxWidth:.infinity,maxHeight:.infinity)
                .onTapGesture { if !error.isEmpty { start() } }.help(error.isEmpty ? result : error)
            }
            VStack(spacing:4) {
                Menu {
                    Toggle("置顶",isOn:$pin)
                    Menu("不透明度") {
                        ForEach([45,60,75,88,95,100],id:\.self) { n in
                            Button((Int((opacity*100).rounded()) == n ? "✓ " : "") + "\(n)%") { opacity = Double(n)/100 }
                        }
                    }
                    Picker("原文语言",selection:$source) {
                        ForEach(languages.keys.sorted(),id:\.self) { key in Text(languages[key]!).tag(key) }
                    }
                    Divider()
                    Button("粘贴并替换") { replace() }.keyboardShortcut("v",modifiers:[.command,.shift])
                    Button("清空") { input = ""; focused = true }.keyboardShortcut("k")
                    Button("放大窗口") { (NSApp.keyWindow as? FloatingWindow)?.resizeFromTop(NSSize(width:360,height:180)) }
                    Button("恢复迷你尺寸") { (NSApp.keyWindow as? FloatingWindow)?.resizeFromTop(minimum) }
                    Button("退出QingYi") { NSApp.terminate(nil) }
                } label: { Image(systemName:"ellipsis.circle") }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).frame(width:20,height:20).help("设置与退出")
                Button {
                    if result.isEmpty { replace() }
                    else {
                        NSPasteboard.general.clearContents()
                        copied = NSPasteboard.general.setString(result,forType:.string)
                    }
                } label: {
                    Image(systemName:result.isEmpty ? "clipboard" : copied ? "checkmark" : "doc.on.doc")
                        .frame(width:20,height:20)
                }.buttonStyle(.plain).help(result.isEmpty ? "粘贴" : "复制译文")
            }.foregroundStyle(.secondary)
        }
        .font(.system(size:14)).tint(accent)
        .padding(.leading,9).padding(.trailing,17).padding(.vertical,6)
        .frame(minWidth:212,minHeight:62)
        .background(.regularMaterial,in:RoundedRectangle(cornerRadius:13,style:.continuous))
        .clipShape(RoundedRectangle(cornerRadius:13,style:.continuous))
        .overlay(RoundedRectangle(cornerRadius:13).strokeBorder(.primary.opacity(0.13)).allowsHitTesting(false))
        .overlay(alignment:.bottomTrailing) {
            Grip().frame(width:19,height:20).help("拖动调整大小，双击恢复迷你尺寸")
        }
        .background(WindowSettings(pinned:pin,opacity:opacity))
        .background {
            if let request = job {
                Worker(job:request) { value, message in
                    guard request.id == job?.id else { return }
                    result = value
                    error = message
                    job = nil
                }.id(request.id)
            }
        }
        .alert("未找到对应的系统语音",isPresented:$speech.missing) { Button("好") {} }
        .onAppear { focused = true }
        .onChange(of:input) { speech.stop(); reset() }
        .onChange(of:source) { speech.stop(); reset() }
        .task(id:[source,input]) {
            guard !input.isEmpty else { return }
            do { try await Task.sleep(for:.milliseconds(220)) } catch { return }
            if !Task.isCancelled { start() }
        }
    }
    func replace() {
        if let value = NSPasteboard.general.string(forType:.string) {
            if value == input { start() } else { input = value }
            focused = true
        }
    }
}
