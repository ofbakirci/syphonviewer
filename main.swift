import AppKit
import Metal
import MetalKit

// MARK: - Metal shaders (compiled at runtime, no .metallib needed)

let shaderSource = """
#include <metal_stdlib>
using namespace metal;
struct VOut { float4 pos [[position]]; float2 uv; };
vertex VOut vtx(uint vid [[vertex_id]], constant float2 &scale [[buffer(0)]]) {
    float2 verts[4] = { float2(-1,-1), float2(1,-1), float2(-1,1), float2(1,1) };
    float2 uvs[4]   = { float2(0,0),  float2(1,0),  float2(0,1),  float2(1,1) };
    VOut o;
    o.pos = float4(verts[vid] * scale, 0, 1);
    o.uv = uvs[vid];
    return o;
}
fragment float4 frg(VOut in [[stage_in]], texture2d<float> tex [[texture(0)]]) {
    constexpr sampler s(mag_filter::linear, min_filter::linear);
    return tex.sample(s, in.uv);
}
"""

// MARK: - View

final class ViewerView: MTKView {
    var pipeline: MTLRenderPipelineState!
    var queue: MTLCommandQueue!
    var texture: MTLTexture?

    init(device: MTLDevice) {
        super.init(frame: .zero, device: device)
        colorPixelFormat = .bgra8Unorm
        clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        isPaused = true
        enableSetNeedsDisplay = true
        autoResizeDrawable = true
        queue = device.makeCommandQueue()
        let lib = try! device.makeLibrary(source: shaderSource, options: nil)
        let desc = MTLRenderPipelineDescriptor()
        desc.vertexFunction = lib.makeFunction(name: "vtx")
        desc.fragmentFunction = lib.makeFunction(name: "frg")
        desc.colorAttachments[0].pixelFormat = colorPixelFormat
        pipeline = try! device.makeRenderPipelineState(descriptor: desc)
    }

    required init(coder: NSCoder) { fatalError("not supported") }

    override func draw(_ dirtyRect: NSRect) {
        guard let rpd = currentRenderPassDescriptor,
              let drawable = currentDrawable,
              let cmd = queue.makeCommandBuffer(),
              let enc = cmd.makeRenderCommandEncoder(descriptor: rpd) else { return }
        if let tex = texture {
            let dw = Float(drawableSize.width), dh = Float(drawableSize.height)
            let tw = Float(tex.width), th = Float(tex.height)
            var scale = SIMD2<Float>(1, 1)
            if dw > 0, dh > 0, tw > 0, th > 0 {
                let winAspect = dw / dh, texAspect = tw / th
                if texAspect > winAspect {
                    scale = SIMD2(1, winAspect / texAspect)
                } else {
                    scale = SIMD2(texAspect / winAspect, 1)
                }
            }
            enc.setRenderPipelineState(pipeline)
            enc.setVertexBytes(&scale, length: MemoryLayout<SIMD2<Float>>.size, index: 0)
            enc.setFragmentTexture(tex, index: 0)
            enc.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
        }
        enc.endEncoding()
        cmd.present(drawable)
        cmd.commit()
    }
}

// MARK: - App delegate

final class AppDelegate: NSObject, NSApplicationDelegate {
    var window: NSWindow!
    var view: ViewerView!
    var device: MTLDevice!
    var client: SyphonMetalClient?
    var currentUUID: String?
    var sourcesMenu: NSMenu!
    var floatItem: NSMenuItem!
    var lastAspect = NSSize.zero

