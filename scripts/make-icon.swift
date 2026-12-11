// Renders Arbor's macOS app icon in a vibrant WeChat-green palette (#07C160):
// continuous-curvature squircle + luminous 3D porcelain-white folder + WeChat-green leaf emblem.
// Usage: swift scripts/make-icon.swift Arbor/Resources/Assets.xcassets/AppIcon.appiconset
import AppKit
import CoreGraphics

let outputDirectory = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? ".")

/// Approximates Apple's continuous-curvature superellipse rounded rect (`cornerCurve = .continuous`).
func continuousRoundedRect(_ rect: CGRect, radius r: CGFloat) -> CGPath {
    let path = CGMutablePath()
    let minX = rect.minX, maxX = rect.maxX
    let minY = rect.minY, maxY = rect.maxY
    let c = min(r, min(rect.width, rect.height) / 2)
    let k1 = c * 1.22
    let k2 = c * 0.66
    let k3 = c * 0.14

    let s = min(k1, min(rect.width, rect.height) * 0.46)
    let p1 = k2 * (s / max(k1, 0.001))
    let p2 = k3 * (s / max(k1, 0.001))

    path.move(to: CGPoint(x: minX + s, y: minY))
    path.addLine(to: CGPoint(x: maxX - s, y: minY))
    path.addCurve(
        to: CGPoint(x: maxX, y: minY + s),
        control1: CGPoint(x: maxX - p1, y: minY),
        control2: CGPoint(x: maxX, y: minY + p2)
    )
    path.addLine(to: CGPoint(x: maxX, y: maxY - s))
    path.addCurve(
        to: CGPoint(x: maxX - s, y: maxY),
        control1: CGPoint(x: maxX, y: maxY - p2),
        control2: CGPoint(x: maxX - p1, y: maxY)
    )
    path.addLine(to: CGPoint(x: minX + s, y: maxY))
    path.addCurve(
        to: CGPoint(x: minX, y: maxY - s),
        control1: CGPoint(x: minX + p1, y: maxY),
        control2: CGPoint(x: minX, y: maxY - p2)
    )
    path.addLine(to: CGPoint(x: minX, y: minY + s))
    path.addCurve(
        to: CGPoint(x: minX + s, y: minY),
        control1: CGPoint(x: minX, y: minY + p2),
        control2: CGPoint(x: minX + p1, y: minY)
    )
    path.closeSubpath()
    return path
}

/// Smooth macOS folder back silhouette with an organic S-curve tab on top-left.
func folderBackPath(in rect: CGRect, tabHeight: CGFloat, tabWidth: CGFloat, corner: CGFloat) -> CGPath {
    let path = CGMutablePath()
    let minX = rect.minX, maxX = rect.maxX
    let minY = rect.minY
    let bodyTop = rect.maxY - tabHeight
    let tabTop = rect.maxY
    let r = corner
    let slopeWidth = tabHeight * 1.72
    let tabEnd = minX + tabWidth

    path.move(to: CGPoint(x: minX + r, y: minY))
    path.addLine(to: CGPoint(x: maxX - r, y: minY))
    path.addCurve(
        to: CGPoint(x: maxX, y: minY + r),
        control1: CGPoint(x: maxX - r * 0.45, y: minY),
        control2: CGPoint(x: maxX, y: minY + r * 0.45)
    )
    path.addLine(to: CGPoint(x: maxX, y: bodyTop - r))
    path.addCurve(
        to: CGPoint(x: maxX - r, y: bodyTop),
        control1: CGPoint(x: maxX, y: bodyTop - r * 0.45),
        control2: CGPoint(x: maxX - r * 0.45, y: bodyTop)
    )
    path.addLine(to: CGPoint(x: tabEnd + slopeWidth, y: bodyTop))
    path.addCurve(
        to: CGPoint(x: tabEnd, y: tabTop),
        control1: CGPoint(x: tabEnd + slopeWidth * 0.50, y: bodyTop),
        control2: CGPoint(x: tabEnd + slopeWidth * 0.50, y: tabTop)
    )
    path.addLine(to: CGPoint(x: minX + r, y: tabTop))
    path.addCurve(
        to: CGPoint(x: minX, y: tabTop - r),
        control1: CGPoint(x: minX + r * 0.45, y: tabTop),
        control2: CGPoint(x: minX, y: tabTop - r * 0.45)
    )
    path.addLine(to: CGPoint(x: minX, y: minY + r))
    path.addCurve(
        to: CGPoint(x: minX + r, y: minY),
        control1: CGPoint(x: minX, y: minY + r * 0.45),
        control2: CGPoint(x: minX + r * 0.45, y: minY)
    )
    path.closeSubpath()
    return path
}

