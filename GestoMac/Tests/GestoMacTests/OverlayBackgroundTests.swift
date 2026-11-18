import AppKit
import Testing

@MainActor
@Suite("Overlay background")
struct OverlayBackgroundTests {
    init() {
        _ = NSApplication.shared
    }

    private func mask() -> NSImage {
        OverlayPanel.roundedMaskImage(cornerRadius: 12)
    }

    private func make(_ material: OverlayMaterial, content: NSView) -> NSView {
        OverlayBackground.make(material, embedding: content, cornerRadius: 12, visualEffectMask: mask)
    }

    @Test("visual effect background embeds the content as subview")
    func visualEffectEmbedsContent() {
        let content = NSView()
        let result = make(.visualEffect, content: content)
        guard let effect = result as? NSVisualEffectView else {
            Issue.record("Expected NSVisualEffectView")
            return
        }
        #expect(effect.material == .hudWindow)
        #expect(effect.blendingMode == .behindWindow)
        #expect(effect.state == .active)
        #expect(effect.maskImage != nil)
        #expect(content.superview === effect)
    }

    @Test("liquid glass background uses the glass view where available")
    func liquidGlassUsesGlassView() {
        let content = NSView()
        let result = make(.liquidGlass, content: content)
        if #available(macOS 26, *) {
            guard let glass = result as? NSGlassEffectView else {
                Issue.record("Expected NSGlassEffectView")
                return
            }
            #expect(glass.contentView === content)
            #expect(glass.cornerRadius == 12)
            #expect(glass.style == .regular)
            #expect(glass.tintColor == nil)
        } else {
            #expect(result is NSVisualEffectView)
            #expect(content.superview === result)
        }
    }

    @Test("content fills the background and resizes with it", arguments: [OverlayMaterial.visualEffect, .liquidGlass])
    func contentFillsTheBackground(_ material: OverlayMaterial) {
        let content = NSView()
        let result = make(material, content: content)
        #expect(content.frame == result.bounds)
        #expect(content.autoresizingMask.contains(.width))
        #expect(content.autoresizingMask.contains(.height))
        #expect(result.autoresizingMask.contains(.width))
        #expect(result.autoresizingMask.contains(.height))
        result.frame = CGRect(x: 0, y: 0, width: 200, height: 50)
        // NSGlassEffectView lays its content view out in a layout pass, not on the frame change.
        result.layoutSubtreeIfNeeded()
        #expect(content.frame.size == CGSize(width: 200, height: 50))
    }

    @Test("detach from glass clears its content view")
    func detachFromGlass() {
        let content = NSView()
        let result = make(.liquidGlass, content: content)
        OverlayBackground.detach(content, from: result)
        if #available(macOS 26, *), let glass = result as? NSGlassEffectView {
            #expect(glass.contentView == nil)
        }
        #expect(content.superview == nil)
    }

    @Test("detach from a visual effect view removes the content")
    func detachFromVisualEffect() {
        let content = NSView()
        let result = make(.visualEffect, content: content)
        OverlayBackground.detach(content, from: result)
        #expect(content.superview == nil)
    }

    @Test("detach from nil is safe")
    func detachFromNilIsSafe() {
        let content = NSView()
        OverlayBackground.detach(content, from: nil)
        #expect(content.superview == nil)
    }

    @Test("detach ignores unrelated content on a glass view")
    func detachUnrelatedViewLeavesGlassContentIntact() {
        let content = NSView()
        let other = NSView()
        let result = make(.liquidGlass, content: content)
        OverlayBackground.detach(other, from: result)
        if #available(macOS 26, *), let glass = result as? NSGlassEffectView {
            #expect(glass.contentView === content)
        }
        #expect(content.superview != nil)
    }

    @Test("detach from a plain NSView removes the content")
    func detachFromPlainView() {
        let container = NSView()
        let content = NSView()
        container.addSubview(content)
        OverlayBackground.detach(content, from: container)
        #expect(content.superview == nil)
    }
}