    func applicationDidFinishLaunching(_ note: Notification) {
        device = MTLCreateSystemDefaultDevice()
        view = ViewerView(device: device)
        window = NSWindow(contentRect: NSRect(x: 200, y: 200, width: 960, height: 540),
                          styleMask: [.titled, .closable, .miniaturizable, .resizable],
                          backing: .buffered, defer: false)
        window.title = "Syphon Viewer — kaynak bekleniyor"
        window.contentView = view
        window.minSize = NSSize(width: 240, height: 160)
        window.collectionBehavior.insert(.fullScreenPrimary)
        window.tabbingMode = .disallowed
        window.isReleasedWhenClosed = false
        window.setFrameAutosaveName("SyphonViewerWindow")
        window.makeKeyAndOrderFront(nil)

        buildMenu()

        let nc = NotificationCenter.default
        for name in [NSNotification.Name.SyphonServerAnnounce, .SyphonServerUpdate, .SyphonServerRetire] {
            nc.addObserver(self, selector: #selector(serversChanged(_:)),
                           name: name, object: nil)
        }
        serversChanged(Notification(name: Notification.Name("initial")))
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    // MARK: Menu

    func buildMenu() {
        let mainMenu = NSMenu()

        let appItem = NSMenuItem()
        mainMenu.addItem(appItem)
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Quit Syphon Viewer",
                        action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu

        let srcItem = NSMenuItem()
        mainMenu.addItem(srcItem)
        sourcesMenu = NSMenu(title: "Kaynak")
        srcItem.submenu = sourcesMenu

        let winItem = NSMenuItem()
        mainMenu.addItem(winItem)
        let winMenu = NSMenu(title: "Pencere")
        floatItem = winMenu.addItem(withTitle: "Hep Üstte",
                                    action: #selector(toggleFloat(_:)), keyEquivalent: "t")
        floatItem.target = self
        let fsItem = winMenu.addItem(withTitle: "Tam Ekran",
                                     action: #selector(NSWindow.toggleFullScreen(_:)), keyEquivalent: "f")
        fsItem.target = nil
        winItem.submenu = winMenu

        NSApp.mainMenu = mainMenu
    }

    func rebuildSourcesMenu() {
        sourcesMenu.removeAllItems()
        let servers = SyphonServerDirectory.shared().servers
        if servers.isEmpty {
            let item = sourcesMenu.addItem(withTitle: "Kaynak yok", action: nil, keyEquivalent: "")
            item.isEnabled = false
            return
        }
        for desc in servers {
            let app = desc[SyphonServerDescriptionAppNameKey] as? String ?? "?"
            let name = desc[SyphonServerDescriptionNameKey] as? String ?? ""
            let title = name.isEmpty ? app : "\(app) — \(name)"
            let item = sourcesMenu.addItem(withTitle: title,
                                           action: #selector(selectSource(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = desc
            if let uuid = desc[SyphonServerDescriptionUUIDKey] as? String, uuid == currentUUID {
                item.state = .on
            }
        }
    }

    @objc func toggleFloat(_ sender: NSMenuItem) {
        if window.level == .floating {
            window.level = .normal
            sender.state = .off
        } else {
            window.level = .floating
            sender.state = .on
        }
    }

    @objc func selectSource(_ sender: NSMenuItem) {
        if let desc = sender.representedObject as? [String: Any] {
            connect(desc)
            rebuildSourcesMenu()
        }
    }

    // MARK: Syphon

    @objc func serversChanged(_ note: Notification) {
        // Syphon bildirimleri arka plan kuyruğundan gelir. AppKit'e sadece ana thread'den dokun.
        if Thread.isMainThread {
            applyServersChanged()
        } else {
            DispatchQueue.main.async { [weak self] in self?.applyServersChanged() }
        }
    }

    func applyServersChanged() {
        let servers = SyphonServerDirectory.shared().servers
        rebuildSourcesMenu()
        if let cur = currentUUID,
           servers.contains(where: { ($0[SyphonServerDescriptionUUIDKey] as? String) == cur }) {
            return
        }
        if let first = servers.first {
            connect(first)
            rebuildSourcesMenu()
        } else {
            client?.stop()
            client = nil
            currentUUID = nil
            view.texture = nil
            window.title = "Syphon Viewer — kaynak bekleniyor"
            view.needsDisplay = true
        }
    }

    func connect(_ desc: [String: Any]) {
        client?.stop()
        let appName = desc[SyphonServerDescriptionAppNameKey] as? String ?? "Syphon"
        currentUUID = desc[SyphonServerDescriptionUUIDKey] as? String
        client = SyphonMetalClient(serverDescription: desc, device: device, options: nil) { [weak self] c in
            let tex = c.newFrameImage()
            DispatchQueue.main.async {
                guard let self else { return }
                self.view.texture = tex
                if let t = tex {
                    let aspect = NSSize(width: t.width, height: t.height)
                    if aspect != self.lastAspect {
                        self.lastAspect = aspect
                        self.window.contentAspectRatio = aspect
                        self.window.title = "\(appName)  \(t.width)×\(t.height)"
                    }
                }
                self.view.needsDisplay = true
            }
        }
        window.title = appName
    }
}

// MARK: - Entry point

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.activate(ignoringOtherApps: true)
app.run()