/// Strokes `path` with a top-down directional specular gradient so light hits top edges naturally.
func strokeDirectionalRim(
    in ctx: CGContext,
    path: CGPath,
    bounds: CGRect,
    lineWidth: CGFloat,
    topColor: CGColor,
    bottomColor: CGColor
) {
    let cs = CGColorSpace(name: CGColorSpace.sRGB)!
    ctx.saveGState()
    ctx.addPath(path)
    ctx.setLineWidth(lineWidth)
    ctx.replacePathWithStrokedPath()
    ctx.clip()
    let grad = CGGradient(
        colorsSpace: cs,
        colors: [topColor, bottomColor] as CFArray,
        locations: [0.0, 1.0]
    )!
    ctx.drawLinearGradient(
        grad,
        start: CGPoint(x: bounds.midX, y: bounds.maxY),
        end: CGPoint(x: bounds.midX, y: bounds.minY),
        options: []
    )
    ctx.restoreGState()
}

/// Crisp WeChat-green botanical leaf mark with clean white branching veins on the white folder pocket.
func drawArborEmblem(in ctx: CGContext, center: CGPoint, scale u: CGFloat, pixelSize: Int) {
    let cs = CGColorSpace(name: CGColorSpace.sRGB)!
    ctx.saveGState()
    ctx.translateBy(x: center.x, y: center.y)

    let h = u * 148
    let w = u * 104
    let leaf = CGMutablePath()
    leaf.move(to: CGPoint(x: 0, y: h * 0.54))
    leaf.addCurve(
        to: CGPoint(x: w * 0.54, y: -h * 0.05),
        control1: CGPoint(x: w * 0.42, y: h * 0.34),
        control2: CGPoint(x: w * 0.58, y: h * 0.15)
    )
    leaf.addCurve(
        to: CGPoint(x: 0, y: -h * 0.46),
        control1: CGPoint(x: w * 0.50, y: -h * 0.30),
        control2: CGPoint(x: w * 0.25, y: -h * 0.46)
    )
    leaf.addCurve(
        to: CGPoint(x: -w * 0.54, y: -h * 0.05),
        control1: CGPoint(x: -w * 0.25, y: -h * 0.46),
        control2: CGPoint(x: -w * 0.50, y: -h * 0.30)
    )
    leaf.addCurve(
        to: CGPoint(x: 0, y: h * 0.54),
        control1: CGPoint(x: -w * 0.58, y: h * 0.15),
        control2: CGPoint(x: -w * 0.42, y: h * 0.34)
    )
    leaf.closeSubpath()

    // Subtle green drop shadow under the emblem
    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -u * 4),
        blur: u * 10,
        color: CGColor(srgbRed: 0.03, green: 0.55, blue: 0.24, alpha: 0.22)
    )
    ctx.addPath(leaf)
    ctx.setFillColor(CGColor(srgbRed: 0.03, green: 0.76, blue: 0.38, alpha: 1.0))
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(leaf)
    ctx.clip()

    // Vibrant WeChat Green (#28D464 -> #07C160 -> #059E4B)
    let leafGrad = CGGradient(
        colorsSpace: cs,
        colors: [
            CGColor(srgbRed: 0.16, green: 0.84, blue: 0.40, alpha: 1.0),
            CGColor(srgbRed: 0.03, green: 0.76, blue: 0.38, alpha: 1.0),
            CGColor(srgbRed: 0.02, green: 0.62, blue: 0.30, alpha: 1.0),
        ] as CFArray,
        locations: [0.0, 0.55, 1.0]
    )!
    ctx.drawLinearGradient(
        leafGrad,
        start: CGPoint(x: 0, y: h * 0.54),
        end: CGPoint(x: 0, y: -h * 0.46),
        options: []
    )

    // Crisp white negative-space tree veins at >= 64px
    if pixelSize >= 64 {
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.setStrokeColor(CGColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.94))
        ctx.setLineWidth(u * 9.5)

        let veins = CGMutablePath()
        veins.move(to: CGPoint(x: 0, y: -h * 0.48))
        veins.addLine(to: CGPoint(x: 0, y: h * 0.22))

        veins.move(to: CGPoint(x: 0, y: -h * 0.15))
        veins.addLine(to: CGPoint(x: -w * 0.25, y: h * 0.04))
        veins.move(to: CGPoint(x: 0, y: -h * 0.15))
        veins.addLine(to: CGPoint(x: w * 0.25, y: h * 0.04))

        veins.move(to: CGPoint(x: 0, y: h * 0.06))
        veins.addLine(to: CGPoint(x: -w * 0.17, y: h * 0.21))
        veins.move(to: CGPoint(x: 0, y: h * 0.06))
        veins.addLine(to: CGPoint(x: w * 0.17, y: h * 0.21))

        ctx.addPath(veins)
        ctx.strokePath()
    }
    ctx.restoreGState()

    ctx.restoreGState()
}

func render(size: Int) -> Data {
    let pixels = CGFloat(size)
    let u = pixels / 1024.0
    let cs = CGColorSpace(name: CGColorSpace.sRGB)!

    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: size,
        pixelsHigh: size,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .calibratedRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!

    NSGraphicsContext.saveGraphicsState()
    let nsCtx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = nsCtx
    let ctx = nsCtx.cgContext
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)
    ctx.interpolationQuality = .high

    // 1. macOS 824/1024 Continuous Squircle Canvas + Ambient Shadow
    let inset = 100.0 * u
    let tileRect = CGRect(x: inset, y: inset, width: pixels - inset * 2, height: pixels - inset * 2)
    let tileRadius = tileRect.width * 0.225
    let squircle = continuousRoundedRect(tileRect, radius: tileRadius)

    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -12 * u),
        blur: 28 * u,
        color: CGColor(srgbRed: 0.01, green: 0.24, blue: 0.09, alpha: 0.28)
    )
    ctx.addPath(squircle)
    ctx.setFillColor(CGColor(srgbRed: 0.03, green: 0.76, blue: 0.38, alpha: 1.0))
    ctx.fillPath()
    ctx.restoreGState()

    // 2. Authentic WeChat Green Squircle Surface (#34E06B -> #07C160 -> #049E4A)
    ctx.saveGState()
    ctx.addPath(squircle)
    ctx.clip()

    let bgGrad = CGGradient(
        colorsSpace: cs,
        colors: [
            CGColor(srgbRed: 0.22, green: 0.88, blue: 0.43, alpha: 1.0), // Top sunlit fresh green
            CGColor(srgbRed: 0.03, green: 0.76, blue: 0.38, alpha: 1.0), // Mid signature WeChat #07C160
            CGColor(srgbRed: 0.02, green: 0.61, blue: 0.29, alpha: 1.0), // Bottom rich emerald green
        ] as CFArray,
        locations: [0.0, 0.52, 1.0]
    )!
    ctx.drawLinearGradient(
        bgGrad,
        start: CGPoint(x: pixels * 0.5, y: tileRect.maxY),
        end: CGPoint(x: pixels * 0.5, y: tileRect.minY),
        options: []
    )

    // Warm sunlit zenith glow at top-center
    let bloomGrad = CGGradient(
        colorsSpace: cs,
        colors: [
            CGColor(srgbRed: 0.62, green: 1.00, blue: 0.68, alpha: 0.32),
            CGColor(srgbRed: 0.22, green: 0.88, blue: 0.43, alpha: 0.0),
        ] as CFArray,
        locations: [0.0, 1.0]
    )!
    ctx.drawRadialGradient(
        bloomGrad,
        startCenter: CGPoint(x: pixels * 0.5, y: tileRect.maxY - 60 * u),
        startRadius: 0,
        endCenter: CGPoint(x: pixels * 0.5, y: tileRect.maxY - 100 * u),
        endRadius: 560 * u,
        options: [.drawsBeforeStartLocation]
    )

    // 3. Dimensional Folder Back Plate (Luminous Jade-Mint, crisp separation behind white documents)
    let folderWidth = 616 * u
    let folderHeight = 494 * u
    let folderX = (pixels - folderWidth) * 0.5
    let folderY = 248 * u
    let folderRect = CGRect(x: folderX, y: folderY, width: folderWidth, height: folderHeight)
    let backPath = folderBackPath(
        in: folderRect,
        tabHeight: 58 * u,
        tabWidth: 212 * u,
        corner: 48 * u
    )

    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -22 * u),
        blur: 40 * u,
        color: CGColor(srgbRed: 0.01, green: 0.30, blue: 0.12, alpha: 0.42)
    )
    ctx.addPath(backPath)
    ctx.setFillColor(CGColor(srgbRed: 0.54, green: 0.93, blue: 0.68, alpha: 1.0))
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(backPath)
    ctx.clip()
    let backGrad = CGGradient(
        colorsSpace: cs,
        colors: [
            CGColor(srgbRed: 0.68, green: 0.97, blue: 0.77, alpha: 0.96),
            CGColor(srgbRed: 0.40, green: 0.87, blue: 0.58, alpha: 0.96),
        ] as CFArray,
        locations: [0.0, 1.0]
    )!
    ctx.drawLinearGradient(
        backGrad,
        start: CGPoint(x: folderRect.midX, y: folderRect.maxY),
        end: CGPoint(x: folderRect.midX, y: folderRect.minY),
        options: []
    )
    ctx.restoreGState()

    strokeDirectionalRim(
        in: ctx,
        path: backPath,
        bounds: folderRect,
        lineWidth: max(1.0, 2.2 * u),
        topColor: CGColor(srgbRed: 0.94, green: 1.0, blue: 0.96, alpha: 0.78),
        bottomColor: CGColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.0)
    )

    // 4. Layered Document Sheets Tucked Inside Folder
    if size >= 32 {
        // Back tilted soft-mint card
        ctx.saveGState()
        let backCardCenter = CGPoint(x: pixels * 0.54, y: folderY + 318 * u)
        ctx.translateBy(x: backCardCenter.x, y: backCardCenter.y)
        ctx.rotate(by: -0.052)
        let card1Rect = CGRect(x: -228 * u, y: -122 * u, width: 456 * u, height: 244 * u)
        let card1Path = continuousRoundedRect(card1Rect, radius: 28 * u)
        ctx.setShadow(
            offset: CGSize(width: 0, height: -6 * u),
            blur: 14 * u,
            color: CGColor(srgbRed: 0.02, green: 0.36, blue: 0.16, alpha: 0.24)
        )
        ctx.addPath(card1Path)
        ctx.setFillColor(CGColor(srgbRed: 0.87, green: 0.99, blue: 0.91, alpha: 0.97))
        ctx.fillPath()
        ctx.restoreGState()

        // Front crisp pure-white browser/document card
        ctx.saveGState()
        let frontCardCenter = CGPoint(x: pixels * 0.485, y: folderY + 300 * u)
        ctx.translateBy(x: frontCardCenter.x, y: frontCardCenter.y)
        ctx.rotate(by: 0.025)
        let card2Rect = CGRect(x: -242 * u, y: -122 * u, width: 484 * u, height: 242 * u)
        let card2Path = continuousRoundedRect(card2Rect, radius: 28 * u)
        ctx.setShadow(
            offset: CGSize(width: 0, height: -8 * u),
            blur: 18 * u,
            color: CGColor(srgbRed: 0.02, green: 0.34, blue: 0.15, alpha: 0.28)
        )
        ctx.addPath(card2Path)
        ctx.setFillColor(CGColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 1.0))
        ctx.fillPath()

        if size >= 64 {
            ctx.saveGState()
            ctx.addPath(card2Path)
            ctx.clip()
            let dotColors: [CGColor] = [
                CGColor(srgbRed: 0.03, green: 0.76, blue: 0.38, alpha: 0.92),
                CGColor(srgbRed: 0.22, green: 0.62, blue: 0.96, alpha: 0.92),
                CGColor(srgbRed: 0.98, green: 0.70, blue: 0.20, alpha: 0.92),
            ]
            for (idx, c) in dotColors.enumerated() {
                let r = 8.8 * u
                let cx = card2Rect.minX + (42 + CGFloat(idx) * 26) * u
                let cy = card2Rect.maxY - 38 * u
                ctx.setFillColor(c)
                ctx.fillEllipse(in: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))
            }
            ctx.setFillColor(CGColor(srgbRed: 0.05, green: 0.44, blue: 0.21, alpha: 0.14))
            let barPill = continuousRoundedRect(
                CGRect(x: card2Rect.minX + 130 * u, y: card2Rect.maxY - 44 * u, width: 210 * u, height: 12 * u),
                radius: 6 * u
            )
            ctx.addPath(barPill)
            ctx.fillPath()
            ctx.restoreGState()
        }
        ctx.restoreGState()
    }

    // 5. Front Luminous 3D Porcelain-White Folder Pocket (matching WeChat's crisp white foreground)
    let pocketHeight = 362 * u
    let pocketRect = CGRect(x: folderX, y: folderY, width: folderWidth, height: pocketHeight)
    let pocketPath = continuousRoundedRect(pocketRect, radius: 48 * u)

    // Cast crisp upward separation shadow onto documents
    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: 9 * u),
        blur: 20 * u,
        color: CGColor(srgbRed: 0.02, green: 0.32, blue: 0.14, alpha: 0.26)
    )
    ctx.addPath(pocketPath)
    ctx.setFillColor(CGColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 1.0))
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(pocketPath)
    ctx.clip()

    // Pure white top -> delicate mint-porcelain bottom bounce light
    let pocketGrad = CGGradient(
        colorsSpace: cs,
        colors: [
            CGColor(srgbRed: 1.00, green: 1.00, blue: 1.00, alpha: 1.00),
            CGColor(srgbRed: 0.96, green: 0.995, blue: 0.97, alpha: 1.00),
            CGColor(srgbRed: 0.89, green: 0.975, blue: 0.92, alpha: 1.00),
        ] as CFArray,
        locations: [0.0, 0.62, 1.0]
    )!
    ctx.drawLinearGradient(
        pocketGrad,
        start: CGPoint(x: pocketRect.midX, y: pocketRect.maxY),
        end: CGPoint(x: pocketRect.midX, y: pocketRect.minY),
        options: []
    )
    ctx.restoreGState()

    strokeDirectionalRim(
        in: ctx,
        path: pocketPath,
        bounds: pocketRect,
        lineWidth: max(1.0, 2.6 * u),
        topColor: CGColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.95),
        bottomColor: CGColor(srgbRed: 0.03, green: 0.62, blue: 0.28, alpha: 0.15)
    )

    // 6. Sculpted WeChat-Green Arbor Leaf Emblem on the White Pocket
    drawArborEmblem(
        in: ctx,
        center: CGPoint(x: pocketRect.midX, y: pocketRect.midY - 6 * u),
        scale: u,
        pixelSize: size
    )

    // 7. Outer Squircle Top-Lit Specular Rim
    strokeDirectionalRim(
        in: ctx,
        path: continuousRoundedRect(tileRect.insetBy(dx: 1.2 * u, dy: 1.2 * u), radius: tileRadius - 1.2 * u),
        bounds: tileRect,
        lineWidth: max(0.75, 2.4 * u),
        topColor: CGColor(srgbRed: 0.92, green: 1.0, blue: 0.94, alpha: 0.45),
        bottomColor: CGColor(srgbRed: 0.01, green: 0.42, blue: 0.18, alpha: 0.18)
    )

    ctx.restoreGState()
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

var images: [[String: String]] = []
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = points * scale
        let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
        try! render(size: pixels).write(to: outputDirectory.appendingPathComponent(name))
        images.append(["idiom": "mac", "size": "\(points)x\(points)", "scale": "\(scale)x", "filename": name])
    }
}
let contents: [String: Any] = ["images": images, "info": ["author": "xcode", "version": 1]]
let json = try! JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys])
try! json.write(to: outputDirectory.appendingPathComponent("Contents.json"))
print("Wrote \(images.count) icon images to \(outputDirectory.path)")
